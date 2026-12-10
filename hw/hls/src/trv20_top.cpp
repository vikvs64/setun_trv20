#include "../include/trv20_types.hpp"
#include "../include/trv20_mcu.hpp"
#include "../include/trv20_cdu.hpp"
#include "../include/trv20_cpu.hpp"

void trv20_core_hls(
    hls::stream<uint8_t> &cdu_uart_rx,
    hls::stream<uint8_t> &cdu_uart_tx,
    mem_word32_t          ram_bram[16384],
    volatile uint32_t    *gmem,
    uint32_t             *debug_pc_out,
    uint8_t              *debug_halted_out
) {
#pragma HLS INTERFACE axis port=cdu_uart_rx
#pragma HLS INTERFACE axis port=cdu_uart_tx
#pragma HLS INTERFACE bram port=ram_bram
#pragma HLS INTERFACE m_axi port=gmem offset=direct bundle=gmem depth=1024
#pragma HLS INTERFACE s_axilite port=debug_pc_out bundle=control
#pragma HLS INTERFACE s_axilite port=debug_halted_out bundle=control
#pragma HLS INTERFACE ap_ctrl_none port=return
#pragma HLS ALLOCATION function instances=mcu_transact limit=1

    static bool initialized = false;
    static CpuContext cpu;
    static CpuDebugState dbg;
    static CduContext cdu;

    if (!initialized) {
        cpu_init(cpu, dbg);
        cdu.cpu_running = false;
        cdu.step_budget = 0;
        for (int i = 0; i < 4; i++) cdu.bp[i] = {false, 0, 0};
        initialized = true;
    }

    cdu_service_uart(cdu_uart_rx, cdu_uart_tx, cdu, dbg, cpu.regs, ram_bram, gmem, gmem);

    if (cdu.cpu_running && cdu.step_budget > 0 && !dbg.halted) {
        cpu_step_once(cpu, dbg, ram_bram, gmem, gmem);
        cdu.step_budget--;
        for (int i = 0; i < 4; i++) {
            if (cdu.bp[i].enabled && cdu.bp[i].pc == dbg.pc && cdu.bp[i].slot == dbg.slot) {
                dbg.hit_bp = true;
                cdu.cpu_running = false;
            }
        }
        if (dbg.halted || cdu.step_budget == 0) {
            cdu.cpu_running = false;
        }
    }

    *debug_pc_out = dbg.pc;
    *debug_halted_out = dbg.halted ? 1 : 0;
}
