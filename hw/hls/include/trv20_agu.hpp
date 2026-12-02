#ifndef TRV20_AGU_HPP
#define TRV20_AGU_HPP
#include "trv20_types.hpp"
struct AguResult {
    int32_t eff_addr;
    bool update_index;
    uint8_t index_reg_addr;
    tword_t new_index_val;
};
AguResult compute_address(const DecodedInst &d, const tword_t &base_val, const tword_t &idx_val);
#endif

