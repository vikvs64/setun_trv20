import re

BIAS5 = 121
BIAS20 = 1743392200
POW3 = [3**i for i in range(41)]

def int_to_trits(val: int, n: int) -> list[int]:
    bias = (POW3[n] - 1) // 2
    u = val + bias
    if u < 0 or u >= POW3[n]:
        raise ValueError(f"Значение {val} вне диапазона {n} тритов ([-{bias}..+{bias}])")
    res = []
    for _ in range(n):
        res.append(u % 3)  # 0='-', 1='0', 2='+'
        u //= 3
    return res

def trits_to_int(trits: list[int]) -> int:
    return sum((t - 1) * POW3[i] for i, t in enumerate(trits))

def pack_word_from_trits(trits20: list[int]) -> int:
    assert len(trits20) == 20
    weights = [1, 3, 9, 27, 81]
    word = 0
    for b in range(4):
        acc = sum(trits20[b * 5 + i] * weights[i] for i in range(5))
        word |= (acc & 0xFF) << (b * 8)
    return word

def unpack_word_to_trits(word: int) -> list[int]:
    trits = []
    for b in range(4):
        rem = (word >> (b * 8)) & 0xFF
        if rem > 242:
            trits.extend([1] * 5)
        else:
            for _ in range(5):
                trits.append(rem % 3)
                rem //= 3
    return trits

def format_trits20(word: int) -> str:
    t = unpack_word_to_trits(word)
    chars = ["-" if x == 0 else ("0" if x == 1 else "+") for x in reversed(t)]
    s = "".join(chars)
    return f"{s[0:5]}_{s[5:10]}_{s[10:15]}_{s[15:20]}"

def parse_literal(tok: str) -> int:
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
        for ch in reversed(clean):
            if not is_unsigned:
                if ch == "-": trits.append(0)
                elif ch == "0": trits.append(1)
                elif ch == "+": trits.append(2)
                else: raise ValueError(f"Недопустимый трит '{ch}' в {tok}")
            else:
                if ch in "012": trits.append(int(ch))
                else: raise ValueError(f"Недопустимый беззнаковый трит '{ch}' в {tok}")
        return pack_word_from_trits(trits)

    parts = body.split("_")
    if len(parts) > 4:
        raise ValueError(f"Ожидается не более 4 трайтов в {tok}")
    parts = ["0"] * (4 - len(parts)) + parts
    base = {"x": 16, "d": 10, "o": 8}[fmt]
    word = 0
    for idx, p in enumerate(reversed(parts)):
        v = int(p, base)
        raw_b = v if is_unsigned else (v + BIAS5)
        if not (0 <= raw_b <= 242):
            raise ValueError(f"Трайт '{p}' вне диапазона в {tok}")
        word |= (raw_b & 0xFF) << (idx * 8)
    return word

def decode_trv20_float(word: int) -> tuple[float, float, int]:
    """Декодирует 20-тритное слово как TRV20-Float: [19:15] exp (5т), [14:0] mant (15т, масштаб 3^13)."""
    t = unpack_word_to_trits(word)
    mant_raw = trits_to_int(t[0:15])
    exp_val = trits_to_int(t[15:20])
    mant_f = mant_raw / POW3[13]
    val = mant_f * (3.0 ** exp_val) if -60 <= exp_val <= 60 else float("inf")
    return val, mant_f, exp_val

def decode_setun_fp_pair(mant_word: int, exp_word: int) -> tuple[float, float, int]:
    """Декодирует пару слов Сетуни (мантисса 3^15 + порядок 3^p)."""
    mant_raw = trits_to_int(unpack_word_to_trits(mant_word)[:18])
    exp_val = trits_to_int(unpack_word_to_trits(exp_word)[:18])
    mant_f = mant_raw / POW3[15]
    val = mant_f * (3.0 ** exp_val) if -60 <= exp_val <= 60 else float("inf")
    return val, mant_f, exp_val

def word_idx_to_axi_addr(idx: int) -> int:
    u, packed = idx, 0
    for b in range(4):
        packed |= (u % 243) << (b * 8)
        u //= 243
    return (packed << 2) & 0xFFFFFFFF

def word_to_nonary(word: int) -> str:
    """Преобразует упакованное 20-тритное слово (u32) в 10-символьную девятеричную строку (0..8)."""
    t = unpack_word_to_trits(word)
    digits = [str(t[i * 2 + 1] * 3 + t[i * 2]) for i in reversed(range(10))]
    return "".join(digits)

def nonary_to_word(s: str) -> int:
    """Преобразует девятеричную строку (до 10 цифр 0..8) в упакованное 20-тритное слово (u32)."""
    clean = s.strip().rjust(10, "0")
    if len(clean) > 10 or any(c not in "012345678" for c in clean):
        raise ValueError(f"Некорректное девятеричное слово: {s}")
    trits = []
    for ch in reversed(clean):
        d = int(ch)
        trits.append(d % 3)
        trits.append(d // 3)
    return pack_word_from_trits(trits)

def int_to_nonary(val: int) -> str:
    """Переводит беззнаковое целое число в девятеричную строку (0..8)."""
    if val <= 0:
        return "0"
    digits = []
    while val > 0:
        digits.append(str(val % 9))
        val //= 9
    return "".join(reversed(digits))

def nonary_to_int(s: str) -> int:
    """Переводит девятеричную строку (0..8) в беззнаковое целое число."""
    return int(s.strip(), 9)
