#ifndef TRV20_CDU_HPP
#define TRV20_CDU_HPP

#include <hls_stream.h>
#include "trv20_types.hpp"
#include "trv20_mcu.hpp"

struct HardwareBreakpoint {
    bool     enabled;
    uint32_t pc;
    uint8_t  slot;
};

struct CduContext {
    bool               cpu_running;
    uint32_t           step_budget;
    HardwareBreakpoint bp[4];
};

// Обработка одной команды отладчика sdb из входного байтового потока UART
void cdu_service_uart(
    hls::stream<uint8_t> &uart_rx,
    hls::stream<uint8_t> &uart_tx,
    CduContext           &ctx,
    CpuDebugState        &dbg,
    word20_t              regs[27],
    mem_word32_t         *ram_bram,
    volatile uint32_t    *perif_axi,
    volatile uint32_t    *ddr_axi
);

#endif // TRV20_CDU_HPP
