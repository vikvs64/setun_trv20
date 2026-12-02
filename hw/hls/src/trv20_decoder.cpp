#include "trv20_decoder.hpp"
#include "trv20_codec.hpp"
DecodedInst decode_instruction(const tword_t &inst, ap_uint<1> slot_sel, trit_t omega) {
    #pragma HLS INLINE off
    DecodedInst d = {};
    trit_t slot[10];
    #pragma HLS ARRAY_PARTITION variable=slot complete
    for (int i = 0; i < 10; i++) {
        #pragma HLS UNROLL
        slot[i] = (slot_sel == 0) ? inst.t[10 + i] : inst.t[i];
    }
    if (slot[9] == T_ZERO) {
        d.is_setun = true;
        d.imm = trits_to_int_N(&slot[4], 5);
        int32_t op3 = trits_to_int_N(&slot[1], 3);
        d.setun_mod = slot[0];
        d.rs1 = REG_S;
        d.rd  = REG_S;
        switch (op3) {
            case 0:   d.alu_op = ALU_NOP; break;
            case -13: d.mem_read = true; d.reg_we = true; d.alu_op = ALU_PASS_B; break;
            case -9:  d.mem_write = true; d.rs2 = REG_S; break;
            case -4:  d.mem_read = true; d.reg_we = true; d.alu_op = ALU_ADD; break;
            case -3:  d.mem_read = true; d.reg_we = true; d.alu_op = ALU_SUB; break;
            case 10:  d.branch_en = true; break;
            case 11:  d.branch_en = (omega == T_NEG); break;
            case 12:  d.branch_en = (omega == T_ZERO); break;
            case 13:  if (d.imm == 0) d.is_halt = true; else d.branch_en = (omega == T_POS); break;
            default:  d.alu_op = ALU_NOP; break;
        }
    } else {
        d.is_setun = false;
        d.rd  = trits_to_int_N(&inst.t[8], 3) + 13;
        d.rs1 = trits_to_int_N(&inst.t[11], 3) + 13;
        d.rs2 = trits_to_int_N(&inst.t[14], 3) + 13;
        if (inst.t[19] == T_POS) {
            d.reg_we = true;
            int32_t f3 = trits_to_int_N(&inst.t[16], 3);
            d.alu_op = (f3 == 0) ? ALU_ADD : ((f3 == 1) ? ALU_SUB : ALU_MIN);
        } else {
            d.use_pair = true;
            d.reg_we   = true;
            d.mem_read = true;
            d.alu_op   = ALU_PASS_B;
            d.pair_id  = (inst.t[7] == T_NEG) ? 0 : ((inst.t[7] == T_ZERO) ? 1 : 2);
            d.inc_mode = inst.t[6];
            d.imm      = trits_to_int_N(&inst.t[13], 6);
        }
    }
    return d;
}
