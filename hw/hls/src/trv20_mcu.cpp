#include "../include/trv20_mcu.hpp"

McuResponse mcu_transact(
    const McuRequest &req,
    mem_word32_t *ram_bram,
    volatile uint32_t *perif_axi,
    volatile uint32_t *ddr_axi
) {
#pragma HLS INLINE off
    McuResponse resp = {false, 0, 0, TAG_NONE};
    if (!req.valid) return resp;

    uint8_t region = (req.byte_addr >> 24) & 0xFF;
    uint32_t word_offset = (req.byte_addr & 0x00FFFFFF) >> 2;

    if (region == REGION_RAM) {
        uint16_t bram_idx = word_offset & 0x3FFF;
        if (req.write) {
            ram_bram[bram_idx] = req.is_raw32 ? req.wdata_u32 : pack_word20_to_u32(req.wdata_t20);
        } else {
            mem_word32_t raw = ram_bram[bram_idx];
            resp.rdata_u32 = raw;
            resp.rdata_t20 = unpack_u32_to_word20(raw, resp.tag);
        }
        resp.ready = true;
    }
    else if (region == REGION_PERIF) {
        if (req.write) {
            perif_axi[word_offset] = req.is_raw32 ? (uint32_t)req.wdata_u32 : (uint32_t)(decode_6trits_u10(req.wdata_t20.range(11, 0)) & 0xFF);
        } else {
            uint32_t raw_io = perif_axi[word_offset];
            resp.rdata_u32 = raw_io;
            word20_t container = 0;
            for (int i = 0; i < 20; i++) {
#pragma HLS UNROLL
                container.range(i * 2 + 1, i * 2) = TRIT_ZERO;
            }
            container.range(11, 0) = encode_u10_to_6trits((uint16_t)(raw_io & 0xFF));
            if (raw_io != 0) container.range(37, 36) = TRIT_POS;
            resp.rdata_t20 = container;
        }
        resp.ready = true;
    }
    else if (region == REGION_DDR) {
        if (req.write) {
            ddr_axi[word_offset] = req.is_raw32 ? req.wdata_u32 : pack_word20_to_u32(req.wdata_t20);
        } else {
            mem_word32_t raw = ddr_axi[word_offset];
            resp.rdata_u32 = raw;
            resp.rdata_t20 = unpack_u32_to_word20(raw, resp.tag);
        }
        resp.ready = true;
    }
    return resp;
}
