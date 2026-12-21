import struct
from ..core.ternary import word_idx_to_axi_addr, trits_to_int, int_to_trits, pack_word_from_trits, unpack_word_to_trits, format_trits20, decode_trv20_float, decode_setun_fp_pair
from ..core.isa import REG_ABI
from .backend import SdbTarget

try:
    import serial
except ImportError:
    serial = None

class FpgaUartTarget(SdbTarget):
    """Аппаратный драйвер sdb для общения с CDU v2 (ASCII CLI) на плате PZ-A7100-KFB."""
    name = "FPGA PZ-A7100-KFB (CDU v2)"

    def __init__(self, port: str = "/dev/ttyUSB2", baud: int = 115200):
        self.port, self.baud, self.ser = port, baud, None
        self.breakpoints: set[tuple[int, int]] = set()
        self.cached_pc = self.cached_slot = 0
        self.cached_omega = 1
        self.cached_halted = self.cached_hit_bp = False
        self.cached_regs = [0] * 27
        self.cached_mem: dict[int, int] = {}

    def set_port(self, port: str) -> None:
        if self.port != port:
            if self.ser and self.ser.is_open: self.ser.close()
            self.ser = None; self.port = port

    def _ensure_open(self):
        if self.ser and self.ser.is_open: return
        if serial is None: raise RuntimeError("Пакет pyserial не установлен")
        self.ser = serial.Serial(self.port, self.baud, timeout=0.6)

    def _cmd(self, payload: bytes) -> str:
        self._ensure_open()
        self.ser.reset_input_buffer()
        self.ser.write(payload)
        raw = self.ser.read_until(b"TRV2>")
        txt = raw.decode("ascii", errors="ignore")
        if txt.endswith("TRV2>"): txt = txt[:-5]
        return txt.strip()

    def _parse_pc_st(self, resp: str):
        for tok in resp.split():
            if tok.startswith("pc="): self.cached_pc = int(tok[3:], 16)
            elif tok.startswith("st="):
                st = int(tok[3:], 16)
                self.cached_halted = bool(st & 1); self.cached_hit_bp = bool(st & 2)
            elif len(tok) == 8 and all(c in "0123456789ABCDEFabcdef" for c in tok):
                self.cached_pc = int(tok, 16)

    def ping(self) -> bool:
        self._ensure_open()
        self.ser.reset_input_buffer()
        self.ser.write(b"\r")
        return b"TRV2>" in self.ser.read_until(b"TRV2>")

    def reset(self) -> None:
        self._parse_pc_st(self._cmd(b"T"))

    def step(self, count: int = 1) -> str:
        if count >= 10000:
            self._cmd(b"R")
            self._parse_pc_st(self._cmd(b"P"))
        else:
            for _ in range(count):
                self._parse_pc_st(self._cmd(b"S"))
        return "breakpoint" if self.cached_hit_bp else ("halt" if self.cached_halted else "step")

    def load_image(self, mem: dict[int, int]) -> None:
        self.reset(); self.breakpoints.clear()
        if not mem: return
        addrs = sorted(mem.keys()); idx = 0
        while idx < len(addrs):
            st_a = addrs[idx]; chunk = [mem[st_a]]
            while len(chunk) < 16 and (idx + len(chunk)) < len(addrs) and addrs[idx + len(chunk)] == st_a + len(chunk):
                chunk.append(mem[st_a + len(chunk)])
            words_hex = " ".join(f"{w & 0xFFFFFFFF:08X}" for w in chunk)
            self._cmd(f"WM {word_idx_to_axi_addr(st_a):X} {words_hex}\n".encode("ascii"))
            idx += len(chunk)
        self.cached_mem = dict(mem)

    def toggle_breakpoint(self, addr: int, slot: int = 0) -> bool:
        key = (addr, slot)
        if key in self.breakpoints: self.breakpoints.remove(key); return False
        self.breakpoints.add(key); return True

    def get_breakpoints(self) -> list[tuple[int, int]]: return sorted(self.breakpoints)

    def read_regs(self) -> list[int]:
        resp = self._cmd(b"DR\n")
        words = [int(t, 16) for t in resp.split() if len(t) == 8]
        if len(words) >= 27:
            self.cached_regs = [trits_to_int(unpack_word_to_trits(w)[:18]) for w in words[:27]]
        return list(self.cached_regs)

    def write_reg(self, idx: int, val: int) -> None:
        w = pack_word_from_trits(int_to_trits(val, 20))
        self._cmd(f"WR {idx:X} {w:08X}\n".encode("ascii"))

    def read_mem(self, start_addr: int, count: int) -> dict[int, int]:
        res = {}
        for off in range(0, count, 16):
            n = min(16, count - off)
            resp = self._cmd(f"DM {word_idx_to_axi_addr(start_addr + off):X} {n:X}\n".encode("ascii"))
            words = [int(t, 16) for t in resp.split() if len(t) == 8]
            for i, w in enumerate(words):
                res[start_addr + off + i] = w; self.cached_mem[start_addr + off + i] = w
        return res

    def write_mem(self, addr: int, word: int) -> None:
        self._cmd(f"WM {word_idx_to_axi_addr(addr):X} {word & 0xFFFFFFFF:08X}\n".encode("ascii"))
        self.cached_mem[addr] = word & 0xFFFFFFFF

    def send_uart_rx(self, text: str) -> None: pass

    def get_state_dict(self) -> dict:
        try:
            self._parse_pc_st(self._cmd(b"I"))
            regs = self.read_regs(); mem = self.read_mem(0, 64); status_str = "ok"
        except Exception as e:
            regs, mem, status_str = self.cached_regs, self.cached_mem, f"fpga_offline: {e}"
        s_word = mem.get(0, 0x79797979)
        regs_list = [{"idx": i, "name": rn, "alias": al, "val": regs[i], "hex": f"0x{regs[i] & 0xFFFFFFFF:08X}"} for i, (rn, al) in enumerate(REG_ABI)]
        return {
            "status": status_str, "target": self.name, "halted": self.cached_halted, "hit_bp": self.cached_hit_bp,
            "breakpoints": [f"{a}:{sl}" for a, sl in sorted(self.breakpoints)], "pc": self.cached_pc, "slot": self.cached_slot,
            "s": regs[1], "s_hex": f"0x{regs[1] & 0xFFFFFFFF:08X}", "s_trits": format_trits20(s_word), "omega": "0",
            "leds": 0, "call_stack": [], "uart_tx": "", "active_blocks": ["cdu", "mcu", "mem"],
            "mem_words": [{"addr": a, "hex": f"0x{mem.get(a, 0x79797979):08X}", "trits": format_trits20(mem.get(a, 0x79797979)),
                           "val": trits_to_int(unpack_word_to_trits(mem.get(a, 0x79797979))[:18]),
                           "flt": f"{decode_trv20_float(mem.get(a, 0x79797979))[0]:.6g}",
                           "fp_pair": f"{decode_setun_fp_pair(mem.get(a, 0x79797979), mem.get(a+1, 0x79797979))[0]:.8g}",
                           "used": a in mem} for a in range(64)],
            "regs": regs_list
        }
