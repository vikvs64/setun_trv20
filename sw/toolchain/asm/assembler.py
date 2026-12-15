import re
from ..core.ternary import int_to_trits, pack_word_from_trits, parse_literal
from ..core.isa import SETUN_OPS, TRV20_C_OPS, TRV20_C_IMM_OPS, TRV20_C_1OP_OPS, TRV20_FULL_OPS, parse_reg

def encode_setun9(op_name: str, addr_val: int = 0, mod_val: int = 0) -> list[int]:
    mod_trit = 2 if mod_val > 0 else (0 if mod_val < 0 else 1)
    return [mod_trit] + int_to_trits(SETUN_OPS[op_name], 3) + int_to_trits(addr_val, 5)

def encode_trv20c9(op_name: str, rd: int = 0, arg2: int = 0) -> list[int]:
    return int_to_trits(arg2, 3) + int_to_trits(rd - 13, 3) + int_to_trits(TRV20_C_OPS[op_name], 3)

def encode_trv20full(op_name: str, ops: list[str], labels: dict, cur_pc: int) -> list[int]:
    op_code, fmt, funct = TRV20_FULL_OPS[op_name]
    op_t = int_to_trits(op_code, 3)
    if fmt == "SYS":
        return [1] * 16 + op_t + [2]
    if fmt == "R":
        rd, rs1, rs2 = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
        tail = [1]*4 + int_to_trits(funct, 3) + int_to_trits(rs2 - 13, 3)
        return tail + int_to_trits(rs1 - 13, 3) + int_to_trits(rd - 13, 3) + op_t + [2]
    if fmt == "U":
        rd = parse_reg(ops[0])
        imm = (labels[ops[1]] - cur_pc) >> 10 if (op_name == "AUIPC" and ops[1] in labels) else int(ops[1], 0)
        return int_to_trits(imm, 10) + [1]*3 + int_to_trits(rd - 13, 3) + op_t + [2]
    if fmt == "J":
        rd = parse_reg(ops[0])
        off = (labels[ops[1]] - cur_pc) if ops[1] in labels else int(ops[1], 0)
        return int_to_trits(off, 10) + [1]*3 + int_to_trits(rd - 13, 3) + op_t + [2]
    if fmt == "I":
        rd = parse_reg(ops[0])
        if len(ops) == 2 and "(" in ops[1]:
            imm_s, rs_s = ops[1].rstrip(")").split("(")
            rs1 = parse_reg(rs_s)
            imm = int(imm_s, 0) if imm_s else 0
        else:
            rs1 = parse_reg(ops[1])
            imm = labels[ops[2]] if ops[2] in labels else int(ops[2], 0)
        return int_to_trits(imm, 10) + int_to_trits(rs1 - 13, 3) + int_to_trits(rd - 13, 3) + op_t + [2]
    if fmt == "B":
        rs1, rs2 = parse_reg(ops[0]), parse_reg(ops[1])
        off = (labels[ops[2]] - cur_pc) if ops[2] in labels else int(ops[2], 0)
        tail = int_to_trits(funct, 3) + int_to_trits(off, 7)
        return tail + int_to_trits(rs1 - 13, 3) + int_to_trits(rs2 - 13, 3) + op_t + [2]
    if fmt == "BR3":
        rs1 = parse_reg(ops[0])
        off_n = (labels[ops[1]] - cur_pc) if ops[1] in labels else int(ops[1], 0)
        off_p = (labels[ops[2]] - cur_pc) if ops[2] in labels else int(ops[2], 0)
        return int_to_trits(off_p, 5) + int_to_trits(off_n, 5) + int_to_trits(rs1 - 13, 3) + [1]*3 + op_t + [2]
    if fmt == "2D":
        rd = parse_reg(ops[0])
        p_val = {"-": -1, "0": 0, "+": 1}[ops[1].strip()]
        off = int(ops[2], 0) if len(ops) > 2 else 1
        return int_to_trits(off, 7) + int_to_trits(p_val, 3) + [1]*3 + int_to_trits(rd - 13, 3) + op_t + [2]
    raise ValueError(f"Неподдерживаемый формат {fmt}")

def classify_inst(text: str):
    parts = [p for p in re.split(r"[\s,]+", text.strip()) if p]
    mnem = parts[0].upper()
    if mnem in TRV20_FULL_OPS and (mnem not in SETUN_OPS or len(parts) >= 4):
        return "F", mnem, parts[1:]
    if mnem in SETUN_OPS: return "S", mnem, parts[1:]
    if mnem in TRV20_C_OPS: return "C", mnem, parts[1:]
    raise ValueError(f"Неизвестная инструкция: {mnem}")

def assemble(lines: list[str]):
    labels, mem = {}, {}
    pc, slot, cur_mode, cur_cline = 0, 0, None, None
    parsed_items, line_records = [], []

    def flush_slot():
        nonlocal pc, slot, cur_mode
        if slot == 1:
            nop_m = cur_mode or "S"
            nop_name = "NOP" if nop_m == "S" else "C.NOP"
            line_records.append([-1, f"    {nop_name:<22}; (auto-pad)", pc, 1, "INST", None, cur_cline])
            parsed_items.append(("SLOT1", pc, nop_m, nop_name, [], 1, None))
            pc += 1; slot, cur_mode = 0, None

    for l_idx, raw_line in enumerate(lines):
        raw_clean = raw_line.rstrip("\r\n")
        if "@cline:" in raw_clean:
            try: cur_cline = int(raw_clean.split("@cline:")[1].strip())
            except ValueError: pass
        code_part = raw_clean.split(";")[0].split("#")[0].strip()
        if not code_part:
            line_records.append([l_idx, raw_clean, None, None, "EMPTY", None, cur_cline]); continue
        if ":" in code_part:
            lbl, rest = code_part.split(":", 1)
            flush_slot(); labels[lbl.strip()] = pc; code_part = rest.strip()
            if not code_part:
                line_records.append([l_idx, raw_clean, pc, None, "LABEL", None, cur_cline]); continue

        head = re.split(r"[\s,]+", code_part)[0].upper()
        if head in (".TEXT", ".DATA", ".BSS", ".SECTION", ".GLOBL", ".GLOBAL", ".EXTERN"):
            flush_slot(); line_records.append([l_idx, raw_clean, pc, None, "DIR", None, cur_cline]); continue
        if head in (".ORG", ".ALIGN"):
            flush_slot(); val = int(re.split(r"[\s,]+", code_part)[1], 0)
            pc = val if head == ".ORG" else ((pc + val - 1) // val) * val
            line_records.append([l_idx, raw_clean, pc, None, "ORG", None, cur_cline]); continue
        if head == ".WORD":
            flush_slot(); start_pc = pc
            for tok in re.split(r"[\s,]+", code_part)[1:]:
                parsed_items.append(("DATA", pc, tok, l_idx)); pc += 1
            line_records.append([l_idx, raw_clean, start_pc, None, "DATA", None, cur_cline]); continue

        try:
            if "||" in code_part:
                flush_slot()
                left_s, right_s = [x.strip() for x in code_part.split("||", 1)]
                m0, op0, a0 = classify_inst(left_s)
                m1, op1, a1 = classify_inst(right_s)
                if m0 != m1 or m0 == "F":
                    raise ValueError("VLIW '||' требует две однородные 9-тритные команды (Setun или TRV20-C)")
                line_records.append([l_idx, raw_clean, pc, 0, "INST", None, cur_cline])
                parsed_items.append(("SLOT0", pc, m0, op0, a0, l_idx))
                parsed_items.append(("SLOT1", pc, m1, op1, a1, 2, l_idx))
                pc += 1
            else:
                mode, mnem, args = classify_inst(code_part)
                if mode == "F":
                    flush_slot(); line_records.append([l_idx, raw_clean, pc, 0, "INST", None, cur_cline])
                    parsed_items.append(("FULL", pc, mnem, args, l_idx)); pc += 1
                else:
                    if slot == 1 and cur_mode != mode: flush_slot()
                    line_records.append([l_idx, raw_clean, pc, slot, "INST", None, cur_cline])
                    if slot == 0:
                        parsed_items.append(("SLOT0", pc, mode, mnem, args, l_idx)); slot, cur_mode = 1, mode
                    else:
                        parsed_items.append(("SLOT1", pc, mode, mnem, args, 1, l_idx)); pc += 1; slot, cur_mode = 0, None
        except ValueError as e:
            line_records.append([l_idx, raw_clean, pc, None, "ERR", str(e), cur_cline]); break

    if slot == 1 and not any(r[5] for r in line_records):
        flush_slot()

    def build_slot9(mode, mnem, args):
        if mode == "S":
            addr_tok = args[0] if len(args) > 0 else "0"
            mod_tok = args[1] if len(args) > 1 else "0"
            mod_val = 1 if mod_tok in ("+", "+F") else (-1 if mod_tok in ("-", "-F") else 0)
            addr_val = 0 if mnem == "HALT" else (labels[addr_tok] if addr_tok in labels else int(addr_tok, 0))
            return encode_setun9(mnem, addr_val, mod_val)
        if mnem == "C.NOP": return encode_trv20c9("C.NOP", 0, 0)
        rd = parse_reg(args[0])
        if mnem in TRV20_C_1OP_OPS: return encode_trv20c9(mnem, rd, 0)
        arg2 = int(args[1], 0) if mnem in TRV20_C_IMM_OPS else parse_reg(args[1])
        return encode_trv20c9(mnem, rd, arg2)

    slot0_buf, error_msg = None, None
    for item in parsed_items:
        kind, l_idx = item[0], item[-1]
        try:
            if kind == "DATA":
                _, cur_pc, tok, _ = item
                w = pack_word_from_trits(int_to_trits(labels[tok], 20)) if tok in labels else parse_literal(tok)
                if cur_pc in mem: raise ValueError(f"Коллизия адресов [{cur_pc:04d}]")
                mem[cur_pc] = w
            elif kind == "FULL":
                _, cur_pc, mnem, args, _ = item
                if cur_pc in mem: raise ValueError(f"Коллизия адресов [{cur_pc:04d}]")
                mem[cur_pc] = pack_word_from_trits(encode_trv20full(mnem, args, labels, cur_pc))
            elif kind == "SLOT0":
                _, cur_pc, mode, mnem, args, _ = item
                slot0_buf = (mode, build_slot9(mode, mnem, args))
            elif kind == "SLOT1":
                _, cur_pc, mode, mnem, args, t9_flag, _ = item
                s1 = build_slot9(mode, mnem, args)
                top_t = 1 if mode == "S" else 0
                if cur_pc in mem: raise ValueError(f"Коллизия адресов [{cur_pc:04d}]")
                mem[cur_pc] = pack_word_from_trits(s1 + [t9_flag] + slot0_buf[1] + [top_t])
                slot0_buf = None
        except ValueError as e:
            error_msg = f"Ошибка в строке {l_idx+1 if l_idx is not None else '?'}: {e}"
            for r in line_records:
                if r[0] == l_idx: r[5] = str(e)
            break

    src_listing = []
    for l_idx, raw_clean, addr, sl, kind, l_err, cl in line_records:
        if l_err: prefix, text = "[ERR!] ----------", f"{raw_clean}   ; <-- ERROR: {l_err}"
        elif kind == "INST" and addr in mem: prefix, text = f"[{addr:04d}.{sl}] 0x{mem[addr]:08X}", raw_clean
        elif kind == "DATA" and addr in mem: prefix, text = f"[{addr:04d}]   0x{mem[addr]:08X}", raw_clean
        else: prefix, text = " " * 19, raw_clean
        src_listing.append({"line": l_idx + 1, "addr": addr, "slot": sl, "prefix": prefix, "text": text, "error": bool(l_err), "c_line": cl})
    return mem, src_listing, error_msg
