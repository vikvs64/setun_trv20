#ifndef TRV20_ALU_HPP
#define TRV20_ALU_HPP
#include "trv20_types.hpp"
struct AluResult {
    tword_t data;
    trit_t omega;
};
AluResult execute_alu(AluOp op, const tword_t &a, const tword_t &b, bool setun_mode);
#endif

