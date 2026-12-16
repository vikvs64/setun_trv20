import re
from ..core.ternary import int_to_trits, pack_word_from_trits, parse_literal
from ..core.isa import TRV20_FULL_OPS, TRV20_C_1OP_OPS, TRV20_C_IMM_OPS
from ..asm.assembler import classify_inst, encode_trv20full, encode_trv20c9, encode_setun9, parse_reg

def _is_sym(tok: str) -> bool:
    try: int(tok, 0); return False
    except ValueError: return tok not in ("-", "0", "+", "+F", "-F")

def _pack9(mode: str, mnem: str, args: list[str]) -> int:
    if mode == "S":
        a0 = int(args[0], 0) if args else 0
        m0 = 1 if len(args) > 1 and args[1] in ("+", "+F") else (-1 if len(args) > 1 and args[1] in ("-", "-F") else 0)
        s0, s1, top = encode_setun9(mnem, a0, m0), encode_setun9("NOP", 0, 0), 1
    else:
        rd = parse_reg(args[0]) if args else 0
        a2 = 0 if mnem in TRV20_C_1OP_OPS else (int(args[1], 0) if mnem in TRV20_C_IMM_OPS else parse_reg(args[1]))
        s0, s1, top = encode_trv20c9(mnem, rd, a2), encode_trv20c9("C.NOP", 0, 0), 0
    return pack_word_from_trits(s1 + [1] + s0 + [top])

def assemble_object(lines: list[str], source_name: str = "<stdin>") -> dict:
    text_w, data_w, exports, relocs, items = [], [], {}, [], []
    sec = ".text"
    for raw in lines:
        cp = raw.split(";")[0].split("#")[0].strip()
        if not cp: continue
        if ":" in cp:
            lbl, cp = [x.strip() for x in cp.split(":", 1)]
            off = len(text_w) if sec == ".text" else len(data_w)
            exports[lbl if not lbl.startswith(".") else f"{source_name}:{lbl}"] = {"section": sec, "offset": off}
            if not cp: continue
        head = re.split(r"[\s,]+", cp)[0].upper()
        if head in (".TEXT", ".DATA"): sec = head.lower(); continue
        if head in (".GLOBL", ".GLOBAL", ".EXTERN", ".SECTION", ".BSS"): continue
        if head == ".WORD":
            for tok in re.split(r"[\s,]+", cp)[1:]:
                tgt = text_w if sec == ".text" else data_w
                items.append(("DATA", sec, len(tgt), tok)); tgt.append(0)
            continue
        mode, mnem, args = classify_inst(cp)
        if mode != "F": text_w.append(_pack9(mode, mnem, args)); continue
        items.append(("FULL", ".text", len(text_w), mnem, args)); text_w.append(0)

    local_map = {k.split(":", 1)[1]: v["offset"] for k, v in exports.items() if ":" in k}
    for kind, s, idx, a1, *rest in items:
        if kind == "DATA":
            tgt = text_w if s == ".text" else data_w
            if _is_sym(a1): relocs.append({"section": s, "offset": idx, "type": "WORD_ABS", "symbol": f"{source_name}:{a1}" if a1 in local_map else a1})
            else: tgt[idx] = parse_literal(a1)
        else:
            mnem, args = a1, rest[0]
            _, fmt, _ = TRV20_FULL_OPS[mnem]
            dummy = {}
            def reg_rel(tok, rtype):
                sym = f"{source_name}:{tok}" if tok in local_map else tok
                dummy[tok] = idx if "REL" in rtype or "BR3" in rtype else 0
                relocs.append({"section": s, "offset": idx, "type": rtype, "symbol": sym})
            if fmt == "J" and _is_sym(args[1]): reg_rel(args[1], "JAL_REL10")
            elif fmt == "I" and len(args) >= 3 and _is_sym(args[2]): reg_rel(args[2], "IMM10_ABS")
            elif fmt == "B" and _is_sym(args[2]): reg_rel(args[2], "BRANCH_REL7")
            elif fmt == "BR3":
                if _is_sym(args[1]): reg_rel(args[1], "BR3_NEGN5")
                if _is_sym(args[2]): reg_rel(args[2], "BR3_POSP5")
            text_w[idx] = pack_word_from_trits(encode_trv20full(mnem, args, dummy, idx))
    return {"format": "trv20-obj-v1", "source": source_name, "text": text_w, "data": data_w, "exports": exports, "relocs": relocs}
