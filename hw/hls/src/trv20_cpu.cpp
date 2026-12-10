#include "../include/trv20_cpu.hpp"
#include "../include/trv20_codec.hpp"

static word20_t int_to_word20(int64_t val) {
#pragma HLS INLINE
    int64_t bias = 1743392200LL; // (3^20 - 1) / 2
    uint64_t u = (uint64_t)(val + bias);
    word20_t w = 0;
    for (int i = 0; i < 20; i++) {
#pragma HLS UNROLL
        uint8_t d = u % 3;
        u /= 3;
        w.range(i * 2 + 1, i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return w;
}

static int32_t word20_to_int18(word20_t w) {
#pragma HLS INLINE
    int32_t acc = 0, p3 = 1;
    for (int i = 0; i < 18; i++) {
#pragma HLS UNROLL
        trit_t t = w.range(i * 2 + 1, i * 2);
        int32_t d = (t == TRIT_POS) ? 1 : ((t == TRIT_NEG) ? -1 : 0);
        acc += d * p3;
        p3 *= 3;
    }
    return acc;
}

static int8_t slot_trits_to_int(word20_t w, int lo, int hi) {
#pragma HLS INLINE
    int8_t acc = 0, p3 = 1;
    for (int i = lo; i <= hi; i++) {
#pragma HLS UNROLL
        trit_t t = w.range(i * 2 + 1, i * 2);
        int8_t d = (t == TRIT_POS) ? 1 : ((t == TRIT_NEG) ? -1 : 0);
        acc += d * p3;
        p3 *= 3;
    }
    return acc;
}

static uint8_t calc_omega(int32_t val) {
#pragma HLS INLINE
    return (val > 0) ? TRIT_POS : ((val < 0) ? TRIT_NEG : TRIT_ZERO);
}

void cpu_init(CpuContext &cpu, CpuDebugState &dbg) {
    word20_t z = int_to_word20(0);
    for (int i = 0; i < 27; i++) {
#pragma HLS UNROLL
        cpu.regs[i] = z;
    }
    for (int i = 0; i < 8; i++) cpu.call_stack[i] = 0;
    cpu.sp_link = 0;
    cpu.s_base = 0;
    cpu.fpu_req_valid = false;
    dbg = {0, 0, (uint8_t)TRIT_ZERO, false, false, 0};
}

static bool exec_setun9(
    word20_t sl, uint8_t cur_slot, CpuContext &cpu, CpuDebugState &dbg,
    uint32_t &next_pc, uint8_t &next_slot,
    mem_word32_t *ram, volatile uint32_t *perif, volatile uint32_t *ddr
) {
    trit_t mod_t = sl.range(1, 0);
    int8_t op    = slot_trits_to_int(sl, 1, 3);
    int8_t addr  = slot_trits_to_int(sl, 4, 8);
    int32_t f_val = slot_trits_to_int(cpu.regs[3], 0, 4);
    int32_t mod_v = (mod_t == TRIT_POS) ? 1 : ((mod_t == TRIT_NEG) ? -1 : 0);
    int32_t eff_off = addr + mod_v * f_val;
    uint32_t byte_addr = cpu.s_base + (uint32_t)(eff_off * 4);
    uint32_t word_addr = byte_addr >> 2;
    int32_t s_val = word20_to_int18(cpu.regs[1]);

    if (op == 0) {} // NOP
    else if (op == -13) { // LD
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        cpu.regs[1] = r.rdata_t20; dbg.omega = calc_omega(word20_to_int18(r.rdata_t20));
    } else if (op == -12) { // LDF
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        cpu.regs[3] = r.rdata_t20;
    } else if (op == -9) { // ST
        mcu_transact({true, true, false, byte_addr, cpu.regs[1], 0}, ram, perif, ddr);
    } else if (op == -4) { // ADD
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        int32_t res = s_val + word20_to_int18(r.rdata_t20);
        cpu.regs[1] = int_to_word20(res); dbg.omega = calc_omega(res);
    } else if (op == -3) { // SUB
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        int32_t res = s_val - word20_to_int18(r.rdata_t20);
        cpu.regs[1] = int_to_word20(res); dbg.omega = calc_omega(res);
    } else if (op == -2) { // MUL (18x18 -> 36т, масштаб 3^15)
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        int64_t prod = (int64_t)s_val * (int64_t)word20_to_int18(r.rdata_t20);
        int32_t hi = (int32_t)(prod / 14348907LL);
        cpu.regs[1] = int_to_word20(hi); dbg.omega = calc_omega(hi);
    } else if (op == -1) { // ADDF
        cpu.regs[3] = int_to_word20(f_val + eff_off);
    } else if (op == 4) { // IN (MMIO мост 3x6 трит)
        McuResponse r = mcu_transact({true, false, false, byte_addr, 0, 0}, ram, perif, ddr);
        cpu.regs[1] = r.rdata_t20; dbg.omega = calc_omega(word20_to_int18(r.rdata_t20));
    } else if (op == 5) { // OUT (MMIO мост 3x6 трит)
        mcu_transact({true, true, false, byte_addr, cpu.regs[1], 0}, ram, perif, ddr);
    } else if (op == 6) { // CALL
        cpu.call_stack[cpu.sp_link & 7] = (cur_slot == 1) ? (dbg.pc + 1) : dbg.pc;
        cpu.sp_link++; next_pc = word_addr; next_slot = 0; return true;
    } else if (op == 7) { // RET
        cpu.sp_link--; next_pc = cpu.call_stack[cpu.sp_link & 7]; next_slot = 0; return true;
    } else if (op == 8) { // SBASE
        McuResponse r = mcu_transact({true, false, true, byte_addr, 0, 0}, ram, perif, ddr);
        cpu.s_base = (uint32_t)r.rdata_u32;
    } else if (op == 9) { // INV
        cpu.regs[1] = int_to_word20(-s_val); dbg.omega = calc_omega(-s_val);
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
    if (dbg.halted) return false;
    McuResponse ir = mcu_transact({true, false, false, dbg.pc * 4, 0, 0}, ram_bram, perif_axi, ddr_axi);
    word20_t w = ir.rdata_t20;
    trit_t t9_vliw = w.range(19, 18);

    uint32_t next_pc = dbg.pc + (dbg.slot == 1 ? 1 : 0);
    uint8_t next_slot = (dbg.slot == 0) ? 1 : 0;

    if (t9_vliw == TRIT_POS && dbg.slot == 0) {
        // Параллельное VLIW-выполнение обоих слотов за 1 такт!
        next_pc = dbg.pc + 1; next_slot = 0;
        bool jumped = exec_setun9(w.range(37, 20), 0, cpu, dbg, next_pc, next_slot, ram_bram, perif_axi, ddr_axi);
        if (!jumped && !dbg.halted) {
            exec_setun9(w.range(17, 0), 1, cpu, dbg, next_pc, next_slot, ram_bram, perif_axi, ddr_axi);
        }
    } else {
        word20_t sl = (dbg.slot == 0) ? w.range(37, 20) : w.range(17, 0);
        exec_setun9(sl, dbg.slot, cpu, dbg, next_pc, next_slot, ram_bram, perif_axi, ddr_axi);
    }
    dbg.pc = next_pc; dbg.slot = next_slot; dbg.cycles++;
    return !dbg.halted;
}
