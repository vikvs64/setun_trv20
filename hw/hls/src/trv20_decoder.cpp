#include "trv20_decoder.hpp"
#include "trv20_codec.hpp"
DecodedInst decode_instruction(const tword_t &inst, ap_uint<1> slot_sel, trit_t omega) {
    #pragma HLS INLINE
    DecodedInst d = {};
    d.inc_mode  = T_ZERO;
    d.setun_mod = T_ZERO;
    ap_uint<20> slot = (slot_sel == 0) ? inst.bits.range(39, 20) : inst.bits.range(19, 0);
    trit_t top_trit = (trit_t)slot.range(19, 18);
    if (top_trit == T_ZERO) {
        d.is_setun = true;
        ap_uint<40> slot_ext = (ap_uint<40>)slot;
        d.imm = trits_to_int_slice(slot_ext, 4, 5);
        int32_t op3 = trits_to_int_slice(slot_ext, 1, 3);
        d.setun_mod = (trit_t)slot.range(1, 0);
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
        d.rd  = trits_to_int_slice(inst.bits, 8, 3) + 13;
        d.rs1 = trits_to_int_slice(inst.bits, 11, 3) + 13;
        d.rs2 = trits_to_int_slice(inst.bits, 14, 3) + 13;
        if (inst.get(19) == T_POS) {
            d.reg_we = true;
            int32_t f3 = trits_to_int_slice(inst.bits, 16, 3);
            d.alu_op = (f3 == 0) ? ALU_ADD : ((f3 == 1) ? ALU_SUB : ALU_MIN);
        } else {
            d.use_pair = true;
            d.reg_we   = true;
            d.mem_read = true;
            d.alu_op   = ALU_PASS_B;
            trit_t ps  = inst.get(7);
            d.pair_id  = (ps == T_NEG) ? 0 : ((ps == T_ZERO) ? 1 : 2);
            d.inc_mode = inst.get(6);
            d.imm      = trits_to_int_slice(inst.bits, 13, 6);
        }
    }
    return d;
}
