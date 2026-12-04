#include <iostream>
#include "trv20_types.hpp"
#include "trv20_codec.hpp"
void trv20_core_hls(pword_t *mem, int32_t boot_pc, uint32_t max_steps, pword_t *debug_s);
ap_uint<20> make_setun_slot(int addr_a, int op3, int mod_m) {
    ap_uint<20> slot = 0x55555;
    slot.range(19, 18) = T_ZERO;
    ap_uint<40> a_bits = int_to_trits_slice(addr_a, 5);
    ap_uint<40> o_bits = int_to_trits_slice(op3, 3);
    slot.range(17, 8) = a_bits.range(9, 0);
    slot.range(7, 2)  = o_bits.range(5, 0);
    slot.range(1, 0)  = (mod_m > 0) ? T_POS : ((mod_m < 0) ? T_NEG : T_ZERO);
    return slot;
}
int main() {
    static pword_t mem[65536];
    for (int i = 0; i < 65536; i++) mem[i] = 0x79797979;
    tword_t d1, d2;
    d1.clear_zero(); d2.clear_zero();
    d1.bits = int_to_trits_slice(15, 20);
    d2.bits = int_to_trits_slice(27, 20);
    mem[10] = pack_word(d1);
    mem[11] = pack_word(d2);
    tword_t inst0;
    inst0.clear_zero();
    inst0.bits.range(39, 20) = make_setun_slot(10, -13, 0);
    inst0.bits.range(19, 0)  = make_setun_slot(11, -4,  0);
    mem[0] = pack_word(inst0);
    tword_t inst1;
    inst1.clear_zero();
    inst1.bits.range(39, 20) = make_setun_slot(0, 13, 0);
    inst1.bits.range(19, 0)  = make_setun_slot(0, 0,  0);
    mem[1] = pack_word(inst1);
    pword_t debug_s_packed = 0;
    trv20_core_hls(mem, 0, 100, &debug_s_packed);
    tword_t res_s = unpack_word(debug_s_packed);
    int32_t final_val = trits_to_int_slice(res_s.bits, 0, 18);
    std::cout << "Упакованный регистр S (hex): 0x" << std::hex << debug_s_packed << std::dec << std::endl;
    std::cout << "Значение в сумматоре S: " << final_val << " (ожидалось 42)" << std::endl;
    return (final_val == 42) ? 0 : 1;
}
