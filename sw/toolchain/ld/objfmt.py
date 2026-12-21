import json
import struct
import zlib
from ..core.ternary import word_idx_to_axi_addr
from pathlib import Path

TRV_MAGIC = b"TRV\x01"
TRV_HEADER_FMT = "<4sIIIII"  # magic, entry_pc, text_words, data_words, bss_words, crc32
TRV_HEADER_SIZE = struct.calcsize(TRV_HEADER_FMT)


def save_object(path: str | Path, obj: dict) -> None:
    Path(path).write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def load_object(path: str | Path) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def save_archive(path: str | Path, modules: dict[str, dict]) -> None:
    payload = {"format": "trv20-ar-v1", "modules": modules}
    Path(path).write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def load_archive(path: str | Path) -> dict[str, dict]:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if data.get("format") != "trv20-ar-v1":
        raise ValueError(f"Неизвестный формат архива: {path}")
    return data["modules"]


def pack_trv(text_words: list[int], data_words: list[int], entry_pc: int = 0, bss_words: int = 0) -> bytes:
    all_words = text_words + data_words
    body = struct.pack(f"<{len(all_words)}I", *(w & 0xFFFFFFFF for w in all_words)) if all_words else b""
    crc = zlib.crc32(body) & 0xFFFFFFFF
    hdr = struct.pack(TRV_HEADER_FMT, TRV_MAGIC, entry_pc, len(text_words), len(data_words), bss_words, crc)
    return hdr + body


def unpack_trv(blob: bytes) -> dict:
    if len(blob) < TRV_HEADER_SIZE:
        raise ValueError("Файл .trv повреждён: размер меньше заголовка")
    magic, entry_pc, n_text, n_data, n_bss, crc = struct.unpack(TRV_HEADER_FMT, blob[:TRV_HEADER_SIZE])
    if magic != TRV_MAGIC:
        raise ValueError("Неверная сигнатура .trv (ожидалось TRV\\x01)")
    body = blob[TRV_HEADER_SIZE:]
    expected_bytes = (n_text + n_data) * 4
    if len(body) != expected_bytes:
        raise ValueError(f"Неверный размер тела .trv: {len(body)} != {expected_bytes}")
    if (zlib.crc32(body) & 0xFFFFFFFF) != crc:
        raise ValueError("Ошибка контрольной суммы CRC32 в файле .trv")
    total = n_text + n_data
    words = list(struct.unpack(f"<{total}I", body)) if total else []
    mem = {addr: w for addr, w in enumerate(words)}
    return {
        "entry_pc": entry_pc,
        "text_words": n_text,
        "data_words": n_data,
        "bss_words": n_bss,
        "mem": mem,
    }


def export_intel_hex(mem: dict[int, int]) -> str:
    """Экспортирует карту 32-битных слов {word_addr: word32} в стандартный Intel HEX (32-бит адресация)."""
    lines: list[str] = []
    cur_hi = None
    for w_addr in sorted(mem.keys()):
        b_addr = word_idx_to_axi_addr(w_addr)
        hi = (b_addr >> 16) & 0xFFFF
        if hi != cur_hi:
            cur_hi = hi
            rec = bytes([2, 0, 0, 4, (hi >> 8) & 0xFF, hi & 0xFF])
            csum = ((~sum(rec) + 1) & 0xFF)
            lines.append(f":{rec.hex().upper()}{csum:02X}")
        lo = b_addr & 0xFFFF
        word_bytes = struct.pack("<I", mem[w_addr] & 0xFFFFFFFF)
        rec = bytes([4, (lo >> 8) & 0xFF, lo & 0xFF, 0]) + word_bytes
        csum = ((~sum(rec) + 1) & 0xFF)
        lines.append(f":{rec.hex().upper()}{csum:02X}")
    lines.append(":00000001FF")
    return "\n".join(lines) + "\n"


def parse_intel_hex(text: str) -> dict[int, int]:
    """Читает стандартный Intel HEX в карту {word_addr: word32}."""
    byte_map: dict[int, int] = {}
    ext_hi = 0
    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if not line.startswith(":"):
            raise ValueError(f"Некорректная строка Intel HEX: {line}")
        raw_bytes = bytes.fromhex(line[1:])
        if (sum(raw_bytes) & 0xFF) != 0:
            raise ValueError(f"Ошибка контрольной суммы Intel HEX: {line}")
        length = raw_bytes[0]
        offset = (raw_bytes[1] << 8) | raw_bytes[2]
        rec_type = raw_bytes[3]
        payload = raw_bytes[4:4 + length]
        if rec_type == 0x00:
            base = (ext_hi << 16) | offset
            for i, b in enumerate(payload):
                byte_map[base + i] = b
        elif rec_type == 0x04 and length == 2:
            ext_hi = (payload[0] << 8) | payload[1]
        elif rec_type == 0x01:
            break
    mem: dict[int, int] = {}
    word_addrs = {b_addr >> 2 for b_addr in byte_map.keys()}
    for w_addr in sorted(word_addrs):
        b0 = byte_map.get(w_addr * 4 + 0, 0)
        b1 = byte_map.get(w_addr * 4 + 1, 0)
        b2 = byte_map.get(w_addr * 4 + 2, 0)
        b3 = byte_map.get(w_addr * 4 + 3, 0)
        mem[w_addr] = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    return mem
