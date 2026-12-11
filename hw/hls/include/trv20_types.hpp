#ifndef TRV20_TYPES_HPP
#define TRV20_TYPES_HPP

#include <ap_int.h>
#include <stdint.h>

typedef ap_uint<2>  trit_t;
typedef ap_uint<10> tryte_trits_t;
typedef ap_uint<18> slot9_t;
typedef ap_uint<40> word20_t;
typedef ap_uint<8>  tryte_byte_t;
typedef ap_uint<32> mem_word32_t;

const trit_t TRIT_NEG  = 0;
const trit_t TRIT_ZERO = 1;
const trit_t TRIT_POS  = 2;
const trit_t TRIT_ERR  = 3;

constexpr uint8_t TRYTE_BIAS = 121;
constexpr uint8_t TRYTE_ZERO = 0x79;
constexpr uint8_t TRYTE_MAX  = 242;

enum TryteTag : uint8_t {
    TAG_NONE = 0x00, TAG_NULL = 0xF3, TAG_POS_INF = 0xF4,
    TAG_NEG_INF = 0xF5, TAG_NAN = 0xF6, TAG_PTR = 0xF7,
    TAG_END_ARRAY = 0xF8, TAG_ERR = 0xFF
};

enum McuRegion : uint8_t {
    REGION_RAM = 0x00, REGION_PERIF = 0x01,
    REGION_DDR = 0x10, REGION_CDU = 0xF0
};

enum CduCmd : uint8_t {
    CDU_CMD_PING = 0x00, CDU_CMD_HALT = 0x01, CDU_CMD_STEP = 0x02,
    CDU_CMD_RUN = 0x03, CDU_CMD_RESET = 0x04, CDU_CMD_READ_REGS = 0x10,
    CDU_CMD_WRITE_REG = 0x11, CDU_CMD_READ_MEM = 0x20,
    CDU_CMD_WRITE_MEM = 0x21, CDU_CMD_SET_BP = 0x30
};

struct CpuDebugState {
    word20_t pc;
    uint8_t  slot;
    uint8_t  omega;
    bool     halted;
    bool     hit_bp;
    uint32_t cycles;
};

#endif
