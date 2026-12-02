#include "trv20_alu.hpp"
#include "trv20_codec.hpp"
AluResult execute_alu(AluOp op, const tword_t &a, const tword_t &b, bool setun_mode) {
    #pragma HLS INLINE off
    AluResult out = {};
    int width = setun_mode ? 18 : 20;
    int32_t va = trits_to_int_N(a.t, width);
    int32_t vb = trits_to_int_N(b.t, width);
    int32_t vr = 0;
    if (op == ALU_MIN || op == ALU_MAX) {
        for (int i = 0; i < 20; i++) {
            #pragma HLS UNROLL
            if (i < width) {
                if (op == ALU_MIN) out.data.t[i] = (a.t[i] < b.t[i]) ? a.t[i] : b.t[i];
                else               out.data.t[i] = (a.t[i] > b.t[i]) ? a.t[i] : b.t[i];
            } else {
                out.data.t[i] = T_ZERO;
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
        int_to_trits_N(vr, out.data.t, width);
        if (setun_mode) { out.data.t[18] = T_ZERO; out.data.t[19] = T_ZERO; }
    }
    out.omega = T_ZERO;
    for (int i = 0; i < 20; i++) {
        #pragma HLS UNROLL
        if (i < width && out.data.t[i] != T_ZERO) out.omega = out.data.t[i];
    }
    return out;
}

