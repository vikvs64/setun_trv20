from ..core.ternary import unpack_word_to_trits, trits_to_int
from ..core.isa import REV_SETUN_OPS, SETUN_NO_OPERAND, REV_TRV20_C_OPS, TRV20_C_IMM_OPS, TRV20_C_1OP_OPS, REG_ABI

def disasm_word(word: int) -> str:
    tr20 = unpack_word_to_trits(word)
    top = tr20[19]
    val18 = trits_to_int(tr20[:18])
    if top == 2:
        op = trits_to_int(tr20[16:19])
        rd = REG_ABI[trits_to_int(tr20[13:16]) + 13][0]
        rs1 = REG_ABI[trits_to_int(tr20[10:13]) + 13][0]
        imm10 = trits_to_int(tr20[0:10])
        return f"TRV20(op={op:+d}) {rd}, {rs1}, imm={imm10}  [val={val18}]"

    sep = " || " if tr20[9] == 2 else (" |? " if tr20[9] == 0 else " | ")
    slots = []
    for sl in (tr20[10:19], tr20[0:9]):
        if top == 1:
            mod = "+F" if sl[0] == 2 else ("-F" if sl[0] == 0 else "")
            op, addr = trits_to_int(sl[1:4]), trits_to_int(sl[4:9])
            mnem = REV_SETUN_OPS.get(op, f"OP({op})")
            if op == 13 and addr == 0 and not mod: slots.append("HALT")
            elif op in SETUN_NO_OPERAND: slots.append(mnem)
            else: slots.append(f"{mnem} {addr}" + (f", {mod}" if mod else ""))
        else:
            op = trits_to_int(sl[6:9])
            rd = REG_ABI[trits_to_int(sl[3:6]) + 13][0]
            a2 = trits_to_int(sl[0:3])
            mnem = REV_TRV20_C_OPS.get(op, f"C.OP({op})")
            if mnem == "C.NOP": slots.append("C.NOP")
            elif mnem in TRV20_C_1OP_OPS: slots.append(f"{mnem} {rd}")
            elif mnem in TRV20_C_IMM_OPS: slots.append(f"{mnem} {rd}, {a2}")
            else: slots.append(f"{mnem} {rd}, {REG_ABI[a2+13][0]}")
    return f"{slots[0]:<14}{sep}{slots[1]:<14}  [val={val18}]"
