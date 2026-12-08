from ..core.ternary import unpack_word_to_trits, trits_to_int
from ..core.isa import REV_SETUN_OPS, SETUN_NO_OPERAND

def disasm_word(word: int) -> str:
    tr20 = unpack_word_to_trits(word)
    slots = []
    for sl in (tr20[10:20], tr20[0:10]):
        if sl[9] != 1:
            slots.append("TRV20_OP")
            continue
        mod = "+F" if sl[0] == 2 else ("-F" if sl[0] == 0 else "")
        op = trits_to_int(sl[1:4])
        addr = trits_to_int(sl[4:9])
        mnem = REV_SETUN_OPS.get(op, f"OP({op})")
        if op == 13 and addr == 0 and mod == "":
            slots.append("HALT")
        elif op in SETUN_NO_OPERAND:
            slots.append(mnem)
        else:
            slots.append(f"{mnem} {addr}" + (f", {mod}" if mod else ""))
    val18 = trits_to_int(tr20[:18])
    return f"{slots[0]:<14} | {slots[1]:<14}  [val={val18}]"
