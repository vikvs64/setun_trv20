#include "../include/trv20_cdu.hpp"
#include "../include/trv20_codec.hpp"

static void uart_send_u32(hls::stream<uint8_t> &tx, uint32_t val) {
#pragma HLS INLINE
    tx.write((uint8_t)(val & 0xFF));
    tx.write((uint8_t)((val >> 8) & 0xFF));
    tx.write((uint8_t)((val >> 16) & 0xFF));
    tx.write((uint8_t)((val >> 24) & 0xFF));
}

static uint32_t uart_recv_u32(hls::stream<uint8_t> &rx) {
#pragma HLS INLINE
    uint32_t b0 = rx.read();
    uint32_t b1 = rx.read();
    uint32_t b2 = rx.read();
    uint32_t b3 = rx.read();
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

static void send_status(hls::stream<uint8_t> &tx, const CpuDebugState &dbg) {
    uint8_t flags = (dbg.halted ? 1 : 0) | (dbg.hit_bp ? 2 : 0) | ((dbg.slot & 1) << 2) | ((dbg.omega & 3) << 3);
    tx.write(flags);
    uart_send_u32(tx, dbg.pc);
}

void cdu_service_uart(
    hls::stream<uint8_t> &uart_rx,
    hls::stream<uint8_t> &uart_tx,
    CduContext           &ctx,
    CpuDebugState        &dbg,
    word20_t              regs[27],
    mem_word32_t         *ram_bram,
    volatile uint32_t    *perif_axi,
    volatile uint32_t    *ddr_axi
) {
#pragma HLS INLINE off
    if (uart_rx.empty()) return;

    uint8_t cmd = uart_rx.read();
    if (cmd == CDU_CMD_PING) {
        uart_tx.write(0x54); // 'T' (TRV20 CDU Ready)
    }
    else if (cmd == CDU_CMD_HALT) {
        ctx.cpu_running = false;
        ctx.step_budget = 0;
        send_status(uart_tx, dbg);
    }
    else if (cmd == CDU_CMD_STEP) {
        uint32_t steps = uart_recv_u32(uart_rx);
        ctx.cpu_running = true;
        ctx.step_budget = (steps == 0) ? 1 : steps;
        dbg.hit_bp = false;
    }
    else if (cmd == CDU_CMD_RUN) {
        ctx.cpu_running = true;
        ctx.step_budget = 0xFFFFFFFF;
        dbg.hit_bp = false;
    }
    else if (cmd == CDU_CMD_RESET) {
        ctx.cpu_running = false;
        ctx.step_budget = 0;
        dbg.pc = 0;
        dbg.slot = 0;
        dbg.omega = TRIT_ZERO;
        dbg.halted = false;
        dbg.hit_bp = false;
        send_status(uart_tx, dbg);
    }
    else if (cmd == CDU_CMD_READ_REGS) {
        for (int i = 0; i < 27; i++) {
#pragma HLS PIPELINE off
            uart_send_u32(uart_tx, (uint32_t)pack_word20_to_u32(regs[i]));
        }
    }
    else if (cmd == CDU_CMD_WRITE_REG) {
        uint8_t idx = uart_rx.read();
        uint32_t raw = uart_recv_u32(uart_rx);
        if (idx >= 1 && idx < 27) {
            TryteTag tag = TAG_NONE;
            regs[idx] = unpack_u32_to_word20(raw, tag);
        }
        uart_tx.write(0x06); // ACK
    }
    else if (cmd == CDU_CMD_READ_MEM) {
        uint32_t addr = uart_recv_u32(uart_rx);
        uint16_t count = uart_rx.read();
        for (uint16_t i = 0; i < count; i++) {
#pragma HLS PIPELINE off
            McuRequest req = {true, false, true, addr + (i * 4), 0, 0};
            McuResponse resp = mcu_transact(req, ram_bram, perif_axi, ddr_axi);
            uart_send_u32(uart_tx, (uint32_t)resp.rdata_u32);
        }
    }
    else if (cmd == CDU_CMD_WRITE_MEM) {
        uint32_t addr = uart_recv_u32(uart_rx);
        uint16_t count = uart_rx.read();
        for (uint16_t i = 0; i < count; i++) {
#pragma HLS PIPELINE off
            uint32_t word = uart_recv_u32(uart_rx);
            McuRequest req = {true, true, true, addr + (i * 4), 0, word};
            mcu_transact(req, ram_bram, perif_axi, ddr_axi);
        }
        uart_tx.write(0x06); // ACK
    }
    else if (cmd == CDU_CMD_SET_BP) {
        uint8_t bp_id = uart_rx.read() & 0x03;
        uint8_t en    = uart_rx.read();
        uint8_t sl    = uart_rx.read() & 0x01;
        uint32_t pc   = uart_recv_u32(uart_rx);
        ctx.bp[bp_id].enabled = (en != 0);
        ctx.bp[bp_id].slot    = sl;
        ctx.bp[bp_id].pc      = pc;
        uart_tx.write(0x06); // ACK
    }
}
