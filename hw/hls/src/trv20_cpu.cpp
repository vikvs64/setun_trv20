#include "../include/trv20_cpu.hpp"
#include "../include/trv20_codec.hpp"

static const word20_t WORD20_ZERO = 0x5555555555ULL;

static word20_t trit_negate(word20_t a, int width = 20) {
#pragma HLS INLINE off
    word20_t res = WORD20_ZERO;
    for (int i = 0; i < width; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = a.range(i * 2 + 1, i * 2);
        res.range(i * 2 + 1, i * 2) = (t == TRIT_POS) ? TRIT_NEG : ((t == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
    }
    return res;
}

static void trit_full_adder(trit_t a, trit_t b, trit_t cin, trit_t &sum, trit_t &cout) {
#pragma HLS INLINE
    int8_t va = (a == TRIT_POS) ? 1 : ((a == TRIT_NEG) ? -1 : 0);
    int8_t vb = (b == TRIT_POS) ? 1 : ((b == TRIT_NEG) ? -1 : 0);
    int8_t vc = (cin == TRIT_POS) ? 1 : ((cin == TRIT_NEG) ? -1 : 0);
    int8_t s = va + vb + vc;
    if (s > 1)       { cout = TRIT_POS;  s -= 3; }
    else if (s < -1) { cout = TRIT_NEG;  s += 3; }
    else             { cout = TRIT_ZERO; }
    sum = (s == 1) ? TRIT_POS : ((s == -1) ? TRIT_NEG : TRIT_ZERO);
}

// Компактный потритовый сумматор/вычитатель: 1 ячейка АЛУ (PIPELINE II=1, 0 слаков!)
static word20_t trit_add_sub(word20_t a, word20_t b, bool is_sub) {
#pragma HLS INLINE off
    word20_t res = WORD20_ZERO;
    trit_t carry = TRIT_ZERO;
    for (int i = 0; i < 20; i++) {
#pragma HLS PIPELINE II=1
        trit_t bi = b.range(i * 2 + 1, i * 2);
        if (is_sub) bi = (bi == TRIT_POS) ? TRIT_NEG : ((bi == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
        trit_t s_i = TRIT_ZERO, c_next = TRIT_ZERO;
        trit_full_adder(a.range(i * 2 + 1, i * 2), bi, carry, s_i, c_next);
        res.range(i * 2 + 1, i * 2) = s_i;
        carry = c_next;
    }
    return res;
}

static uint8_t trit_sign18(word20_t w) {
#pragma HLS INLINE off
    uint8_t sgn = TRIT_ZERO;
    for (int i = 0; i < 18; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = w.range(i * 2 + 1, i * 2);
        if (t != TRIT_ZERO) sgn = (uint8_t)t;
    }
    return sgn;
}

static int8_t trits5_to_int(ap_uint<10> t5) {
#pragma HLS INLINE off
    const int8_t w[5] = {1, 3, 9, 27, 81};
    int8_t acc = 0;
    for (int i = 0; i < 5; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = t5.range(i * 2 + 1, i * 2);
        if (t == TRIT_POS) acc += w[i];
        else if (t == TRIT_NEG) acc -= w[i];
    }
    return acc;
}

// Сверхкомпактный умножитель 18x18 -> 36 тритов со сдвигом аккумулятора (без динамических range!)
static word20_t trit_mul_fp15(word20_t a, word20_t b) {
#pragma HLS INLINE off
    ap_uint<74> acc = ((ap_uint<74>)WORD20_ZERO << 36) | WORD20_ZERO;
    word20_t b_shift = b;
    for (int i = 0; i < 18; i++) {
/// # pragma HLS PIPELINE off
        trit_t bt = b_shift.range(1, 0);
        b_shift = (b_shift >> 2);
        if (bt != TRIT_ZERO) {
            word20_t hi_part = WORD20_ZERO;
            hi_part.range(37, 0) = acc.range(73, 36);
            word20_t sum_hi = trit_add_sub(hi_part, a, (bt == TRIT_NEG));
            acc.range(73, 36) = sum_hi.range(37, 0);
        }
        acc = (acc >> 2);
        acc.range(73, 72) = TRIT_ZERO;
    }
    word20_t res = WORD20_ZERO;
    res.range(35, 0) = acc.range(65, 30);
    return res;
}

void cpu_init(CpuContext &cpu, CpuDebugState &dbg) {
    for (int i = 0; i < 27; i++) {
#pragma HLS PIPELINE off
        cpu.regs[i] = WORD20_ZERO;
    }
    for (int i = 0; i < 8; i++) cpu.call_stack[i] = 0;
    cpu.sp_link = 0; cpu.s_base = 0; cpu.fpu_req_valid = false;
    dbg = {0, 0, (uint8_t)TRIT_ZERO, false, false, 0};
}

static bool exec_setun9(
    word20_t sl, uint8_t cur_slot, CpuContext &cpu, CpuDebugState &dbg,
    uint32_t &next_pc, uint8_t &next_slot,
    mem_word32_t *ram, volatile uint32_t *perif, volatile uint32_t *ddr
) {
#pragma HLS INLINE off
    trit_t mod_t   = sl.range(1, 0);
    int8_t op      = trits5_to_int((ap_uint<10>)(0x140 | sl.range(7, 2)));
    int8_t addr    = trits5_to_int(sl.range(17, 8));
    int8_t f_val   = trits5_to_int(cpu.regs[3].range(9, 0));
    int16_t idx_off = (mod_t == TRIT_POS) ? (int16_t)f_val : ((mod_t == TRIT_NEG) ? (int16_t)(-f_val) : (int16_t)0);
    int16_t eff_off = (int16_t)addr + idx_off;
    uint32_t byte_addr = cpu.s_base + (uint32_t)((int32_t)eff_off << 2);
    uint32_t word_addr = byte_addr >> 2;

    bool need_mem = (op == -13 || op == -12 || op == -9 || op == -4 || op == -3 || op == -2 || op == -7 || op == -6 || op == -5 || op == 4 || op == 5 || op == 8);
    McuResponse r = {false, WORD20_ZERO, 0, TAG_NONE};
    if (need_mem) {
        r = mcu_transact({true, (op == -9 || op == 5), (op == 8), byte_addr, cpu.regs[1], 0}, ram, perif, ddr);
    }

    if (op == -13 || op == 4) {
        cpu.regs[1] = r.rdata_t20; dbg.omega = trit_sign18(r.rdata_t20);
    } else if (op == -12) {
        cpu.regs[3] = r.rdata_t20;
    } else if (op == -4) {
        cpu.regs[1] = trit_add_sub(cpu.regs[1], r.rdata_t20, false); dbg.omega = trit_sign18(cpu.regs[1]);
    } else if (op == -3) {
        cpu.regs[1] = trit_add_sub(cpu.regs[1], r.rdata_t20, true);  dbg.omega = trit_sign18(cpu.regs[1]);
    } else if (op == -2) {
        cpu.regs[1] = trit_mul_fp15(cpu.regs[1], r.rdata_t20);       dbg.omega = trit_sign18(cpu.regs[1]);
    } else if (op == -7 || op == -6 || op == -5) {
        word20_t res = WORD20_ZERO;
        for (int i = 0; i < 18; i++) {
#pragma HLS PIPELINE II=1
            trit_t ta = cpu.regs[1].range(i * 2 + 1, i * 2);
            trit_t tb = r.rdata_t20.range(i * 2 + 1, i * 2);
            if (op == -7) res.range(i * 2 + 1, i * 2) = (ta < tb) ? ta : tb;
            else if (op == -6) res.range(i * 2 + 1, i * 2) = (ta > tb) ? ta : tb;
            else res.range(i * 2 + 1, i * 2) = (ta == TRIT_ZERO || tb == TRIT_ZERO) ? TRIT_ZERO : ((ta == tb) ? TRIT_POS : TRIT_NEG);
        }
        cpu.regs[1] = res; dbg.omega = trit_sign18(res);
    } else if (op == -1) {
        word20_t imm = WORD20_ZERO; imm.range(9, 0) = sl.range(17, 8);
        if (mod_t != TRIT_ZERO) cpu.regs[3] = trit_add_sub(cpu.regs[3], imm, (mod_t == TRIT_NEG));
    } else if (op == 6) {
        cpu.call_stack[cpu.sp_link & 7] = (cur_slot == 1) ? (dbg.pc + 1) : dbg.pc;
        cpu.sp_link++; next_pc = word_addr; next_slot = 0; return true;
    } else if (op == 7) {
        cpu.sp_link--; next_pc = cpu.call_stack[cpu.sp_link & 7]; next_slot = 0; return true;
    } else if (op == 8) {
        cpu.s_base = (uint32_t)r.rdata_u32;
    } else if (op == 9) {
        cpu.regs[1] = trit_negate(cpu.regs[1], 18); dbg.omega = trit_sign18(cpu.regs[1]);
    } else if (op == 10 || (op == 11 && dbg.omega == TRIT_NEG) || (op == 12 && dbg.omega == TRIT_ZERO)) {
        next_pc = word_addr; next_slot = 0; return true;
    } else if (op == 13) {
        if (eff_off == 0 && cpu.s_base == 0) { dbg.halted = true; return true; }
        if (dbg.omega == TRIT_POS) { next_pc = word_addr; next_slot = 0; return true; }
    }
    return false;
}

bool cpu_step_once(
    CpuContext &cpu, CpuDebugState &dbg,
    mem_word32_t *ram_bram, volatile uint32_t *perif_axi, volatile uint32_t *ddr_axi
) {
#pragma HLS INLINE off
#pragma HLS ALLOCATION function instances=exec_setun9 limit=1
#pragma HLS ALLOCATION function instances=mcu_transact limit=1
    if (dbg.halted) return false;
    McuResponse ir = mcu_transact({true, false, false, dbg.pc * 4, WORD20_ZERO, 0}, ram_bram, perif_axi, ddr_axi);
    word20_t w = ir.rdata_t20;
    trit_t t9_vliw = w.range(19, 18);

    uint32_t next_pc = dbg.pc + (dbg.slot == 1 ? 1 : 0);
    uint8_t next_slot = (dbg.slot == 0) ? 1 : 0;
    uint8_t run_slots = (t9_vliw == TRIT_POS && dbg.slot == 0) ? 2 : 1;

    for (uint8_t s = 0; s < run_slots; s++) {
#pragma HLS PIPELINE off
        uint8_t cur_s = (run_slots == 2) ? s : dbg.slot;
        if (run_slots == 2) { next_pc = dbg.pc + 1; next_slot = 0; }
        word20_t sl = (cur_s == 0) ? w.range(37, 20) : w.range(17, 0);
        bool jumped = exec_setun9(sl, cur_s, cpu, dbg, next_pc, next_slot, ram_bram, perif_axi, ddr_axi);
        if (jumped || dbg.halted) break;
    }
    dbg.pc = next_pc; dbg.slot = next_slot; dbg.cycles++;
    return !dbg.halted;
}
