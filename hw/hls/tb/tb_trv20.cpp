#include <iostream>
#include "../include/trv20_cpu.hpp"
#include "../include/trv20_codec.hpp"

static ap_uint<6> enc3(int v) {
    ap_uint<6> r = 0; int u = v + 13;
    for (int i = 0; i < 3; i++) {
        int d = u % 3; u /= 3;
        r.range(i * 2 + 1, i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return r;
}

static word20_t pack_full_w20(int op, int rd, int rs1, int rs2, int funct, int imm5_lo) {
    word20_t w = 0x5555555555ULL;
    if (op == -10) { w.range(9, 0) = TRYTE_DEC_LUT[(uint8_t)(imm5_lo + 121)]; }
    else { w.range(9, 0) = TRYTE_DEC_LUT[(uint8_t)(imm5_lo + 121)]; w.range(13, 8) = enc3(funct); w.range(19, 14) = enc3(rs2 - 13); }
    w.range(25, 20) = enc3(rs1 - 13); w.range(31, 26) = enc3(rd - 13);
    w.range(37, 32) = enc3(op); w.range(39, 38) = TRIT_POS;
    return w;
}

int main() {
    uint32_t dbg_rdata = 0, dbg_pc = 0; uint8_t dbg_status = 0;
    word20_t tbus_out = 0, tbus_in = 0x5555555555ULL;
    bool tbus_as = false, tbus_we = false, tbus_valid = false;

    // 1. Сброс CPU
    trv20_cpu_hls(CPU_DBG_RESET, 0, 0, &dbg_rdata, &dbg_pc, &dbg_status,
                  &tbus_out, tbus_in, 0, &tbus_as, &tbus_we, &tbus_valid, true);
    if (dbg_pc != 0x79797979U) return 1;

    // 2. Шаг 1: ADDI t15, t0, 22 (0x7979798F)
    tbus_in = pack_full_w20(-10, 15, 0, 0, 0, 22);
    trv20_cpu_hls(CPU_DBG_STEP, 0, 0, &dbg_rdata, &dbg_pc, &dbg_status,
                  &tbus_out, tbus_in, 0, &tbus_as, &tbus_we, &tbus_valid, true);

    // 3. Проверка регистра t15 через порт отладки
    trv20_cpu_hls(CPU_DBG_READ_REG, 15, 0, &dbg_rdata, &dbg_pc, &dbg_status,
                  &tbus_out, tbus_in, 0, &tbus_as, &tbus_we, &tbus_valid, true);
    if (dbg_rdata != 0x7979798FU || dbg_pc != 0x7979797AU) {
        std::cerr << "FAIL T-Bus-20 CPU: r15=0x" << std::hex << dbg_rdata << " pc=0x" << dbg_pc << std::endl;
        return 2;
    }
    std::cout << "✅ trv20_cpu_hls (T-Bus-20 40-bit interface, 3 adders) CSim PASSED!" << std::endl;
    return 0;
}
