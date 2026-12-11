#ifndef TRV20_MCU_HPP
#define TRV20_MCU_HPP

#include "trv20_types.hpp"

void trv20_mcu_hls(
    uint32_t           t_addr,
    uint32_t           t_wdata,
    uint8_t            t_we,
    uint32_t          *t_rdata,
    volatile uint32_t *sys_axi
);

#endif
