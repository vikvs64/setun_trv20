#include "trv20_agu.hpp"
#include "trv20_codec.hpp"
AguResult compute_address(const DecodedInst &d, const tword_t &base_val, const tword_t &idx_val) {
    #pragma HLS INLINE off
    AguResult res = {};
    int32_t b_int = trits_to_int_N(base_val.t, 20);
    if (d.is_setun) {
        int32_t f_int = trits_to_int_N(idx_val.t, 5);
        res.eff_addr = b_int + d.imm;
        if (d.setun_mod == T_POS) res.eff_addr += f_int;
        else if (d.setun_mod == T_NEG) res.eff_addr -= f_int;
    } else if (d.use_pair) {
        int32_t i_int = trits_to_int_N(idx_val.t, 20);
        res.eff_addr = (d.inc_mode == T_NEG) ? (b_int + i_int - d.imm) : (b_int + i_int);
        if (d.inc_mode != T_ZERO) {
            res.update_index = true;
            res.index_reg_addr = (d.pair_id == 0) ? REG_IM : ((d.pair_id == 1) ? REG_I0 : REG_IP);
            int32_t next_idx = (d.inc_mode == T_POS) ? (i_int + d.imm) : (i_int - d.imm);
            int_to_trits_N(next_idx, res.new_index_val.t, 20);
        }
    } else {
        res.eff_addr = b_int + d.imm;
    }
    return res;
}

