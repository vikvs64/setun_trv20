#include "trv20_types.hpp"
#include "trv20_codec.hpp"
#include "trv20_decoder.hpp"
#include "trv20_agu.hpp"
#include "trv20_alu.hpp"
void trv20_core_hls(volatile pword_t *mem, int32_t boot_pc, uint32_t max_steps, pword_t *debug_s) {
    #pragma HLS INTERFACE m_axi port=mem offset=slave bundle=gmem depth=65536
    #pragma HLS INTERFACE s_axilite port=boot_pc
    #pragma HLS INTERFACE s_axilite port=max_steps
    #pragma HLS INTERFACE s_axilite port=debug_s
    #pragma HLS INTERFACE s_axilite port=return
    pword_t regs[27];
    #pragma HLS ARRAY_PARTITION variable=regs complete
    for (int i = 0; i < 27; i++) {
        #pragma HLS UNROLL
        regs[i] = 0x79797979;
    }
    int32_t pc = boot_pc;
    ap_uint<1> slot_sel = 0;
    trit_t omega = T_ZERO;
    uint32_t steps = 0;
    MAIN_LOOP: while (true) {
        #pragma HLS PIPELINE II=2
        if (max_steps != 0 && steps >= max_steps) break;
        steps++;
        regs[REG_ZERO] = 0x79797979;
        // 1. Выборка и распаковка инструкции
        tword_t inst = unpack_word(mem[pc]);
        // 2. Декодирование
        DecodedInst d = decode_instruction(inst, slot_sel, omega);
        if (d.is_halt) break;
        // 3. Чтение операндов и адресных пар из регистрового файла
        tword_t op_a = unpack_word(regs[d.rs1]);
        tword_t op_b = unpack_word(regs[d.rs2]);
        uint8_t b_idx = d.is_setun ? REG_SBASE : (d.pair_id == 0 ? REG_BM : (d.pair_id == 1 ? REG_B0 : REG_BP));
        uint8_t i_idx = d.is_setun ? REG_F : (b_idx + 1);
        AguResult agu = compute_address(d, unpack_word(regs[b_idx]), unpack_word(regs[i_idx]));
        // 4. Работа с памятью (Load / Store)
        if (d.mem_read) op_b = unpack_word(mem[agu.eff_addr]);
        if (d.mem_write) mem[agu.eff_addr] = pack_word(op_b);
        // 5. Выполнение в АЛУ и запись результатов
        AluResult alu = execute_alu(d.alu_op, op_a, op_b, d.is_setun);
        if (d.reg_we && d.rd != REG_ZERO) {
            regs[d.rd] = pack_word(alu.data);
            omega = alu.omega;
        }
        if (agu.update_index) regs[agu.index_reg_addr] = pack_word(agu.new_index_val);
        // 6. Обновление PC и слота
        if (d.branch_en) { pc = agu.eff_addr; slot_sel = 0; }
        else if (d.is_setun && slot_sel == 0) { slot_sel = 1; }
        else { slot_sel = 0; pc++; }
    }
    *debug_s = regs[REG_S];
}

