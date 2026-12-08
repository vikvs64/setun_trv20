#!/usr/bin/env python3
import re, sys, argparse

BIAS5 = 121
BIAS20 = 1743392200

def int_to_trits(val, n):
    bias = (3**n - 1) // 2
    u = val + bias
    if u < 0 or u >= 3**n:
        raise ValueError(f"Значение {val} вне диапазона {n} тритов")
    res = []
    for _ in range(n):
        res.append(u % 3) # 0='-', 1='0', 2='+'
        u //= 3
    return res

def pack_word_from_trits(trits20):
    assert len(trits20) == 20
    weights = [1, 3, 9, 27, 81]
    word = 0
    for b in range(4):
        acc = sum(trits20[b*5 + i] * weights[i] for i in range(5))
        word |= (acc & 0xFF) << (b * 8)
    return word

def parse_literal(tok):
    tok = tok.strip()
    if tok.startswith("0x") or tok.startswith("-0x"):
        return int(tok, 16) & 0xFFFFFFFF
    if not tok.startswith("0t"):
        val = int(tok, 0)
        return pack_word_from_trits(int_to_trits(val, 20))

    m = re.match(r"^0t([txdo])(u)?(.+)$", tok)
    if not m:
        raise ValueError(f"Неверный формат литерала: {tok}")
    fmt, unsig, body = m.groups()
    is_unsigned = (unsig == "u")

    if fmt == "t":
        clean = body.replace("_", "")
        if len(clean) > 20:
            raise ValueError(f"Слишком много тритов в {tok}")
        clean = clean.rjust(20, "1" if is_unsigned else "0")
        trits = []
        for ch in reversed(clean): # младший трит справа
            if not is_unsigned:
                if ch == "-": trits.append(0)
                elif ch == "0": trits.append(1)
                elif ch == "+": trits.append(2)
                else: raise ValueError(f"Недопустимый трит '{ch}' в {tok}")
            else:
                if ch in "012": trits.append(int(ch))
                else: raise ValueError(f"Недопустимый беззнаковый трит '{ch}' в {tok}")
        return pack_word_from_trits(trits)

    # Форматы x, d, o: 4 трайта через '_' (от старшего к младшему)
    parts = body.split("_")
    if len(parts) > 4:
        raise ValueError(f"Ожидается не более 4 трайтов в {tok}")
    parts = ["0"] * (4 - len(parts)) + parts
    base = {"x": 16, "d": 10, "o": 8}[fmt]
    word = 0
    for idx, p in enumerate(reversed(parts)): # младший байт первый
        v = int(p, base)
        raw_b = v if is_unsigned else (v + BIAS5)
        if not (0 <= raw_b <= 242):
            raise ValueError(f"Трайт '{p}' вне диапазона в {tok}")
        word |= (raw_b & 0xFF) << (idx * 8)
    return word
    
SETUN_OPS = {
    "LD": -13, "LDF": -12, "LDR": -11, "STF": -10, "ST": -9, "STR": -8,
    "MIN": -7, "MAX": -6, "MUL3": -5, "ADD": -4, "SUB": -3, "MUL": -2,
    "ADDF": -1, "NOP": 0, "SHL": 1, "SHR": 2, "NORM": 3, "IN": 4,
    "OUT": 5, "CALL": 6, "RET": 7, "SBASE": 8, "INV": 9,
    "JMP": 10, "JLT": 11, "JEQ": 12, "JGT": 13, "HALT": 13
}

def encode_setun_slot(op_name, addr_val=0, mod_val=0):
    op_code = SETUN_OPS[op_name]
    mod_trit = 2 if mod_val > 0 else (0 if mod_val < 0 else 1)
    op_trits = int_to_trits(op_code, 3)
    addr_trits = int_to_trits(addr_val, 5)
    # Порядок от младшего трита [0] к старшему [9]
    return [mod_trit] + op_trits + addr_trits + [1]

def assemble(lines):
    labels = {}
    mem = {}
    pc = 0
    slot = 0
    parsed_items = []
    line_records = []  # (line_idx, raw_line, addr, slot_or_none, kind, error_str)

    def flush_slot():
        nonlocal pc, slot
        if slot == 1:
            parsed_items.append(("INST", pc, 1, "NOP", "0", 0, None))
            pc += 1
            slot = 0

    # Проход 1: сбор меток и разбор исходных строк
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

        if mnem == ".ORG":
            flush_slot()
            pc = int(parts[1], 0)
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
            err = f"Неизвестная инструкция: {mnem}"
            line_records.append([l_idx, raw_clean, pc, None, "ERR", err])
            break

    if slot == 1 and not any(r[5] for r in line_records):
        parsed_items.append(("INST", pc, 1, "NOP", "0", 0, None))

    def write_mem(addr, word):
        if addr in mem:
            raise ValueError(f"Коллизия адресов: ячейка [{addr:04d}] перезаписывается!")
        mem[addr] = word

    # Проход 2: разрешение меток и генерация машинных слов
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
            cur_pc = item[1]
            error_msg = f"Ошибка в строке {l_idx+1 if l_idx is not None else '?'}: {e}"
            if l_idx is not None:
                for r in line_records:
                    if r[0] == l_idx:
                        r[5] = str(e)
            break

    # Формируем построчный листинг в точном виде исходного файла
    src_listing = []
    for l_idx, raw_clean, addr, sl, kind, l_err in line_records:
        if l_err:
            prefix = f"[ERR!] ----------"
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
            "line": l_idx + 1,
            "addr": addr,
            "slot": sl,
            "prefix": prefix,
            "text": text,
            "error": bool(l_err)
        })

    return mem, src_listing, error_msg

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="TRV20 / Setun Macro Assembler")
    ap.add_argument("src", help="Входной .asm файл")
    ap.add_argument("--lst", help="Выходной файл ассемблерного листинга")
    ap.add_argument("--tcl", help="Выходной .tcl для JTAG-AXI")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as f:
        mem, src_listing, error_msg = assemble(f.readlines())

    out_lines = [f"{r['prefix']} | {r['text']}" for r in src_listing]
    for line in out_lines:
        print(line)

    if args.lst:
        with open(args.lst, "w", encoding="utf-8") as f:
            f.write("\n".join(out_lines) + "\n")

    if error_msg:
        print(f"\n{error_msg}", file=sys.stderr)
        sys.exit(1)

    if args.tcl:
        with open(args.tcl, "w", encoding="utf-8") as f:
            f.write("set axi [get_hw_axis hw_axi_1]\n")
            for idx, (addr, val) in enumerate(sorted(mem.items())):
                f.write(f"create_hw_axi_txn w_{idx} $axi -address {addr*4:08X} -data {val:08X} -type write -force\n")
            txns = " ".join(f"w_{i}" for i in range(len(mem)))
            f.write(f"run_hw_axi {txns}\n")
