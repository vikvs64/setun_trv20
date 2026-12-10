#ifndef TRV20_CPU_HPP
#define TRV20_CPU_HPP

#include "trv20_types.hpp"
#include "trv20_mcu.hpp"

struct CpuContext {
    word20_t regs[27];       // t0..t26 (t0 всегда '000...0')
    uint32_t call_stack[8];  // Аппаратный стек возвратов S_LINK (8 уровней)
    uint8_t  sp_link;
    uint32_t s_base;         // 32-битная база сегмента Сетуни (t4)
    // Зарезервированный порт-заглушка для опционального [9] FPU
    bool     fpu_req_valid;
    word20_t fpu_op_a;
    word20_t fpu_op_b;
};

void cpu_init(CpuContext &cpu, CpuDebugState &dbg);
bool cpu_step_once(
    CpuContext        &cpu,
    CpuDebugState     &dbg,
    mem_word32_t      *ram_bram,
    volatile uint32_t *perif_axi,
    volatile uint32_t *ddr_axi
);

#endif // TRV20_CPU_HPP
