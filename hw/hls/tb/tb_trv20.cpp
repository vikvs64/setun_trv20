#include <iostream>
#include "trv20_types.hpp"
#include "trv20_codec.hpp"
void trv20_core_hls(volatile pword_t *mem, int32_t boot_pc, uint32_t max_steps, pword_t *debug_s);
void make_setun_slot(trit_t *slot, int addr_a, int op3, int mod_m) {
    slot[9] = T_ZERO;
    int_to_trits_N(addr_a, &slot[4], 5);
    int_to_trits_N(op3,    &slot[1], 3);
    slot[0] = (mod_m > 0) ? T_POS : ((mod_m < 0) ? T_NEG : T_ZERO);
}
int main() {
    pword_t mem[1024] = {0};
    for (int i = 0; i < 1024; i++) mem[i] = 0x79797979;
    tword_t d1, d2;
    int_to_trits_N(15, d1.t, 20);
    int_to_trits_N(27, d2.t, 20);
    mem[10] = pack_word(d1);
    mem[11] = pack_word(d2);
    tword_t inst0;
    make_setun_slot(&inst0.t[10], 10, -13, 0);
    make_setun_slot(&inst0.t[0],  11, -4,  0);
    mem[0] = pack_word(inst0);
    tword_t inst1;
    make_setun_slot(&inst1.t[10], 0, 13, 0);
    make_setun_slot(&inst1.t[0],  0, 0,  0);
    mem[1] = pack_word(inst1);
    pword_t debug_s_packed = 0;
    trv20_core_hls(mem, 0, 100, &debug_s_packed);
    tword_t res_s = unpack_word(debug_s_packed);
    int32_t final_val = trits_to_int_N(res_s.t, 18);
    std::cout << "Упакованный регистр S (hex): 0x" << std::hex << debug_s_packed << std::dec << std::endl;
    std::cout << "Значение в сумматоре S: " << final_val << " (ожидалось 42)" << std::endl;
    return (final_val == 42) ? 0 : 1;
}
