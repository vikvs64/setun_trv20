from ..core.ternary import int_to_trits, trits_to_int, pack_word_from_trits, unpack_word_to_trits
from .mmio import MmioController

class Trv20Cpu:
    def __init__(self, mem_init: dict[int, int], mmio: MmioController | None = None):
        self.mem = dict(mem_init)
        self.mmio = mmio or MmioController()
        self.regs = [0] * 27      # t0..t26 (t0 всегда 0)
        self.s_base = 0           # t4: 32-битный базовый адрес сегмента
        self.call_stack = []      # аппаратный стек возвратов (t5 / S_LINK)
        self.pc = 0
        self.slot = 0
        self.omega = 1            # 0='-', 1='0', 2='+'
        self.halted = False
        self.active_blocks = ["mem"]

    @property
    def s(self): return self.regs[1]
    @s.setter
    def s(self, v): self.regs[1] = v

    @property
    def r(self): return self.regs[2]
    @r.setter
    def r(self, v): self.regs[2] = v

    @property
    def f(self): return self.regs[3]
    @f.setter
    def f(self, v): self.regs[3] = v

    def _update_omega(self, val: int):
        self.omega = 2 if val > 0 else (0 if val < 0 else 1)

    def _read_word(self, word_addr: int) -> int:
        return self.mem.get(word_addr, 0x79797979)

    def _write_word(self, word_addr: int, val: int):
        self.mem[word_addr] = val & 0xFFFFFFFF

    def step(self) -> bool:
        if self.halted:
            return False

        raw_inst = self._read_word(self.pc)
        tr20 = unpack_word_to_trits(raw_inst)
        slot_tr = tr20[10:20] if self.slot == 0 else tr20[0:10]

        mod_t = slot_tr[0]
        op = trits_to_int(slot_tr[1:4])
        addr_a = trits_to_int(slot_tr[4:9])

        mod_val = 1 if mod_t == 2 else (-1 if mod_t == 0 else 0)
        eff_word_offset = addr_a + mod_val * self.f
        byte_addr = (self.s_base + eff_word_offset * 4) & 0xFFFFFFFF
        word_addr = byte_addr >> 2

        self.active_blocks = ["mem", "decoder", "alu"]
        next_pc = self.pc
        next_slot = 1 if self.slot == 0 else 0
        if self.slot == 1:
            next_pc += 1

        if op == 0:     # NOP
            pass
        elif op == -13: # LD
            self.s = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self._update_omega(self.s)
        elif op == -12: # LDF
            self.f = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:5])
        elif op == -11: # LDR
            self.r = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
        elif op == -10: # STF
            self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.f, 20)))
        elif op == -9:  # ST
            self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.s, 20)))
        elif op == -8:  # STR
            self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.r, 20)))
        elif op == -7:  # MIN
            ta = int_to_trits(self.s, 18)
            tb = unpack_word_to_trits(self._read_word(word_addr))[:18]
            self.s = trits_to_int([min(a, b) for a, b in zip(ta, tb)])
            self._update_omega(self.s)
        elif op == -6:  # MAX
            ta = int_to_trits(self.s, 18)
            tb = unpack_word_to_trits(self._read_word(word_addr))[:18]
            self.s = trits_to_int([max(a, b) for a, b in zip(ta, tb)])
            self._update_omega(self.s)
        elif op == -4:  # ADD
            self.s += trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self._update_omega(self.s)
        elif op == -3:  # SUB
            self.s -= trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self._update_omega(self.s)
        elif op == -1:  # ADDF
            self.f = max(-121, min(121, self.f + eff_word_offset))
        elif op == 1:   # SHL
            sh = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self.s = (self.s << sh) & 0xFFFFFFFF
            self._update_omega(self.s)
        elif op == 2:   # SHR
            sh = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self.s = (self.s & 0xFFFFFFFF) >> sh
            self._update_omega(self.s)
        elif op == 4:   # IN
            self.active_blocks = ["mmio", "decoder", "alu"]
            self.s = self.mmio.read(byte_addr, self.mem.get)
            self._update_omega(self.s)
        elif op == 5:   # OUT
            self.active_blocks = ["mmio", "decoder"]
            self.mmio.write(byte_addr, self.s, self._write_word)
        elif op == 6:   # CALL
            ret_pc = (self.pc + 1) if self.slot == 1 else self.pc
            self.call_stack.append(ret_pc)
            self.regs[5] = ret_pc
            next_pc, next_slot = word_addr, 0
        elif op == 7:   # RET
            next_pc = self.call_stack.pop() if self.call_stack else 0
            self.regs[5] = self.call_stack[-1] if self.call_stack else 0
            next_slot = 0
        elif op == 8:   # SBASE
            self.s_base = self.mem.get(word_addr, 0)
            self.regs[4] = self.s_base
        elif op == 9:   # INV
            self.s = -self.s
            self._update_omega(self.s)
        elif op == 10:  # JMP
            next_pc, next_slot = word_addr, 0
        elif op == 11:  # JLT
            if self.omega == 0: next_pc, next_slot = word_addr, 0
        elif op == 12:  # JEQ
            if self.omega == 1: next_pc, next_slot = word_addr, 0
        elif op == 13:  # JGT / HALT
            if eff_word_offset == 0 and self.s_base == 0:
                self.halted = True
                return False
            if self.omega == 2: next_pc, next_slot = word_addr, 0
        else:
            raise RuntimeError(f"Неизвестный опкод {op} на PC={self.pc}.{self.slot}")

        self.pc, self.slot = next_pc, next_slot
        return True
