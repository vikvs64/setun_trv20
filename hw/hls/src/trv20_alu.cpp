#include "trv20_alu.hpp"
#include "trv20_codec.hpp"
AluResult execute_alu(AluOp op, const tword_t &a, const tword_t &b, bool setun_mode) {
    #pragma HLS INLINE
    AluResult out;
    out.data.clear_zero();
    int width = setun_mode ? 18 : 20;
    int32_t va = trits_to_int_slice(a.bits, 0, width);
    int32_t vb = trits_to_int_slice(b.bits, 0, width);
    int32_t vr = 0;
    if (op == ALU_MIN || op == ALU_MAX) {
        for (int i = 0; i < 20; i++) {
            #pragma HLS UNROLL
            if (i < width) {
                trit_t ta = a.get(i);
                trit_t tb = b.get(i);
                out.data.set(i, (op == ALU_MIN) ? ((ta < tb) ? ta : tb) : ((ta > tb) ? ta : tb));
            }
        }
    } else {
        switch (op) {
            case ALU_ADD:    vr = va + vb; break;
            case ALU_SUB:    vr = va - vb; break;
            case ALU_INV:    vr = -va; break;
            case ALU_CMP3:   vr = (va > vb) ? 1 : ((va < vb) ? -1 : 0); break;
            case ALU_PASS_B: vr = vb; break;
            default:         vr = va; break;
        }
        out.data.bits = int_to_trits_slice(vr, width);
    }
    out.omega = T_ZERO;
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        trit_t tr = out.data.get(i);
        if (i < width && tr != T_ZERO) out.omega = tr;
    }
    return out;
}
