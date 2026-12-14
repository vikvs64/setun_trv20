#include "../include/trv20_cpu.hpp"
#include "../include/trv20_codec.hpp"

static const int8_t TRITS3_LUT[64] = {-13, -12, -11, -12, -10, -9, -8, -9, -7, -6, -5, -6, -10, -9, -8, -9, -4, -3, -2, -3, -1, 0, 1, 0, 2, 3, 4, 3, -1, 0, 1, 0, 5, 6, 7, 6, 8, 9, 10, 9, 11, 12, 13, 12, 8, 9, 10, 9, -4, -3, -2, -3, -1, 0, 1, 0, 2, 3, 4, 3, -1, 0, 1, 0};
static const word20_t WORD20_ZERO = 0x5555555555ULL;
static const word20_t WORD20_ONE  = 0x5555555556ULL;

static void trit_fadd(trit_t a, trit_t b, trit_t cin, trit_t &sum, trit_t &cout) {
#pragma HLS INLINE
    int8_t va = (a == TRIT_POS) ? 1 : ((a == TRIT_NEG) ? -1 : 0);
    int8_t vb = (b == TRIT_POS) ? 1 : ((b == TRIT_NEG) ? -1 : 0);
    int8_t vc = (cin == TRIT_POS) ? 1 : ((cin == TRIT_NEG) ? -1 : 0);
    int8_t s = va + vb + vc;
    if (s > 1) { cout = TRIT_POS; s -= 3; } else if (s < -1) { cout = TRIT_NEG; s += 3; } else { cout = TRIT_ZERO; }
    sum = (s == 1) ? TRIT_POS : ((s == -1) ? TRIT_NEG : TRIT_ZERO);
}

static word20_t pc_adder(word20_t a, word20_t b, bool sub) {
#pragma HLS INLINE off
    word20_t r = WORD20_ZERO; trit_t c = TRIT_ZERO;
    for (int i = 0; i < 20; i++) {
#pragma HLS PIPELINE II=1
        trit_t bi = b.range(i * 2 + 1, i * 2);
        if (sub) bi = (bi == TRIT_POS) ? TRIT_NEG : ((bi == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
        trit_t s, cn; trit_fadd(a.range(i * 2 + 1, i * 2), bi, c, s, cn);
        r.range(i * 2 + 1, i * 2) = s; c = cn;
    }
    return r;
}

static word20_t agu_adder(word20_t a, word20_t b, bool sub) {
#pragma HLS INLINE off
    word20_t r = WORD20_ZERO; trit_t c = TRIT_ZERO;
    for (int i = 0; i < 20; i++) {
#pragma HLS PIPELINE II=1
        trit_t bi = b.range(i * 2 + 1, i * 2);
        if (sub) bi = (bi == TRIT_POS) ? TRIT_NEG : ((bi == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
        trit_t s, cn; trit_fadd(a.range(i * 2 + 1, i * 2), bi, c, s, cn);
        r.range(i * 2 + 1, i * 2) = s; c = cn;
    }
    return r;
}

static word20_t alu_adder(word20_t a, word20_t b, bool sub) {
#pragma HLS INLINE off
    word20_t r = WORD20_ZERO; trit_t c = TRIT_ZERO;
    for (int i = 0; i < 20; i++) {
#pragma HLS PIPELINE II=1
        trit_t bi = b.range(i * 2 + 1, i * 2);
        if (sub) bi = (bi == TRIT_POS) ? TRIT_NEG : ((bi == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
        trit_t s, cn; trit_fadd(a.range(i * 2 + 1, i * 2), bi, c, s, cn);
        r.range(i * 2 + 1, i * 2) = s; c = cn;
    }
    return r;
}

static word20_t trit_negate(word20_t a, int width = 20) {
#pragma HLS INLINE off
    word20_t r = WORD20_ZERO;
    for (int i = 0; i < width; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = a.range(i * 2 + 1, i * 2);
        r.range(i * 2 + 1, i * 2) = (t == TRIT_POS) ? TRIT_NEG : ((t == TRIT_NEG) ? TRIT_POS : TRIT_ZERO);
    }
    return r;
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
    const int8_t w[5] = {1, 3, 9, 27, 81}; int8_t acc = 0;
    for (int i = 0; i < 5; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = t5.range(i * 2 + 1, i * 2);
        if (t == TRIT_POS) acc += w[i]; else if (t == TRIT_NEG) acc -= w[i];
    }
    return acc;
}

static word20_t trit_mul_fp15(word20_t a, word20_t b) {
#pragma HLS INLINE off
    word20_t hi = WORD20_ZERO, lo = WORD20_ZERO, bs = b;
    for (int i = 0; i < 18; i++) {
#pragma HLS PIPELINE off
        trit_t bt = bs.range(1, 0); bs = (bs >> 2);
        if (bt != TRIT_ZERO) hi = alu_adder(hi, a, (bt == TRIT_NEG));
        lo = (lo >> 2); lo.range(39, 38) = hi.range(1, 0);
        hi = (hi >> 2); hi.range(39, 38) = TRIT_ZERO;
    }
    word20_t res = WORD20_ZERO;
    res.range(9, 0) = lo.range(39, 30); res.range(35, 10) = hi.range(25, 0);
    return res;
}

static word20_t trit_shift_norm(word20_t val, int8_t sh, bool is_norm, int8_t &norm_cnt) {
#pragma HLS INLINE off
    word20_t cur = val; norm_cnt = 0;
    uint8_t steps = is_norm ? 17 : (sh < 0 ? (uint8_t)(-sh) : (uint8_t)sh);
    if (steps > 18) steps = 18;
    for (uint8_t i = 0; i < steps; i++) {
#pragma HLS PIPELINE II=1
        if (is_norm && (cur.range(35, 34) != TRIT_ZERO || cur.range(35, 0) == 0x155555555ULL)) break;
        if (is_norm || sh > 0) { cur.range(35, 2) = cur.range(33, 0); cur.range(1, 0) = TRIT_ZERO; norm_cnt++; }
        else                   { cur.range(33, 0) = cur.range(35, 2); cur.range(35, 34) = TRIT_ZERO; }
    }
    return cur;
}

// 2-фазная транзакция по чистой 20-тритной мультиплексированной шине T-Bus-20
static word20_t tbus20_transact(
    word20_t addr_w, word20_t wdata_w, bool we,
    word20_t *tbus_out, word20_t tbus_in, ap_uint<4> tbus_err,
    bool *tbus_as, bool *tbus_we, bool *tbus_valid, bool tbus_ready, bool &bus_fault
) {
#pragma HLS INLINE off
    // Фаза 1: Адрес (tbus_as = 1)
    *tbus_out = addr_w; *tbus_as = true; *tbus_we = we; *tbus_valid = true;
    while (!tbus_ready) {
#pragma HLS PIPELINE II=1
    }
    if ((tbus_err & 0xF) != 0) { *tbus_valid = false; *tbus_as = false; bus_fault = true; return WORD20_ZERO; }

    // Фаза 2: Данные (tbus_as = 0)
    *tbus_out = wdata_w; *tbus_as = false; *tbus_valid = true;
    while (!tbus_ready) {
#pragma HLS PIPELINE II=1
    }
    word20_t rdata = tbus_in;
    if ((tbus_err & 0xF) != 0) bus_fault = true;
    *tbus_valid = false;
    return we ? wdata_w : rdata;
}

void trv20_cpu_hls(
    uint8_t dbg_cmd, uint8_t dbg_reg_idx, uint32_t dbg_reg_wdata,
    uint32_t *dbg_reg_rdata, uint32_t *dbg_pc, uint8_t *dbg_status,
    word20_t *tbus_out, word20_t tbus_in, ap_uint<4> tbus_err,
    bool *tbus_as, bool *tbus_we, bool *tbus_valid, bool tbus_ready
) {
#pragma HLS INTERFACE s_axilite port=dbg_cmd bundle=s_axi_dbg
#pragma HLS INTERFACE s_axilite port=dbg_reg_idx bundle=s_axi_dbg
#pragma HLS INTERFACE s_axilite port=dbg_reg_wdata bundle=s_axi_dbg
#pragma HLS INTERFACE s_axilite port=dbg_reg_rdata bundle=s_axi_dbg
#pragma HLS INTERFACE s_axilite port=dbg_pc bundle=s_axi_dbg
#pragma HLS INTERFACE s_axilite port=dbg_status bundle=s_axi_dbg
#pragma HLS INTERFACE ap_ctrl_none port=return
#pragma HLS INTERFACE ap_none port=tbus_out
#pragma HLS INTERFACE ap_none port=tbus_in
#pragma HLS INTERFACE ap_none port=tbus_err
#pragma HLS INTERFACE ap_none port=tbus_as
#pragma HLS INTERFACE ap_none port=tbus_we
#pragma HLS INTERFACE ap_none port=tbus_valid
#pragma HLS INTERFACE ap_none port=tbus_ready
#pragma HLS BIND_STORAGE variable=TRITS3_LUT type=rom_1p impl=lutram
#pragma HLS ALLOCATION function instances=tbus20_transact limit=1

    static word20_t regs[27];
    static word20_t call_stack[8];
    static uint8_t  sp_link = 0, slot = 0, omega = TRIT_ZERO;
    static word20_t pc = WORD20_ZERO, s_base = WORD20_ZERO;
    static bool     running = false, halted = false, fault = false, inited = false;
    TryteTag tag = TAG_NONE;

    *tbus_out = WORD20_ZERO; *tbus_as = false; *tbus_we = false; *tbus_valid = false;

    if (!inited || dbg_cmd == CPU_DBG_RESET) {
        for (int i = 0; i < 27; i++) {
#pragma HLS PIPELINE off
            regs[i] = WORD20_ZERO;
        }
        for (int i = 0; i < 8; i++) call_stack[i] = WORD20_ZERO;
        sp_link = 0; slot = 0; omega = TRIT_ZERO; pc = WORD20_ZERO; s_base = WORD20_ZERO;
        running = false; halted = false; fault = false; inited = true;
    }
    if (dbg_cmd == CPU_DBG_RUN)  running = true;
    if (dbg_cmd == CPU_DBG_HALT) running = false;
    if (dbg_cmd == CPU_DBG_WRITE_REG && dbg_reg_idx >= 1 && dbg_reg_idx < 27)
        regs[dbg_reg_idx] = unpack_u32_to_word20((mem_word32_t)dbg_reg_wdata, tag);
    *dbg_reg_rdata = (dbg_reg_idx < 27) ? (uint32_t)pack_word20_to_u32(regs[dbg_reg_idx]) : 0x79797979U;

    if ((running || dbg_cmd == CPU_DBG_STEP) && !halted) {
        word20_t w = tbus20_transact(pc, WORD20_ZERO, false, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault);
        if (fault) { halted = true; running = false; }
        else {
            trit_t fmt = w.range(39, 38);
            word20_t pc_p1 = pc_adder(pc, WORD20_ONE, false);
            word20_t next_pc = (fmt == TRIT_POS || slot == 1) ? pc_p1 : pc;
            uint8_t  next_slot = (fmt == TRIT_POS || slot == 1) ? 0 : 1;
            word20_t sl = (slot == 0) ? w.range(37, 20) : w.range(17, 0);
            int8_t op = (fmt == TRIT_POS) ? TRITS3_LUT[(uint8_t)w.range(37, 32)] : ((fmt == TRIT_NEG) ? TRITS3_LUT[(uint8_t)sl.range(17, 12)] : TRITS3_LUT[(uint8_t)sl.range(7, 2)]);
            uint8_t rd = (fmt == TRIT_POS) ? (uint8_t)(TRITS3_LUT[(uint8_t)w.range(31, 26)] + 13) : ((fmt == TRIT_NEG) ? (uint8_t)(TRITS3_LUT[(uint8_t)sl.range(11, 6)] + 13) : 1);
            uint8_t rs1 = (fmt == TRIT_POS) ? (uint8_t)(TRITS3_LUT[(uint8_t)w.range(25, 20)] + 13) : rd;
            uint8_t rs2 = (fmt == TRIT_POS) ? (uint8_t)(TRITS3_LUT[(uint8_t)w.range(19, 14)] + 13) : ((fmt == TRIT_NEG) ? (uint8_t)(TRITS3_LUT[(uint8_t)sl.range(5, 0)] + 13) : 1);
            int8_t funct = (fmt == TRIT_POS) ? TRITS3_LUT[(uint8_t)w.range(13, 8)] : 0;
            word20_t v1 = (rs1 == 0) ? WORD20_ZERO : regs[rs1], v2 = (rs2 == 0) ? WORD20_ZERO : regs[rs2];
            word20_t res = v1; bool wr_rd = false; int8_t dmy = 0;

            if (fmt == TRIT_ZERO) {
                trit_t mod_t = sl.range(1, 0);
                word20_t a20 = WORD20_ZERO; a20.range(9, 0) = sl.range(17, 8);
                word20_t f20 = WORD20_ZERO; f20.range(9, 0) = regs[3].range(9, 0);
                word20_t eff = (mod_t == TRIT_ZERO) ? a20 : agu_adder(a20, f20, (mod_t == TRIT_NEG));
                word20_t taddr = agu_adder(s_base, eff, false);
                bool is_w = (op == -10 || op == -9 || op == -8 || op == 5);
                bool need_m = (op == -13 || op == -12 || op == -11 || is_w || op == -4 || op == -3 || op == -2 || op == -7 || op == -6 || op == -5 || op == 1 || op == 2 || op == 4 || op == 8);
                word20_t mw = (op == -10) ? regs[3] : ((op == -8) ? regs[2] : v1);
                word20_t mr = need_m ? tbus20_transact(taddr, mw, is_w, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault) : WORD20_ZERO;
                if (op == -13 || op == 4) { res = mr; wr_rd = true; }
                else if (op == -12) { rd = 3; res = mr; wr_rd = true; }
                else if (op == -11) { rd = 2; res = mr; wr_rd = true; }
                else if (op == -4 || op == -3) { res = alu_adder(v1, mr, (op == -3)); wr_rd = true; }
                else if (op == -2) { res = trit_mul_fp15(v1, mr); wr_rd = true; }
                else if (op == -1 && mod_t != TRIT_ZERO) regs[3] = alu_adder(regs[3], a20, (mod_t == TRIT_NEG));
                else if (op == 1 || op == 2 || op == 3) { int8_t sh = trits5_to_int(mr.range(9, 0)); res = trit_shift_norm(v1, (op == 2) ? (int8_t)(-sh) : sh, (op == 3), dmy); wr_rd = true; if (op == 3) { word20_t fn = WORD20_ZERO; fn.range(9, 0) = TRYTE_DEC_LUT[(uint8_t)(dmy + 121)]; regs[3] = fn; } }
                else if (op == 6) { call_stack[sp_link & 7] = (slot == 1) ? pc_p1 : pc; sp_link++; next_pc = taddr; next_slot = 0; }
                else if (op == 7) { sp_link--; next_pc = call_stack[sp_link & 7]; next_slot = 0; }
                else if (op == 8) s_base = mr;
                else if (op == 9) { res = trit_negate(v1, 18); wr_rd = true; }
                else if (op == 10 || (op == 11 && omega == TRIT_NEG) || (op == 12 && omega == TRIT_ZERO) || (op == 13 && omega == TRIT_POS && !(eff == WORD20_ZERO && s_base == WORD20_ZERO))) { next_pc = taddr; next_slot = 0; }
                else if (op == 13 && eff == WORD20_ZERO && s_base == WORD20_ZERO) { halted = true; running = false; }
            } else if (fmt == TRIT_NEG) {
                int8_t a2 = TRITS3_LUT[(uint8_t)sl.range(5, 0)]; word20_t imm = WORD20_ZERO; imm.range(5, 0) = sl.range(5, 0);
                if (op == -13) { res = v2; wr_rd = true; }
                else if (op == -12 || op == -11) { res = alu_adder(v1, v2, (op == -11)); wr_rd = true; }
                else if (op == -10) { res = alu_adder(v1, imm, false); wr_rd = true; }
                else if (op == -9)  { res = imm; wr_rd = true; }
                else if (op == -5 || op == -4) { res = trit_shift_norm(v1, (op == -5) ? a2 : (int8_t)(-a2), false, dmy); wr_rd = true; }
                else if (op == -3)  { res = trit_negate(v1, 18); wr_rd = true; }
                else if (op == -2)  { word20_t nsp = agu_adder(regs[7], WORD20_ONE, true); regs[7] = nsp; tbus20_transact(nsp, v1, true, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault); }
                else if (op == -1)  { res = tbus20_transact(regs[7], WORD20_ZERO, false, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault); regs[7] = agu_adder(regs[7], WORD20_ONE, false); wr_rd = true; }
                else if (op == 6 || op == 10) { if (op == 6) regs[6] = pc_p1; next_pc = v1; next_slot = 0; }
            } else {
                word20_t imm20 = WORD20_ZERO; imm20.range(19, 0) = w.range(19, 0);
                if (op == -13) { res = (funct == -1) ? trit_mul_fp15(v1, v2) : alu_adder(v1, v2, (funct == 1)); wr_rd = true; }
                else if (op == -10) { res = alu_adder(v1, imm20, false); wr_rd = true; }
                else if (op == -8 || op == -7 || op == -2 || op == -1) { word20_t ea = agu_adder(v1, imm20, false); bool is_w = (op == -7 || op == -1); res = tbus20_transact(ea, v2, is_w, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault); wr_rd = !is_w; }
                else if (op == -6 || op == -5) { word20_t up = WORD20_ZERO; up.range(39, 20) = w.range(19, 0); res = (op == -6) ? alu_adder(up, pc, false) : up; wr_rd = true; }
                else if (op == -4 || op == -3) { res = pc_p1; wr_rd = true; next_pc = pc_adder((op == -4) ? pc : v1, imm20, false); }
                else if (op == 1 || op == 2) { uint8_t cmp = trit_sign18(alu_adder(v1, v2, true)); bool tk = (op == 1) ? ((funct == 0) ? (cmp == TRIT_ZERO) : (cmp != TRIT_ZERO)) : ((funct == -1) ? (cmp == TRIT_NEG) : (cmp != TRIT_NEG)); word20_t o7 = WORD20_ZERO; o7.range(13, 0) = w.range(19, 6); if (tk) next_pc = pc_adder(pc, o7, false); }
                else if (op == 3) { uint8_t s1 = trit_sign18(v1); word20_t o5 = WORD20_ZERO; if (s1 == TRIT_NEG) { o5.range(9, 0) = w.range(19, 10); next_pc = pc_adder(pc, o5, false); } else if (s1 == TRIT_POS) { o5.range(9, 0) = w.range(9, 0); next_pc = pc_adder(pc, o5, false); } }
                else if (op == 4 || op == 5) { int8_t pv = TRITS3_LUT[(uint8_t)w.range(19, 14)]; uint8_t bi = (pv == -1) ? 9 : ((pv == 0) ? 11 : 13); word20_t ea = agu_adder(regs[bi], regs[bi + 1], false); bool is_w = (op == 5); res = tbus20_transact(ea, (rd == 0) ? WORD20_ZERO : regs[rd], is_w, tbus_out, tbus_in, tbus_err, tbus_as, tbus_we, tbus_valid, tbus_ready, fault); wr_rd = !is_w; word20_t stp = WORD20_ZERO; stp.range(13, 0) = w.range(13, 0); regs[bi + 1] = agu_adder(regs[bi + 1], stp, false); }
                else if (op == 13) { halted = true; running = false; }
            }
            if (fault) { halted = true; running = false; }
            else if (wr_rd && rd != 0) { regs[rd] = res; omega = trit_sign18(res); }
            if (!halted && !fault) pc = next_pc;
            slot = next_slot;
        }
    }
    *dbg_pc = (uint32_t)pack_word20_to_u32(pc);
    *dbg_status = (halted ? 1 : 0) | (fault ? 2 : 0) | ((slot & 1) << 2) | ((omega & 3) << 3);
}
