import re
from ..core.ternary import int_to_trits, pack_word_from_trits, parse_literal
from ..core.isa import SETUN_OPS

def encode_setun_slot(op_name: str, addr_val: int = 0, mod_val: int = 0) -> list[int]:
    op_code = SETUN_OPS[op_name]
    mod_trit = 2 if mod_val > 0 else (0 if mod_val < 0 else 1)
    op_trits = int_to_trits(op_code, 3)
    addr_trits = int_to_trits(addr_val, 5)
    return [mod_trit] + op_trits + addr_trits + [1]

def assemble(lines: list[str]):
    labels = {}
    globals_sym = set()
    externs_sym = set()
    mem = {}
    pc = 0
    slot = 0
    cur_section = ".text"
    parsed_items = []
    line_records = []

    def flush_slot():
        nonlocal pc, slot
        if slot == 1:
            parsed_items.append(("INST", pc, 1, "NOP", "0", 0, None))
            pc += 1
            slot = 0

    for l_idx, raw_line in enumerate(lines):
        raw_clean = raw_line.rstrip("\r\n")
        code_part = raw_clean.split(";")[0].split("#")[0].strip()
        if not code_part:
            line_records.append([l_idx, raw_clean, None, None, "EMPTY", None])
            continue

        if ":" in code_part:
            lbl, rest = code_part.split(":", 1)
            flush_slot()
            labels[lbl.strip()] = pc
            code_part = rest.strip()
            if not code_part:
                line_records.append([l_idx, raw_clean, pc, None, "LABEL", None])
                continue

        parts = re.split(r"[\s,]+", code_part)
        mnem = parts[0].upper()

        if mnem in (".TEXT", ".DATA", ".BSS"):
            flush_slot()
            cur_section = mnem.lower()
            line_records.append([l_idx, raw_clean, pc, None, "DIR", None])
        elif mnem == ".SECTION":
            flush_slot()
            cur_section = parts[1] if len(parts) > 1 else ".text"
            line_records.append([l_idx, raw_clean, pc, None, "DIR", None])
        elif mnem in (".GLOBL", ".GLOBAL"):
            for sym in parts[1:]:
                globals_sym.add(sym)
            line_records.append([l_idx, raw_clean, None, None, "DIR", None])
        elif mnem == ".EXTERN":
            for sym in parts[1:]:
                externs_sym.add(sym)
            line_records.append([l_idx, raw_clean, None, None, "DIR", None])
        elif mnem in (".ORG", ".ALIGN"):
            flush_slot()
            val = int(parts[1], 0)
            pc = val if mnem == ".ORG" else ((pc + val - 1) // val) * val
            line_records.append([l_idx, raw_clean, pc, None, "ORG", None])
        elif mnem == ".WORD":
            flush_slot()
            start_pc = pc
            for tok in parts[1:]:
                parsed_items.append(("DATA", pc, tok, l_idx))
                pc += 1
            line_records.append([l_idx, raw_clean, start_pc, None, "DATA", None])
        elif mnem in SETUN_OPS:
            addr_tok = parts[1] if len(parts) > 1 else "0"
            mod_tok  = parts[2] if len(parts) > 2 else "0"
            mod_val  = 1 if mod_tok in ("+", "+F") else (-1 if mod_tok in ("-", "-F") else 0)
            line_records.append([l_idx, raw_clean, pc, slot, "INST", None])
            parsed_items.append(("INST", pc, slot, mnem, addr_tok, mod_val, l_idx))
            if slot == 0:
                slot = 1
            else:
                slot = 0
                pc += 1
        else:
            err = f"Неизвестная инструкция или директива: {mnem}"
            line_records.append([l_idx, raw_clean, pc, None, "ERR", err])
            break

    if slot == 1 and not any(r[5] for r in line_records):
        parsed_items.append(("INST", pc, 1, "NOP", "0", 0, None))

    def write_mem(addr: int, word: int):
        if addr in mem:
            raise ValueError(f"Коллизия адресов: ячейка [{addr:04d}] перезаписывается!")
        mem[addr] = word

    slot0_buf = None
    error_msg = None
    for item in parsed_items:
        kind = item[0]
        l_idx = item[-1]
        try:
            if kind == "DATA":
                _, cur_pc, tok, _ = item
                w = pack_word_from_trits(int_to_trits(labels[tok], 20)) if tok in labels else parse_literal(tok)
                write_mem(cur_pc, w)
            elif kind == "INST":
                _, cur_pc, cur_slot, mnem, addr_tok, mod_val, _ = item
                addr_val = 0 if mnem == "HALT" else (labels[addr_tok] if addr_tok in labels else int(addr_tok, 0))
                tr10 = encode_setun_slot(mnem, addr_val, mod_val)
                if cur_slot == 0:
                    slot0_buf = tr10
                else:
                    write_mem(cur_pc, pack_word_from_trits(tr10 + slot0_buf))
                    slot0_buf = None
        except ValueError as e:
            error_msg = f"Ошибка в строке {l_idx+1 if l_idx is not None else '?'}: {e}"
            if l_idx is not None:
                for r in line_records:
                    if r[0] == l_idx:
                        r[5] = str(e)
            break

    src_listing = []
    for l_idx, raw_clean, addr, sl, kind, l_err in line_records:
        if l_err:
            prefix = "[ERR!] ----------"
            text = f"{raw_clean}   ; <-- ERROR: {l_err}"
        elif kind == "INST" and addr in mem:
            prefix = f"[{addr:04d}.{sl}] 0x{mem[addr]:08X}"
            text = raw_clean
        elif kind == "DATA" and addr in mem:
            prefix = f"[{addr:04d}]   0x{mem[addr]:08X}"
            text = raw_clean
        else:
            prefix = " " * 19
            text = raw_clean
        src_listing.append({
            "line": l_idx + 1, "addr": addr, "slot": sl,
            "prefix": prefix, "text": text, "error": bool(l_err)
        })

    return mem, src_listing, error_msg

def build_object_unit(lines: list[str], unit_name: str = "main") -> dict:
    """Формирует объектный модуль (заготовка для линковщика и компилятора C)."""
    mem, src_listing, err = assemble(lines)
    return {"unit": unit_name, "mem": mem, "listing": src_listing, "error": err}
