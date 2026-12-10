#ifndef TRV20_MCU_HPP
#define TRV20_MCU_HPP

#include "trv20_types.hpp"
#include "trv20_codec.hpp"

struct McuRequest {
    bool         valid;
    bool         write;
    bool         is_raw32;
    uint32_t     byte_addr;
    word20_t     wdata_t20;
    mem_word32_t wdata_u32;
};

struct McuResponse {
    bool         ready;
    word20_t     rdata_t20;
    mem_word32_t rdata_u32;
    TryteTag     tag;
};

McuResponse mcu_transact(
    const McuRequest &req,
    mem_word32_t *ram_bram,
    volatile uint32_t *perif_axi,
    volatile uint32_t *ddr_axi
);

#endif
