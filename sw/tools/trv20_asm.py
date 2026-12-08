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
    listing = {}
    pc = 0
    slot = 0
    pending_slot0 = None
    parsed_items = []

    def write_mem(addr, word, desc):
        if addr in mem:
            raise ValueError(f"Коллизия адресов: ячейка [{addr:04d}] перезаписывается! ({desc})")
        mem[addr] = word
        listing[addr] = desc


    def flush_slot():
        nonlocal pc, slot, pending_slot0
        if slot == 1 and pending_slot0 is not None:
            nop = encode_setun_slot("NOP", 0, 0)
            w = pack_word_from_trits(nop + pending_slot0[0])
            parsed_items.append(("WORD", pc, w, f"{pending_slot0[1]}  |  NOP (auto-pad)"))
            pc += 1
            slot = 0
            pending_slot0 = None

    # Проход 1: сбор меток и разбор инструкций
    for raw_line in lines:
        line = raw_line.split(";")[0].split("#")[0].strip()
        if not line: continue
        if ":" in line:
            lbl, rest = line.split(":", 1)
            flush_slot()
            labels[lbl.strip()] = pc
            line = rest.strip()
            if not line: continue

        parts = re.split(r"[\s,]+", line)
        mnem = parts[0].upper()

        if mnem == ".ORG":
            flush_slot()
            pc = int(parts[1], 0)
        elif mnem == ".WORD":
            flush_slot()
            for tok in parts[1:]:
                parsed_items.append(("DATA", pc, tok, f".word {tok}"))
                pc += 1
        elif mnem in SETUN_OPS:
            addr_tok = parts[1] if len(parts) > 1 else "0"
            mod_tok  = parts[2] if len(parts) > 2 else "0"
            mod_val  = 1 if mod_tok in ("+", "+F") else (-1 if mod_tok in ("-", "-F") else 0)
            parsed_items.append(("INST", pc, slot, mnem, addr_tok, mod_val, line))
            if slot == 0:
                slot = 1
            else:
                slot = 0
                pc += 1
        else:
            raise ValueError(f"Неизвестная инструкция: {mnem}")

    if slot == 1:
        parsed_items.append(("INST", pc, 1, "NOP", "0", 0, "NOP (auto-pad)"))

    # Проход 2: разрешение меток и генерация слов + листинга
    slot0_buf = None
    error_msg = None
    for item in parsed_items:
        kind = item[0]
        try:
            if kind == "WORD":
                _, cur_pc, w, desc = item
                write_mem(cur_pc, w, desc)
            elif kind == "DATA":
                _, cur_pc, tok, desc = item
                if tok in labels:
                    w = pack_word_from_trits(int_to_trits(labels[tok], 20))
                else:
                    w = parse_literal(tok)
                write_mem(cur_pc, w, desc)
            elif kind == "INST":
                _, cur_pc, cur_slot, mnem, addr_tok, mod_val, src_text = item
                addr_val = 0 if mnem == "HALT" else (labels[addr_tok] if addr_tok in labels else int(addr_tok, 0))
                tr10 = encode_setun_slot(mnem, addr_val, mod_val)
                resolved_info = f"{src_text} (A={addr_val})" if addr_tok in labels else src_text
                if cur_slot == 0:
                    slot0_buf = (tr10, resolved_info)
                else:
                    write_mem(cur_pc, pack_word_from_trits(tr10 + slot0_buf[0]), f"{slot0_buf[1]:<28} | {resolved_info}")
                    slot0_buf = None
        except ValueError as e:
            cur_pc = item[1]
            desc = item[-1]
            listing[cur_pc] = f"ERROR: {e}  <-- [{desc}]"
            mem[cur_pc] = 0
            error_msg = f"Ошибка на адресе [{cur_pc:04d}] ({desc}): {e}"
            break

    return mem, listing, error_msg

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="TRV20 / Setun Macro Assembler")
    ap.add_argument("src", help="Входной .asm файл")
    ap.add_argument("--lst", help="Выходной файл ассемблерного листинга")
    ap.add_argument("--tcl", help="Выходной .tcl для JTAG-AXI")
    ap.add_argument("--coe", help="Выходной .coe для Vivado BRAM")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as f:
        mem, listing, error_msg = assemble(f.readlines())

    out_lines = [f"[{addr:04d}] 0x{mem[addr]:08X}  ; {listing[addr]}" for addr in sorted(mem)]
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
