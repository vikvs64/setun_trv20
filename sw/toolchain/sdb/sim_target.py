from ..core.ternary import word_to_nonary, int_to_nonary
from ..core.ternary import int_to_trits, trits_to_int, pack_word_from_trits, unpack_word_to_trits, format_trits20, decode_trv20_float, decode_setun_fp_pair
from ..core.isa import REG_ABI
from ..emu.cpu import Trv20Cpu
from ..emu.mmio import MmioController
from .backend import SdbTarget

class SimTarget(SdbTarget):
    name = "Sim CPU (Python)"

    def __init__(self):
        self.mem_image: dict[int, int] = {}
        self.breakpoints: set[tuple[int, int]] = set()
        self.stop_reason: str = "init"
        self.cpu = Trv20Cpu({}, mmio=MmioController(interactive=False))

    def load_image(self, mem: dict[int, int]) -> None:
        self.mem_image = dict(mem)
        self.breakpoints.clear()
        self.reset()

    def reset(self) -> None:
        self.stop_reason = "reset"
        self.cpu = Trv20Cpu(dict(self.mem_image), mmio=MmioController(interactive=False))

    def step(self, count: int = 1) -> str:
        self.stop_reason = "step"
        self.cpu.mmio.waiting_rx = False
        for i in range(count):
            if i > 0 and (self.cpu.pc, self.cpu.slot) in self.breakpoints:
                self.stop_reason = "breakpoint"
                break
            if not self.cpu.step():
                self.stop_reason = "halt"
                break
            if count > 1 and self.cpu.mmio.waiting_rx:
                self.stop_reason = "waiting_rx"
                break
            if count > 1 and (self.cpu.pc, self.cpu.slot) in self.breakpoints:
                self.stop_reason = "breakpoint"
                break
        return self.stop_reason

    def toggle_breakpoint(self, addr: int, slot: int = 0) -> bool:
        key = (addr, slot)
        if key in self.breakpoints:
            self.breakpoints.remove(key)
            return False
        self.breakpoints.add(key)
        return True

    def get_breakpoints(self) -> list[tuple[int, int]]:
        return sorted(self.breakpoints)

    def read_regs(self) -> list[int]:
        return list(self.cpu.regs)

    def write_reg(self, idx: int, val: int) -> None:
        if 1 <= idx < 27:
            self.cpu.regs[idx] = val
            if idx == 4:
                self.cpu.s_base = val

    def read_mem(self, start_addr: int, count: int) -> dict[int, int]:
        return {a: self.cpu.mem.get(a, 0x79797979) for a in range(start_addr, start_addr + count)}

    def write_mem(self, addr: int, word: int) -> None:
        self.cpu.mem[addr] = word & 0xFFFFFFFF

    def send_uart_rx(self, text: str) -> None:
        for ch in text:
            self.cpu.mmio.rx_fifo.append(ord(ch))

    def get_state_dict(self) -> dict:
        c = self.cpu
        s_word = pack_word_from_trits(int_to_trits(c.s, 20))
        regs_list = []
        for i, (rname, alias) in enumerate(REG_ABI):
            w = c.s_base if i == 4 else pack_word_from_trits(int_to_trits(c.regs[i], 20))
            regs_list.append({"idx": i, "name": rname, "alias": alias, "val": c.regs[i], "hex": f"0x{w:08X}", "nonary": word_to_nonary(w)})

        max_addr = max(128, (max(c.mem.keys()) + 8) if c.mem else 128)
        return {
            "status": "ok",
            "target": self.name,
            "halted": c.halted,
            "waiting_rx": (self.stop_reason == "waiting_rx"),
            "hit_bp": (self.stop_reason == "breakpoint"),
            "breakpoints": [f"{a}:{sl}" for a, sl in sorted(self.breakpoints)],
            "pc": c.pc,
            "slot": c.slot,
            "s": c.s,
            "s_hex": f"0x{s_word:08X}",
            "s_trits": format_trits20(s_word),
            "omega": "-" if c.omega == 0 else ("0" if c.omega == 1 else "+"),
            "leds": c.mmio.leds,
            "led_trits": list(c.mmio.led_trits),
            "call_stack": list(c.call_stack),
            "uart_tx": c.mmio.tx_log,
            "active_blocks": c.active_blocks,
            "mem_words": [{"addr": a, "addr_non": int_to_nonary(a).rjust(4, "0"), "hex": f"0x{c.mem.get(a, 0x79797979):08X}", "nonary": word_to_nonary(c.mem.get(a, 0x79797979)),
                           "trits": format_trits20(c.mem.get(a, 0x79797979)),
                           "val": trits_to_int(unpack_word_to_trits(c.mem.get(a, 0x79797979))[:18]),
                           "flt": f"{decode_trv20_float(c.mem.get(a, 0x79797979))[0]:.6g}", "fp_pair": f"{decode_setun_fp_pair(c.mem.get(a, 0x79797979), c.mem.get(a+1, 0x79797979))[0]:.8g}", "used": a in c.mem}
                          for a in range(max_addr)],
            "regs": regs_list
        }

    def load_binary(self, mem: dict[int, int], entry_pc: int = 0, label: str = "binary.trv") -> dict:
        self.cpu = Trv20Cpu(mem_init=mem, mmio=MmioController(interactive=False))
        self.cpu.pc = entry_pc
        self.listing = [{"line": i + 1, "addr": a, "slot": 0, "prefix": f"[{a:04d}.0] 0x{mem[a]:08X}", "text": f"    .word 0x{mem[a]:08X}", "error": False, "c_line": None} for i, a in enumerate(sorted(mem.keys()))]
        self.c_source, self.c_lines, self.stop_reason = f"// Loaded executable: {label}\n", [], "loaded"
        return {"ok": True, "errors": [], "listing": self.listing, "c_lines": []}
