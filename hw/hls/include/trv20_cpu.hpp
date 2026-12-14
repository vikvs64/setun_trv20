#ifndef TRV20_CPU_HPP
#define TRV20_CPU_HPP

#include <hls_stream.h>
#include "trv20_types.hpp"

enum CpuDbgCmd : uint8_t {
    CPU_DBG_NOP       = 0,
    CPU_DBG_RUN       = 1,
    CPU_DBG_HALT      = 2,
    CPU_DBG_STEP      = 3,
    CPU_DBG_RESET     = 4,
    CPU_DBG_READ_REG  = 5,
    CPU_DBG_WRITE_REG = 6
};

// Проводные порты 20-тритной мультиплексированной шины T-Bus-20
void trv20_cpu_hls(
    uint8_t   dbg_cmd,
    uint8_t   dbg_reg_idx,
    uint32_t  dbg_reg_wdata,
    uint32_t *dbg_reg_rdata,
    uint32_t *dbg_pc,
    uint8_t  *dbg_status,
    // T-Bus-20 интерфейс к trv20_tbus_adapter
    word20_t *tbus_out,
    word20_t  tbus_in,
    ap_uint<4> tbus_err,
    bool     *tbus_as,
    bool     *tbus_we,
    bool     *tbus_valid,
    bool      tbus_ready
);

#endif
