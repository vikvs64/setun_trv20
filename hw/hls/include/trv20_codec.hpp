#ifndef TRV20_CODEC_HPP
#define TRV20_CODEC_HPP

#include "trv20_types.hpp"

// Кодирование 5 тритов (10 бит) в 1 трайт (8 бит, 0..242) за 1 такт LUT
inline tryte_byte_t encode_tryte5(tryte_trits_t t5) {
#pragma HLS INLINE
    const uint8_t w[5] = {1, 3, 9, 27, 81};
    uint8_t acc = 0;
    for (int i = 0; i < 5; i++) {
#pragma HLS UNROLL
        trit_t tr = t5.range(i * 2 + 1, i * 2);
        uint8_t digit = (tr == TRIT_POS) ? 2 : ((tr == TRIT_ZERO) ? 1 : 0);
        acc += digit * w[i];
    }
    return acc;
}

// Декодирование 1 трайта (8 бит) в 5 тритов (10 бит) и выделение тега (243..255)
inline tryte_trits_t decode_tryte5(tryte_byte_t b, TryteTag &tag) {
#pragma HLS INLINE
    if (b > TRYTE_MAX) {
        tag = static_cast<TryteTag>((uint8_t)b);
        // Возвращаем '00000' при теге
        tryte_trits_t z = 0;
        for (int i = 0; i < 5; i++) {
#pragma HLS UNROLL
            z.range(i * 2 + 1, i * 2) = TRIT_ZERO;
        }
        return z;
    }
    tag = TAG_NONE;
    uint8_t rem = b;
    tryte_trits_t res = 0;
    for (int i = 0; i < 5; i++) {
#pragma HLS UNROLL
        uint8_t d = rem % 3;
        rem = rem / 3;
        res.range(i * 2 + 1, i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return res;
}

// Упаковка 20-тритного слова (40 бит) в 32-битное слово памяти (4 трайта)
inline mem_word32_t pack_word20_to_u32(word20_t w20) {
#pragma HLS INLINE
    mem_word32_t out = 0;
    for (int b = 0; b < 4; b++) {
#pragma HLS UNROLL
        out.range(b * 8 + 7, b * 8) = encode_tryte5(w20.range(b * 10 + 9, b * 10));
    }
    return out;
}

// Распаковка 32-битного слова памяти в 20 тритов (40 бит) + старший тег
inline word20_t unpack_u32_to_word20(mem_word32_t raw, TryteTag &word_tag) {
#pragma HLS INLINE
    word20_t w20 = 0;
    word_tag = TAG_NONE;
    for (int b = 0; b < 4; b++) {
#pragma HLS UNROLL
        TryteTag t = TAG_NONE;
        w20.range(b * 10 + 9, b * 10) = decode_tryte5(raw.range(b * 8 + 7, b * 8), t);
        if (t != TAG_NONE) word_tag = t;
    }
    return w20;
}

// Конверсия 6 уравновешенных тритов (12 бит) в число 0..728 для моста периферии (3x6 трит)
inline uint16_t decode_6trits_u10(ap_uint<12> t6) {
#pragma HLS INLINE
    const uint16_t w[6] = {1, 3, 9, 27, 81, 243};
    uint16_t acc = 0;
    for (int i = 0; i < 6; i++) {
#pragma HLS UNROLL
        trit_t tr = t6.range(i * 2 + 1, i * 2);
        uint16_t d = (tr == TRIT_POS) ? 2 : ((tr == TRIT_ZERO) ? 1 : 0);
        acc += d * w[i];
    }
    return acc;
}

// Упаковка байта/кода 0..728 обратно в 6 уравновешенных тритов (12 бит)
inline ap_uint<12> encode_u10_to_6trits(uint16_t val) {
#pragma HLS INLINE
    uint16_t rem = (val > 728) ? 728 : val;
    ap_uint<12> res = 0;
    for (int i = 0; i < 6; i++) {
#pragma HLS UNROLL
        uint16_t d = rem % 3;
        rem = rem / 3;
        res.range(i * 2 + 1, i * 2) = (d == 2) ? TRIT_POS : ((d == 1) ? TRIT_ZERO : TRIT_NEG);
    }
    return res;
}

#endif // TRV20_CODEC_HPP
