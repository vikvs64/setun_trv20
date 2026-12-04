#ifndef TRV20_CODEC_HPP
#define TRV20_CODEC_HPP
#include "trv20_types.hpp"
tword_t unpack_word(pword_t raw);
pword_t pack_word(const tword_t &w);
int32_t trits_to_int_slice(ap_uint<40> bits, int start, int len);
ap_uint<40> int_to_trits_slice(int32_t val, int len);
#endif
