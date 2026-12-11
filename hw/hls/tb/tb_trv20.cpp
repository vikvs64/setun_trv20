#include <iostream>
#include "../include/trv20_cpu.hpp"
#include "../include/trv20_cdu.hpp"
#include "../include/trv20_mcu.hpp"
#include "../include/trv20_codec.hpp"

static void send_u32(hls::stream<uint8_t> &s, uint32_t v) {
    s.write(v & 0xFF); s.write((v >> 8) & 0xFF);
    s.write((v >> 16) & 0xFF); s.write((v >> 24) & 0xFF);
}

static uint32_t recv_u32(hls::stream<uint8_t> &s) {
    uint32_t b0 = s.read(), b1 = s.read(), b2 = s.read(), b3 = s.read();
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

static ap_uint<6> enc3(int v) {
    ap_uint<6> r = 0; int u = v + 13;
    for (int i = 0; i < 3; i++) {
        int d = u % 3; u /= 3;
        r.range(i * 2 + 1, i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return r;
}

static uint32_t pack_c9_pair(int op0, int rd0, int a0, int op1, int rd1, int a1, bool vliw) {
    word20_t w = 0x5555555555ULL;
    w.range(5, 0) = enc3(a1); w.range(11, 6) = enc3(rd1 - 13); w.range(17, 12) = enc3(op1);
    w.range(19, 18) = vliw ? TRIT_POS : TRIT_ZERO;
    w.range(25, 20) = enc3(a0); w.range(31, 26) = enc3(rd0 - 13); w.range(37, 32) = enc3(op0);
    w.range(39, 38) = TRIT_NEG;
    return (uint32_t)pack_word20_to_u32(w);
}

static uint32_t pack_full(int op, int rd, int rs1, int rs2, int funct, int imm5_lo) {
    word20_t w = 0x5555555555ULL;
    w.range(9, 0) = TRYTE_DEC_LUT[(uint8_t)(imm5_lo + 121)];
    w.range(13, 8) = enc3(funct); w.range(19, 14) = enc3(rs2 - 13);
    w.range(25, 20) = enc3(rs1 - 13); w.range(31, 26) = enc3(rd - 13);
    w.range(37, 32) = enc3(op); w.range(39, 38) = TRIT_POS;
    return (uint32_t)pack_word20_to_u32(w);
}

static uint32_t sys_mem[4096];
static uint32_t mcu_taddr = 0x79797979U, mcu_twdata = 0, mcu_trdata = 0x79797979U;
static uint8_t  mcu_twe = 0;
static uint8_t  dbg_cmd = 0, dbg_ridx = 0, dbg_status = 0;
static uint32_t dbg_rwdata = 0, dbg_rrdata = 0, dbg_pc = 0x79797979U;

static void step_soc_cycle(hls::stream<uint8_t> &rx, hls::stream<uint8_t> &tx) {
    trv20_mcu_hls(mcu_taddr, mcu_twdata, mcu_twe, &mcu_trdata, sys_mem);
    trv20_cdu_hls(rx, tx, 0x79797979U, 0, 0, &mcu_trdata,
                  &mcu_taddr, &mcu_twdata, &mcu_twe, mcu_trdata,
                  &dbg_cmd, &dbg_ridx, &dbg_rwdata, dbg_rrdata, dbg_pc, dbg_status);
    trv20_mcu_hls(mcu_taddr, mcu_twdata, mcu_twe, &mcu_trdata, sys_mem);
    trv20_cpu_hls(dbg_cmd, dbg_ridx, dbg_rwdata, &dbg_rrdata, &dbg_pc, &dbg_status, sys_mem);
}

int main() {
    hls::stream<uint8_t> rx, tx;
    for (int i = 0; i < 4096; i++) sys_mem[i] = 0x79797979U;

    // Программа в T-Bus адресах (от 0x79797979U):
    // +0: C.LI t1, 10 || C.LI t2, 12  (TRV20-C VLIW ||)
    // +1: ADD t15, t1, t2             (TRV20-Full -> t15 = 22)
    // +2: BR3 t15, -1, +2             (TRV20-Full -> прыжок на +4)
    // +3: ADDI t15, t0, -5            (пропускается)
    // +4: ECALL                       (HALT)
    uint32_t base_t = 0x79797979U;
    rx.write(CDU_CMD_WRITE_MEM); send_u32(rx, base_t); rx.write(5);
    send_u32(rx, pack_c9_pair(-9, 1, 10, -9, 2, 12, true));
    send_u32(rx, pack_full(-13, 15, 1, 2, 0, 0));
    send_u32(rx, pack_full(3, 0, 15, -1, 0, 2));
    send_u32(rx, pack_full(-10, 15, 0, 0, 0, -5));
    send_u32(rx, pack_full(13, 0, 0, 0, 0, 0));
    for (int k = 0; k < 6; k++) step_soc_cycle(rx, tx);
    if (tx.read() != 0x06) return 1;

    rx.write(CDU_CMD_RUN);
    for (int t = 0; t < 12; t++) step_soc_cycle(rx, tx);
    if ((dbg_status & 1) == 0 || dbg_pc != (base_t + 4)) {
        std::cerr << "FAIL HALT/PC: status=" << (int)dbg_status << " pc=0x" << std::hex << dbg_pc << std::endl;
        return 2;
    }

    // Проверка результата t15 = 22 (0x79797979 + 22 = 0x7979798F) через отладочный порт CPU
    trv20_cpu_hls(CPU_DBG_READ_REG, 15, 0, &dbg_rrdata, &dbg_pc, &dbg_status, sys_mem);
    if (dbg_rrdata != 0x7979798FU) {
        std::cerr << "FAIL t15: expected 0x7979798F, got 0x" << std::hex << dbg_rrdata << std::endl;
        return 3;
    }
    std::cout << "✅ 3-CORE SoC CSim PASSED: CDU + MCU + CPU (3 adders), TRV20-C VLIW ||, TRV20-Full BR3, t15=22!" << std::endl;
    return 0;
}
