#ifndef TRV20_CODEC_HPP
#define TRV20_CODEC_HPP
#include "trv20_types.hpp"
tword_t unpack_word(pword_t raw);
pword_t pack_word(const tword_t &w);
int32_t trits_to_int_N(const trit_t *arr, int n);
void int_to_trits_N(int32_t val, trit_t *arr, int n);
#endif

