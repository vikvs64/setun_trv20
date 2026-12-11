import struct
from ..core.ternary import trits_to_int, int_to_trits, pack_word_from_trits, unpack_word_to_trits, format_trits20, decode_trv20_float, decode_setun_fp_pair
from ..core.isa import REG_ABI
from .backend import SdbTarget

try:
    import serial
except ImportError:
    serial = None

class FpgaUartTarget(SdbTarget):
    """Аппаратный драйвер sdb для общения с блоком CDU на плате PZ-A7100-KFB по UART."""
    name = "FPGA PZ-A7100-KFB (UART)"

    CMD_PING       = 0x00
    CMD_HALT       = 0x01
    CMD_STEP       = 0x02
    CMD_RUN        = 0x03
    CMD_RESET      = 0x04
    CMD_READ_REGS  = 0x10
    CMD_WRITE_REG  = 0x11
    CMD_READ_MEM   = 0x20
    CMD_WRITE_MEM  = 0x21
    CMD_SET_BP     = 0x30

    def __init__(self, port: str = "/dev/ttyUSB1", baud: int = 115200):
        self.port = port
        self.baud = baud
        self.ser = None
        self.breakpoints: set[tuple[int, int]] = set()
        self.bp_slots: dict[int, tuple[int, int] | None] = {0: None, 1: None, 2: None, 3: None}
        self.cached_pc = 0
        self.cached_slot = 0
        self.cached_omega = 1
        self.cached_halted = False
        self.cached_hit_bp = False
        self.cached_regs = [0] * 27
        self.cached_mem: dict[int, int] = {}

    def set_port(self, port: str) -> None:
        if self.port != port:
            if self.ser and self.ser.is_open:
                self.ser.close()
            self.ser = None
            self.port = port

    def _ensure_open(self):
        if self.ser and self.ser.is_open:
            return
        if serial is None:
            raise RuntimeError("Пакет pyserial не установлен (sudo apt install python3-serial)")
        self.ser = serial.Serial(self.port, self.baud, timeout=0.5)

    def _parse_status(self, raw: bytes):
        if len(raw) < 5:
            return
        flags, pc = struct.unpack("<BI", raw[:5])
        self.cached_halted = bool(flags & 1)
        self.cached_hit_bp = bool(flags & 2)
        self.cached_slot   = (flags >> 2) & 1
        self.cached_omega  = (flags >> 3) & 3
        self.cached_pc     = pc

    def ping(self) -> bool:
        self._ensure_open()
        self.ser.write(bytes([self.CMD_PING]))
        return self.ser.read(1) == b"\x54"

    def load_image(self, mem: dict[int, int]) -> None:
        self.reset()
        self.breakpoints.clear()
        self.bp_slots = {0: None, 1: None, 2: None, 3: None}
        if not mem:
            return
        addrs = sorted(mem.keys())
        idx = 0
        while idx < len(addrs):
            start = addrs[idx]
            chunk = [mem[start]]
            while len(chunk) < 64 and (idx + len(chunk)) < len(addrs) and addrs[idx + len(chunk)] == start + len(chunk):
                chunk.append(mem[start + len(chunk)])
            pkt = bytearray([self.CMD_WRITE_MEM]) + struct.pack("<IB", start * 4, len(chunk))
            for w in chunk:
                pkt += struct.pack("<I", w & 0xFFFFFFFF)
            self._ensure_open()
            self.ser.write(pkt)
            self.ser.read(1)
            idx += len(chunk)
        self.cached_mem = dict(mem)

    def reset(self) -> None:
        self._ensure_open()
        self.ser.write(bytes([self.CMD_RESET]))
        self._parse_status(self.ser.read(5))

    def step(self, count: int = 1) -> str:
        self._ensure_open()
        if count >= 10000:
            self.ser.write(bytes([self.CMD_RUN]))
        else:
            self.ser.write(bytes([self.CMD_STEP]) + struct.pack("<I", count))
        self.ser.write(bytes([self.CMD_HALT]))
        self._parse_status(self.ser.read(5))
        return "breakpoint" if self.cached_hit_bp else ("halt" if self.cached_halted else "step")

    def toggle_breakpoint(self, addr: int, slot: int = 0) -> bool:
        self._ensure_open()
        key = (addr, slot)
        if key in self.breakpoints:
            self.breakpoints.remove(key)
            for bid, val in self.bp_slots.items():
                if val == key:
                    self.bp_slots[bid] = None
                    self.ser.write(bytes([self.CMD_SET_BP, bid, 0, slot]) + struct.pack("<I", pack_word_from_trits(int_to_trits(addr, 20))))
                    self.ser.read(1)
            return False
        for bid, val in self.bp_slots.items():
            if val is None:
                self.bp_slots[bid] = key
                self.breakpoints.add(key)
                self.ser.write(bytes([self.CMD_SET_BP, bid, 1, slot]) + struct.pack("<I", pack_word_from_trits(int_to_trits(addr, 20))))
                self.ser.read(1)
                return True
        raise RuntimeError("Все 4 аппаратные точки останова CDU (BP0..BP3) заняты")

    def get_breakpoints(self) -> list[tuple[int, int]]:
        return sorted(self.breakpoints)

    def read_regs(self) -> list[int]:
        self._ensure_open()
        self.ser.write(bytes([self.CMD_READ_REGS]))
        raw = self.ser.read(27 * 4)
        if len(raw) == 27 * 4:
            words = struct.unpack("<27I", raw)
            self.cached_regs = [trits_to_int(unpack_word_to_trits(w)[:18]) for w in words]
        return list(self.cached_regs)

    def write_reg(self, idx: int, val: int) -> None:
        from ..core.ternary import pack_word_from_trits, int_to_trits
        self._ensure_open()
        w = pack_word_from_trits(int_to_trits(val, 20))
        self.ser.write(bytes([self.CMD_WRITE_REG, idx]) + struct.pack("<I", w))
        self.ser.read(1)

    def read_mem(self, start_addr: int, count: int) -> dict[int, int]:
        self._ensure_open()
        res = {}
        for off in range(0, count, 64):
            n = min(64, count - off)
            self.ser.write(bytes([self.CMD_READ_MEM]) + struct.pack("<IB", (start_addr + off) * 4, n))
            raw = self.ser.read(n * 4)
            for i in range(len(raw) // 4):
                w = struct.unpack("<I", raw[i*4:(i+1)*4])[0]
                res[start_addr + off + i] = w
                self.cached_mem[start_addr + off + i] = w
        return res

    def write_mem(self, addr: int, word: int) -> None:
        self._ensure_open()
        self.ser.write(bytes([self.CMD_WRITE_MEM]) + struct.pack("<IBI", addr * 4, 1, word & 0xFFFFFFFF))
        self.ser.read(1)
        self.cached_mem[addr] = word & 0xFFFFFFFF

    def send_uart_rx(self, text: str) -> None:
        pass

    def get_state_dict(self) -> dict:
        try:
            regs = self.read_regs()
            mem = self.read_mem(0, 128)
            status_str = "ok"
        except Exception as e:
            regs = self.cached_regs
            mem = self.cached_mem
            status_str = f"fpga_offline: {e}"

        s_word = mem.get(0, 0x79797979)
        regs_list = [{"idx": i, "name": rname, "alias": alias, "val": regs[i], "hex": f"0x{regs[i] & 0xFFFFFFFF:08X}"}
                     for i, (rname, alias) in enumerate(REG_ABI)]
        return {
            "status": status_str,
            "target": self.name,
            "halted": self.cached_halted,
            "hit_bp": self.cached_hit_bp,
            "breakpoints": [f"{a}:{sl}" for a, sl in sorted(self.breakpoints)],
            "pc": self.cached_pc,
            "slot": self.cached_slot,
            "s": regs[1],
            "s_hex": f"0x{regs[1] & 0xFFFFFFFF:08X}",
            "s_trits": format_trits20(s_word),
            "omega": "-" if self.cached_omega == 0 else ("0" if self.cached_omega == 1 else "+"),
            "leds": 0,
            "call_stack": [],
            "uart_tx": "",
            "active_blocks": ["cdu", "mcu", "mem"],
            "mem_words": [{"addr": a, "hex": f"0x{mem.get(a, 0x79797979):08X}",
                           "trits": format_trits20(mem.get(a, 0x79797979)),
                           "val": trits_to_int(unpack_word_to_trits(mem.get(a, 0x79797979))[:18]),
                           "flt": f"{decode_trv20_float(mem.get(a, 0x79797979))[0]:.6g}",
                           "fp_pair": f"{decode_setun_fp_pair(mem.get(a, 0x79797979), mem.get(a+1, 0x79797979))[0]:.8g}",
                           "used": a in mem}
                          for a in range(128)],
            "regs": regs_list
        }
