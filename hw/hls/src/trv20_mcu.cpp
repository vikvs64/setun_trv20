#include "../include/trv20_mcu.hpp"
#include "../include/trv20_codec.hpp"

static uint32_t decode_packed_taddr(uint32_t t_addr) {
#pragma HLS INLINE off
#pragma HLS BIND_STORAGE variable=TRYTE_DEC_LUT type=rom_1p impl=lutram
    TryteTag tag = TAG_NONE;
    word20_t w_addr = unpack_u32_to_word20((mem_word32_t)t_addr, tag);
    trit_t win = w_addr.range(39, 38);
    uint32_t base = (win == TRIT_POS) ? 0x01000000U : ((win == TRIT_NEG) ? 0x10000000U : 0x00000000U);

    const int32_t w[10] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561, 19683};
    int32_t off = 0;
    for (int i = 0; i < 10; i++) {
#pragma HLS PIPELINE II=1
        trit_t t = w_addr.range(i * 2 + 1, i * 2);
        if (t == TRIT_POS) off += w[i];
        else if (t == TRIT_NEG) off -= w[i];
    }
    return base + (uint32_t)(off << 2);
}

void trv20_mcu_hls(
    uint32_t           t_addr,
    uint32_t           t_wdata,
    uint8_t            t_we,
    uint32_t          *t_rdata,
    volatile uint32_t *sys_axi
) {
#pragma HLS INTERFACE s_axilite port=t_addr bundle=s_axi_tbus
#pragma HLS INTERFACE s_axilite port=t_wdata bundle=s_axi_tbus
#pragma HLS INTERFACE s_axilite port=t_we bundle=s_axi_tbus
#pragma HLS INTERFACE s_axilite port=t_rdata bundle=s_axi_tbus
#pragma HLS INTERFACE s_axilite port=return bundle=s_axi_tbus
#pragma HLS INTERFACE m_axi port=sys_axi offset=direct bundle=m_axi_sys depth=1024

    uint32_t word_idx = decode_packed_taddr(t_addr) >> 2;
    if (t_we != 0) {
        sys_axi[word_idx] = t_wdata;
        *t_rdata = t_wdata;
    } else {
        *t_rdata = sys_axi[word_idx];
    }
}
