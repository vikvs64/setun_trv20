#include "../include/trv20_cdu.hpp"

static void send_u32(hls::stream<uint8_t> &tx, uint32_t v) {
#pragma HLS INLINE
    tx.write(v & 0xFF); tx.write((v >> 8) & 0xFF);
    tx.write((v >> 16) & 0xFF); tx.write((v >> 24) & 0xFF);
}

static uint32_t recv_u32(hls::stream<uint8_t> &rx) {
#pragma HLS INLINE
    uint32_t b0 = rx.read(), b1 = rx.read(), b2 = rx.read(), b3 = rx.read();
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
}

void trv20_cdu_hls(
    hls::stream<uint8_t> &uart_rx, hls::stream<uint8_t> &uart_tx,
    uint32_t cpu_taddr, uint32_t cpu_twdata, uint8_t cpu_twe, uint32_t *cpu_trdata,
    uint32_t *mcu_taddr, uint32_t *mcu_twdata, uint8_t *mcu_twe, uint32_t mcu_trdata,
    uint8_t *cpu_dbg_cmd, uint8_t *cpu_dbg_reg_idx, uint32_t *cpu_dbg_reg_wdata,
    uint32_t cpu_dbg_reg_rdata, uint32_t cpu_dbg_pc, uint8_t cpu_dbg_status
) {
#pragma HLS INTERFACE axis port=uart_rx
#pragma HLS INTERFACE axis port=uart_tx
#pragma HLS INTERFACE s_axilite port=cpu_taddr bundle=s_axi_cpu_tbus
#pragma HLS INTERFACE s_axilite port=cpu_twdata bundle=s_axi_cpu_tbus
#pragma HLS INTERFACE s_axilite port=cpu_twe bundle=s_axi_cpu_tbus
#pragma HLS INTERFACE s_axilite port=cpu_trdata bundle=s_axi_cpu_tbus
#pragma HLS INTERFACE ap_ctrl_none port=return
#pragma HLS INTERFACE ap_none port=mcu_taddr
#pragma HLS INTERFACE ap_none port=mcu_twdata
#pragma HLS INTERFACE ap_none port=mcu_twe
#pragma HLS INTERFACE ap_none port=mcu_trdata
#pragma HLS INTERFACE ap_none port=cpu_dbg_cmd
#pragma HLS INTERFACE ap_none port=cpu_dbg_reg_idx
#pragma HLS INTERFACE ap_none port=cpu_dbg_reg_wdata
#pragma HLS INTERFACE ap_none port=cpu_dbg_reg_rdata
#pragma HLS INTERFACE ap_none port=cpu_dbg_pc
#pragma HLS INTERFACE ap_none port=cpu_dbg_status

    static bool bp_en[4] = {false, false, false, false};
    static uint32_t bp_pc[4] = {0, 0, 0, 0};
    static uint8_t bp_sl[4] = {0, 0, 0, 0};
    static bool running = false, reading_regs = false;
    static uint32_t step_budget = 0, mem_addr = 0;
    static uint16_t mem_rem = 0;
    static uint8_t mem_cmd = 0, reg_cnt = 0;

    *mcu_taddr = cpu_taddr; *mcu_twdata = cpu_twdata; *mcu_twe = cpu_twe;
    *cpu_trdata = mcu_trdata;
    uint8_t out_cmd = CPU_DBG_NOP, out_ridx = 0; uint32_t out_rwdata = 0;

    if (reading_regs) {
        out_ridx = reg_cnt; send_u32(uart_tx, cpu_dbg_reg_rdata);
        reg_cnt++; if (reg_cnt >= 27) reading_regs = false;
    } else if (mem_rem > 0) {
        *mcu_taddr = mem_addr;
        if (mem_cmd == CDU_CMD_WRITE_MEM) { *mcu_twdata = recv_u32(uart_rx); *mcu_twe = 1; }
        else { *mcu_twe = 0; send_u32(uart_tx, mcu_trdata); }
        mem_addr++; mem_rem--;
        if (mem_rem == 0 && mem_cmd == CDU_CMD_WRITE_MEM) uart_tx.write(0x06);
    } else if (!uart_rx.empty()) {
        uint8_t c = uart_rx.read();
        if (c == CDU_CMD_PING) uart_tx.write(0x54);
        else if (c == CDU_CMD_HALT) { running = false; step_budget = 0; out_cmd = CPU_DBG_HALT; uart_tx.write(cpu_dbg_status); send_u32(uart_tx, cpu_dbg_pc); }
        else if (c == CDU_CMD_STEP) { uint32_t s = recv_u32(uart_rx); running = true; step_budget = s ? s : 1; out_cmd = CPU_DBG_STEP; }
        else if (c == CDU_CMD_RUN)  { running = true; step_budget = 0xFFFFFFFFU; out_cmd = CPU_DBG_RUN; }
        else if (c == CDU_CMD_RESET){ running = false; step_budget = 0; out_cmd = CPU_DBG_RESET; uart_tx.write(0); send_u32(uart_tx, 0x79797979U); }
        else if (c == CDU_CMD_READ_REGS) { reading_regs = true; reg_cnt = 0; }
        else if (c == CDU_CMD_WRITE_REG) { out_ridx = uart_rx.read(); out_rwdata = recv_u32(uart_rx); out_cmd = CPU_DBG_WRITE_REG; uart_tx.write(0x06); }
        else if (c == CDU_CMD_READ_MEM || c == CDU_CMD_WRITE_MEM) { mem_cmd = c; mem_addr = recv_u32(uart_rx); mem_rem = uart_rx.read(); }
        else if (c == CDU_CMD_SET_BP) { uint8_t id = uart_rx.read() & 3, en = uart_rx.read(), sl = uart_rx.read() & 1; uint32_t pc = recv_u32(uart_rx); bp_en[id] = (en != 0); bp_sl[id] = sl; bp_pc[id] = pc; uart_tx.write(0x06); }
    } else if (running && step_budget > 0) {
        step_budget--; uint8_t cur_sl = (cpu_dbg_status >> 2) & 1;
        for (int i = 0; i < 4; i++) { if (bp_en[i] && bp_pc[i] == cpu_dbg_pc && bp_sl[i] == cur_sl) { running = false; out_cmd = CPU_DBG_HALT; } }
        if ((cpu_dbg_status & 1) || step_budget == 0) { running = false; out_cmd = CPU_DBG_HALT; }
    }
    *cpu_dbg_cmd = out_cmd; *cpu_dbg_reg_idx = out_ridx; *cpu_dbg_reg_wdata = out_rwdata;
}
