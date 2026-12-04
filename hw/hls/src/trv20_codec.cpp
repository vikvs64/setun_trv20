#include "trv20_codec.hpp"
static const int32_t POW3[20] = {
    1, 3, 9, 27, 81, 243, 729, 2187, 6561, 19683,
    59049, 177147, 531441, 1594323, 4782969, 14348907,
    43046721, 129140163, 387420489, 1162261467
};
static const uint32_t BIAS3[21] = {
    0, 1, 4, 13, 40, 121, 364, 1093, 3280, 9841, 29524,
    88573, 265720, 797161, 2391484, 7174453, 21523360,
    64570081, 193710244, 581130733, 1743392200
};
tword_t unpack_word(pword_t raw) {
    #pragma HLS INLINE
    tword_t w;
    w.clear_zero();
    for (int b_idx = 0; b_idx < 4; b_idx++) {
        #pragma HLS UNROLL
        uint8_t b = (raw >> (b_idx * 8)) & 0xFF;
        if (b > 242) {
            for (int i = 0; i < 5; i++) w.set(b_idx * 5 + i, T_ERR);
            if (b == 243) w.tag = TAG_NULL;
            else if (b == 244) w.tag = TAG_PINF;
            else if (b == 245) w.tag = TAG_NINF;
            else if (b == 246) w.tag = TAG_NAN;
            else if (b == 247) w.tag = TAG_PTR;
            else if (b == 255) w.tag = TAG_END;
            else w.tag = TAG_ERR;
        } else {
            uint8_t rem = b;
            for (int i = 0; i < 5; i++) {
                #pragma HLS UNROLL
                uint8_t r = rem % 3;
                trit_t tr = (r == 2) ? T_POS : ((r == 1) ? T_ZERO : T_NEG);
                w.set(b_idx * 5 + i, tr);
                rem /= 3;
            }
        }
    }
    return w;
}
pword_t pack_word(const tword_t &w) {
    #pragma HLS INLINE
    const uint8_t weights[5] = {1, 3, 9, 27, 81};
    pword_t res = 0;
    for (int b_idx = 0; b_idx < 4; b_idx++) {
        #pragma HLS UNROLL
        uint8_t acc = 0;
        for (int i = 0; i < 5; i++) {
            #pragma HLS UNROLL
            trit_t tr = w.get(b_idx * 5 + i);
            uint8_t d = (tr == T_POS) ? 2 : ((tr == T_ZERO) ? 1 : 0);
            acc += d * weights[i];
        }
        res |= ((uint32_t)acc) << (b_idx * 8);
    }
    return res;
}
int32_t trits_to_int_slice(ap_uint<40> bits, int start, int len) {
    #pragma HLS INLINE
    #pragma HLS ARRAY_PARTITION variable=POW3 complete
    ap_int<32> val = 0;
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        if (i < len) {
            int idx = start + i;
            trit_t tr = (trit_t)bits.range(idx * 2 + 1, idx * 2);
            ap_int<32> d = (tr == T_POS) ? 1 : ((tr == T_NEG) ? -1 : 0);
            val += d * POW3[i];
        }
    }
    return (int32_t)val;
}
ap_uint<40> int_to_trits_slice(int32_t val, int len) {
    #pragma HLS INLINE
    #pragma HLS ARRAY_PARTITION variable=BIAS3 complete
    ap_uint<40> out = 0x5555555555ULL;
    uint32_t u = (uint32_t)((int64_t)val + (int64_t)BIAS3[len]);
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        if (i < len) {
            uint32_t r = u % 3;
            trit_t tr = (r == 2) ? T_POS : ((r == 1) ? T_ZERO : T_NEG);
            out.range(i * 2 + 1, i * 2) = tr;
            u /= 3;
        }
    }
    return out;
}
