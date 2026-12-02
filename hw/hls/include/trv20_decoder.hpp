#ifndef TRV20_DECODER_HPP
#define TRV20_DECODER_HPP
#include "trv20_types.hpp"
DecodedInst decode_instruction(const tword_t &inst, ap_uint<1> slot_sel, trit_t omega);
#endif

