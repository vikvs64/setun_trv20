#ifndef TRV20_CDU_HPP
#define TRV20_CDU_HPP

#include <hls_stream.h>
#include "trv20_types.hpp"
#include "trv20_cpu.hpp"

void trv20_cdu_hls(
    hls::stream<uint8_t> &uart_rx,
    hls::stream<uint8_t> &uart_tx,
    // Мастер-порт от CPU (T-Bus)
    uint32_t              cpu_taddr,
    uint32_t              cpu_twdata,
    uint8_t               cpu_twe,
    uint32_t             *cpu_trdata,
    // Слейв-порт к MCU (T-Bus)
    uint32_t             *mcu_taddr,
    uint32_t             *mcu_twdata,
    uint8_t              *mcu_twe,
    uint32_t              mcu_trdata,
    // Слейв-порт управления CPU (Debug Port)
    uint8_t              *cpu_dbg_cmd,
    uint8_t              *cpu_dbg_reg_idx,
    uint32_t             *cpu_dbg_reg_wdata,
    uint32_t              cpu_dbg_reg_rdata,
    uint32_t              cpu_dbg_pc,
    uint8_t               cpu_dbg_status
);

#endif
