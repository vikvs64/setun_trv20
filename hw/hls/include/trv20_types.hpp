#ifndef TRV20_TYPES_HPP
#define TRV20_TYPES_HPP
#include <ap_int.h>
#include <stdint.h>
typedef ap_uint<2> trit_t;
typedef uint32_t   pword_t;
// Смещённая кодировка: 00 = -1, 01 = 0, 10 = +1, 11 = ERR
enum TritVal { T_NEG = 0, T_ZERO = 1, T_POS = 2, T_ERR = 3 };
enum ByteTag { TAG_VALID = 0, TAG_NULL = 1, TAG_PINF = 2, TAG_NINF = 3, TAG_NAN = 4, TAG_PTR = 5, TAG_END = 6, TAG_ERR = 15 };
enum RegMap {
    REG_ZERO = 0,
    REG_S = 1, REG_R = 2, REG_F = 3, REG_SBASE = 4, REG_SLINK = 5,
    REG_RA = 6, REG_SP = 7, REG_GP = 8,
    REG_BM = 9, REG_IM = 10, REG_B0 = 11, REG_I0 = 12, REG_BP = 13, REG_IP = 14
};
enum AluOp { ALU_NOP, ALU_ADD, ALU_SUB, ALU_INV, ALU_MIN, ALU_MAX, ALU_XOR3, ALU_CMP3, ALU_PASS_B };
// 20 тритов упакованы в единый 40-битный вектор проводов (0 памяти RAM_1R1W)
struct tword_t {
    ap_uint<40> bits;
    ByteTag tag;
    inline trit_t get(int i) const {
        #pragma HLS INLINE
        return (trit_t)bits.range(i * 2 + 1, i * 2);
    }
    inline void set(int i, trit_t v) {
        #pragma HLS INLINE
        bits.range(i * 2 + 1, i * 2) = v;
    }
    inline void clear_zero() {
        #pragma HLS INLINE
        // 20 тритов по 01 (T_ZERO) = 0x5555555555ULL
        bits = 0x5555555555ULL;
        tag = TAG_VALID;
    }
};
struct DecodedInst {
    bool is_setun;
    bool is_halt;
    bool mem_read;
    bool mem_write;
    bool reg_we;
    bool branch_en;
    AluOp alu_op;
    uint8_t rs1;
    uint8_t rs2;
    uint8_t rd;
    int32_t imm;
    bool use_pair;
    uint8_t pair_id;
    trit_t inc_mode;
    trit_t setun_mod;
};
#endif
