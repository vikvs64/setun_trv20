#ifndef TRV20_CPU_HPP
#define TRV20_CPU_HPP

#include "trv20_types.hpp"

// Команды отладочного порта dbg_cmd (от CDU)
enum CpuDbgCmd : uint8_t {
    CPU_DBG_NOP       = 0,
    CPU_DBG_RUN       = 1,
    CPU_DBG_HALT      = 2,
    CPU_DBG_STEP      = 3,
    CPU_DBG_RESET     = 4,
    CPU_DBG_READ_REG  = 5,
    CPU_DBG_WRITE_REG = 6
};

void trv20_cpu_hls(
    uint8_t            dbg_cmd,
    uint8_t            dbg_reg_idx,
    uint32_t           dbg_reg_wdata,
    uint32_t          *dbg_reg_rdata,
    uint32_t          *dbg_pc,
    uint8_t           *dbg_status,
    volatile uint32_t *tbus_axi
);

#endif
