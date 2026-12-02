#include "trv20_codec.hpp"
tword_t unpack_word(pword_t raw) {
    #pragma HLS INLINE off
    tword_t w;
    w.tag = TAG_VALID;
    for (int b_idx = 0; b_idx < 4; b_idx++) {
        #pragma HLS UNROLL
        uint8_t b = (raw >> (b_idx * 8)) & 0xFF;
        if (b > 242) {
            for (int i = 0; i < 5; i++) w.t[b_idx * 5 + i] = T_ERR;
            if (b == 243) w.tag = TAG_NULL;
            else if (b == 244) w.tag = TAG_PINF;
            else if (b == 245) w.tag = TAG_NINF;
            else if (b == 246) w.tag = TAG_NAN;
            else if (b == 247) w.tag = TAG_PTR;
            else if (b == 255) w.tag = TAG_END;
            else w.tag = TAG_ERR;
        } else {
            int rem = b;
            for (int i = 0; i < 5; i++) {
                #pragma HLS UNROLL
                // Прямое присвоение: остаток 0->T_NEG(0), 1->T_ZERO(1), 2->T_POS(2)
                w.t[b_idx * 5 + i] = (trit_t)(rem % 3);
                rem /= 3;
            }
        }
    }
    return w;
}
pword_t pack_word(const tword_t &w) {
    #pragma HLS INLINE off
    const int weights[5] = {1, 3, 9, 27, 81};
    pword_t res = 0;
    for (int b_idx = 0; b_idx < 4; b_idx++) {
        #pragma HLS UNROLL
        int acc = 0;
        for (int i = 0; i < 5; i++) {
            #pragma HLS UNROLL
            // Прямое умножение без перекодировки: T_NEG=0, T_ZERO=1, T_POS=2
            acc += (int)w.t[b_idx * 5 + i] * weights[i];
        }
        res |= ((uint32_t)(acc & 0xFF)) << (b_idx * 8);
    }
    return res;
}
int32_t trits_to_int_N(const trit_t *arr, int n) {
    #pragma HLS INLINE
    int32_t val = 0;
    int32_t pow3 = 1;
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        if (i < n) {
            // Смещение -1: (0 -> -1), (1 -> 0), (2 -> +1)
            int32_t d = (int32_t)arr[i] - 1;
            val += d * pow3;
            pow3 *= 3;
        }
    }
    return val;
}
void int_to_trits_N(int32_t val, trit_t *arr, int n) {
    #pragma HLS INLINE
    int32_t v = val;
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        if (i < n) {
            int32_t rem = v % 3;
            v /= 3;
            if (rem == 2 || rem == -1) { arr[i] = T_NEG; if (rem == 2) v += 1; }
            else if (rem == -2 || rem == 1) { arr[i] = T_POS; if (rem == -2) v -= 1; }
            else { arr[i] = T_ZERO; }
        }
    }
}

