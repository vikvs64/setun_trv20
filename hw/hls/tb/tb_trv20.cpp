#include <hls_stream.h>
#include <iostream>
#include "../include/trv20_types.hpp"
#include "../include/trv20_codec.hpp"

void trv20_soc_top(
    hls::stream<uint8_t> &cdu_uart_rx,
    hls::stream<uint8_t> &cdu_uart_tx,
    mem_word32_t          ram_bram[16384],
    volatile uint32_t    *perif_axi,
    volatile uint32_t    *ddr_axi,
    uint32_t             *debug_pc_out,
    uint8_t              *debug_halted_out
);

static void send_u32(hls::stream<uint8_t> &s, uint32_t v) {
    s.write(v & 0xFF); s.write((v >> 8) & 0xFF);
    s.write((v >> 16) & 0xFF); s.write((v >> 24) & 0xFF);
}

static uint32_t recv_u32(hls::stream<uint8_t> &s) {
    uint32_t b0 = s.read(), b1 = s.read(), b2 = s.read(), b3 = s.read();
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

static word20_t make_setun9(int op, int addr, int mod) {
    word20_t sl = 0;
    sl.range(1, 0) = (mod > 0) ? TRIT_POS : ((mod < 0) ? TRIT_NEG : TRIT_ZERO);
    int u_op = op + 13;
    for (int i = 0; i < 3; i++) {
        int d = u_op % 3; u_op /= 3;
        sl.range(2 + i * 2 + 1, 2 + i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    int u_a = addr + 121;
    for (int i = 0; i < 5; i++) {
        int d = u_a % 3; u_a /= 3;
        sl.range(8 + i * 2 + 1, 8 + i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return sl;
}

static uint32_t pack_setun_pair(word20_t s0, word20_t s1, bool vliw = false) {
    word20_t w = 0;
    w.range(17, 0)  = s1.range(17, 0);
    w.range(19, 18) = vliw ? TRIT_POS : TRIT_ZERO;
    w.range(37, 20) = s0.range(17, 0);
    w.range(39, 38) = TRIT_ZERO;
    return (uint32_t)pack_word20_to_u32(w);
}

int main() {
    hls::stream<uint8_t> rx, tx;
    static mem_word32_t ram[16384];
    static uint32_t perif[256] = {0}, ddr[1024] = {0};
    uint32_t pc_out = 0; uint8_t halted_out = 0;
    for (int i = 0; i < 16384; i++) ram[i] = 0x79797979;

    // 1. Загрузка программы (PC=0: LD 10 | ADD 11; PC=1: ST 12 | HALT) и данных ([10]=25, [11]=17)
    uint32_t prog0 = pack_setun_pair(make_setun9(-13, 10, 0), make_setun9(-4, 11, 0));
    uint32_t prog1 = pack_setun_pair(make_setun9(-9,  12, 0), make_setun9(13,  0, 0));

    rx.write(CDU_CMD_WRITE_MEM); send_u32(rx, 0); rx.write(2);
    send_u32(rx, prog0); send_u32(rx, prog1);
    trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    if (tx.read() != 0x06) return 1;

    rx.write(CDU_CMD_WRITE_MEM); send_u32(rx, 40); rx.write(2);
    send_u32(rx, 0x79797992); // [10] = 25
    send_u32(rx, 0x7979798A); // [11] = 17
    trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    if (tx.read() != 0x06) return 2;

    // 2. Установка аппаратной точки останова BP0 на [PC=1, slot=0]
    rx.write(CDU_CMD_SET_BP); rx.write(0); rx.write(1); rx.write(0); send_u32(rx, 1);
    trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    if (tx.read() != 0x06) return 3;

    // 3. Запуск RUN: ядро должно выполнить оба слота PC=0 и остановиться на BP0 (PC=1.0)
    rx.write(CDU_CMD_RUN);
    for (int t = 0; t < 10; t++) trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    if (pc_out != 1 || halted_out != 0) {
        std::cerr << "FAIL: Expected stop at BP0 (PC=1), got PC=" << pc_out << std::endl;
        return 4;
    }

    // 4. Чтение всех 27 регистров через CDU и проверка t1 (S) == 42 (0x797979A3)
    rx.write(CDU_CMD_READ_REGS);
    trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    uint32_t regs_raw[27];
    for (int i = 0; i < 27; i++) regs_raw[i] = recv_u32(tx);
    if (regs_raw[1] != 0x797979A3) {
        std::cerr << "FAIL: Expected S=42 (0x797979A3), got 0x" << std::hex << regs_raw[1] << std::endl;
        return 5;
    }

    // 5. Дошагиваем ST 12 и HALT, проверяем ячейку памяти [12] == 42
    rx.write(CDU_CMD_STEP); send_u32(rx, 2);
    for (int t = 0; t < 4; t++) trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    if (halted_out != 1) return 6;

    rx.write(CDU_CMD_READ_MEM); send_u32(rx, 48); rx.write(1);
    trv20_soc_top(rx, tx, ram, perif, ddr, &pc_out, &halted_out);
    uint32_t res_mem = recv_u32(tx);
    if (res_mem != 0x797979A3) {
        std::cerr << "FAIL: Expected MEM[12]=42 (0x797979A3), got 0x" << std::hex << res_mem << std::endl;
        return 7;
    }

    std::cout << "✅ CSim FULL PASSED: Program load, BP0 hit at PC=1, S=42, MEM[12]=42, HALT!" << std::endl;
    return 0;
}
