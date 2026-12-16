from ..core.ternary import int_to_trits, trits_to_int, pack_word_from_trits, unpack_word_to_trits, POW3
from .mmio import MmioController

class Trv20Cpu:
    def __init__(self, mem_init: dict[int, int], mmio: MmioController | None = None):
        self.mem = dict(mem_init)
        self.mmio = mmio or MmioController()
        self.regs = [0] * 27
        self.s_base = 0
        self.call_stack = []
        self.pc = 0
        self.slot = 0
        self.omega = 1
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

    def _set_reg(self, idx: int, val: int):
        if idx != 0:
            self.regs[idx] = val
            self._update_omega(val)

    def _update_omega(self, val: int):
        self.omega = 2 if val > 0 else (0 if val < 0 else 1)

    def _read_word(self, word_addr: int) -> int:
        baddr = (word_addr << 2) & 0xFFFFFFFF
        if baddr in (0x04060000, 0x04060008):
            return pack_word_from_trits(int_to_trits(self.mmio.read(baddr, self.mem.get), 20))
        return self.mem.get(word_addr, 0x79797979)

    def _write_word(self, word_addr: int, val: int):
        baddr = (word_addr << 2) & 0xFFFFFFFF
        if baddr in (0x04060004, 0x00010000):
            raw_int = trits_to_int(unpack_word_to_trits(val)[:18])
            self.mmio.write(baddr, raw_int, lambda a, v: self.mem.__setitem__(a, v))
            return
        self.mem[word_addr] = val & 0xFFFFFFFF

    def _trit_shift(self, val: int, shift: int) -> int:
        if shift == 0: return val
        if shift > 0: return int(val * (3 ** min(shift, 18)))
        return int(val / (3 ** min(-shift, 18)))

    def _trit_mul3(self, a: int, b: int, width: int = 18) -> int:
        ta, tb = int_to_trits(a, width), int_to_trits(b, width)
        return trits_to_int([1 + (x - 1) * (y - 1) for x, y in zip(ta, tb)])

    def _exec_setun9(self, sl: list[int], cur_slot: int, next_pc: int, next_slot: int):
        mod_t, op, addr_a = sl[0], trits_to_int(sl[1:4]), trits_to_int(sl[4:9])
        mod_val = 1 if mod_t == 2 else (-1 if mod_t == 0 else 0)
        eff_off = addr_a + mod_val * self.f
        byte_addr = (self.s_base + eff_off * 4) & 0xFFFFFFFF
        word_addr = byte_addr >> 2

        if op == 0: pass
        elif op == -13: self.s = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18]); self._update_omega(self.s)
        elif op == -12: self.f = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:5])
        elif op == -11: self.r = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
        elif op == -10: self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.f, 20)))
        elif op == -9:  self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.s, 20)))
        elif op == -8:  self._write_word(word_addr, pack_word_from_trits(int_to_trits(self.r, 20)))
        elif op == -7:
            ta, tb = int_to_trits(self.s, 18), unpack_word_to_trits(self._read_word(word_addr))[:18]
            self.s = trits_to_int([min(a, b) for a, b in zip(ta, tb)]); self._update_omega(self.s)
        elif op == -6:
            ta, tb = int_to_trits(self.s, 18), unpack_word_to_trits(self._read_word(word_addr))[:18]
            self.s = trits_to_int([max(a, b) for a, b in zip(ta, tb)]); self._update_omega(self.s)
        elif op == -5:
            op_b = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self.s = self._trit_mul3(self.s, op_b, 18); self._update_omega(self.s)
        elif op == -4: self.s += trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18]); self._update_omega(self.s)
        elif op == -3: self.s -= trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18]); self._update_omega(self.s)
        elif op == -2:
            op_b = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            tr36 = int_to_trits(self.s * op_b, 36)
            self.r, self.s = trits_to_int(tr36[:18]), trits_to_int(tr36[15:33])
            self._update_omega(self.s)
        elif op == -1: self.f = max(-121, min(121, self.f + eff_off))
        elif op == 1:
            sh = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self.s = self._trit_shift(self.s, sh); self._update_omega(self.s)
        elif op == 2:
            sh = trits_to_int(unpack_word_to_trits(self._read_word(word_addr))[:18])
            self.s = self._trit_shift(self.s, -sh); self._update_omega(self.s)
        elif op == 3:
            shifts, limit = 0, POW3[17] // 2
            if self.s != 0:
                while abs(self.s) <= limit and shifts < 17:
                    self.s *= 3; shifts += 1
            self.f = shifts; self._update_omega(self.s)
        elif op == 4:
            self.active_blocks = ["mmio", "decoder", "alu"]
            self.s = self.mmio.read(byte_addr, self.mem.get); self._update_omega(self.s)
        elif op == 5:
            self.active_blocks = ["mmio", "decoder"]
            self.mmio.write(byte_addr, self.s, self._write_word)
        elif op == 6:
            ret_pc = (self.pc + 1) if cur_slot == 1 else self.pc
            self.call_stack.append(ret_pc); self.regs[5] = ret_pc
            return word_addr, 0, True
        elif op == 7:
            ret = self.call_stack.pop() if self.call_stack else 0
            self.regs[5] = self.call_stack[-1] if self.call_stack else 0
            return ret, 0, True
        elif op == 8: self.s_base = self.mem.get(word_addr, 0); self.regs[4] = self.s_base
        elif op == 9: self.s = -self.s; self._update_omega(self.s)
        elif op == 10: return word_addr, 0, True
        elif op == 11 and self.omega == 0: return word_addr, 0, True
        elif op == 12 and self.omega == 1: return word_addr, 0, True
        elif op == 13:
            if eff_off == 0 and self.s_base == 0:
                self.halted = True; return self.pc, cur_slot, True
            if self.omega == 2: return word_addr, 0, True
        return next_pc, next_slot, False

    def _exec_trv20c9(self, sl: list[int], cur_slot: int, next_pc: int, next_slot: int):
        op = trits_to_int(sl[6:9])
        rd = trits_to_int(sl[3:6]) + 13
        a2 = trits_to_int(sl[0:3])
        rs2 = a2 + 13
        if op == 0: pass
        elif op == -13: self._set_reg(rd, self.regs[rs2])
        elif op == -12: self._set_reg(rd, self.regs[rd] + self.regs[rs2])
        elif op == -11: self._set_reg(rd, self.regs[rd] - self.regs[rs2])
        elif op == -10: self._set_reg(rd, self.regs[rd] + a2)
        elif op == -9:  self._set_reg(rd, a2)
        elif op == -8:
            ta, tb = int_to_trits(self.regs[rd], 18), int_to_trits(self.regs[rs2], 18)
            self._set_reg(rd, trits_to_int([min(a, b) for a, b in zip(ta, tb)]))
        elif op == -7:
            ta, tb = int_to_trits(self.regs[rd], 18), int_to_trits(self.regs[rs2], 18)
            self._set_reg(rd, trits_to_int([max(a, b) for a, b in zip(ta, tb)]))
        elif op == -6:  self._set_reg(rd, self._trit_mul3(self.regs[rd], self.regs[rs2], 18))
        elif op == -5:  self._set_reg(rd, self._trit_shift(self.regs[rd], a2))
        elif op == -4:  self._set_reg(rd, self._trit_shift(self.regs[rd], -a2))
        elif op == -3:  self._set_reg(rd, -self.regs[rd])
        elif op == -2:  self.regs[7] -= 1; self._write_word(self.regs[7], pack_word_from_trits(int_to_trits(self.regs[rd], 20)))
        elif op == -1:  self._set_reg(rd, trits_to_int(unpack_word_to_trits(self._read_word(self.regs[7]))[:18])); self.regs[7] += 1
        elif op == 6:   self._set_reg(6, self.pc + 1); return self.regs[rd], 0, True
        elif op == 10:  return self.regs[rd], 0, True
        return next_pc, next_slot, False

    def _exec_trv20full(self, tr20: list[int]):
        op = trits_to_int(tr20[16:19])
        rd = trits_to_int(tr20[13:16]) + 13
        rs1 = trits_to_int(tr20[10:13]) + 13
        imm10 = trits_to_int(tr20[0:10])
        rs2 = trits_to_int(tr20[7:10]) + 13
        funct = trits_to_int(tr20[4:7])
        next_pc = self.pc + 1

        if op == -13:
            val = (self.regs[rs1] + self.regs[rs2]) if funct == 0 else ((self.regs[rs1] - self.regs[rs2]) if funct == 1 else (self.regs[rs1] * self.regs[rs2]))
            self._set_reg(rd, val)
        elif op == -12:
            if funct == 1: self._set_reg(rd, self._trit_mul3(self.regs[rs1], self.regs[rs2], 18))
            else:
                ta, tb = int_to_trits(self.regs[rs1], 18), int_to_trits(self.regs[rs2], 18)
                self._set_reg(rd, trits_to_int([min(a, b) if funct == -1 else max(a, b) for a, b in zip(ta, tb)]))
        elif op == -11:
            self._set_reg(rd, self._trit_shift(self.regs[rs1], self.regs[rs2] if funct == 1 else -self.regs[rs2]))
        elif op == -10: self._set_reg(rd, self.regs[rs1] + imm10)
        elif op == -9:
            self._set_reg(rd, self._trit_shift(self.regs[rs1], imm10 if funct == 1 else -imm10))
        elif op == -8:  self._set_reg(rd, trits_to_int(unpack_word_to_trits(self._read_word(self.regs[rs1] + imm10))[:18]))
        elif op == -7:  self._write_word(self.regs[rs1] + imm10, pack_word_from_trits(int_to_trits(self.regs[rd], 20)))
        elif op == -6:  self._set_reg(rd, self.pc + (imm10 * 59049))
        elif op == -5:  self._set_reg(rd, imm10 * 59049)
        elif op == -4:  self._set_reg(rd, self.pc + 1); next_pc = self.pc + imm10
        elif op == -3:  self._set_reg(rd, self.pc + 1); next_pc = self.regs[rs1] + imm10
        elif op == -2:
            self.active_blocks = ["mmio", "decoder", "alu"]
            baddr = ((self.regs[rs1] + imm10) << 2) & 0xFFFFFFFF
            self._set_reg(rd, self.mmio.read(baddr, self.mem.get))
        elif op == -1:
            self.active_blocks = ["mmio", "decoder"]
            baddr = ((self.regs[rs1] + imm10) << 2) & 0xFFFFFFFF
            self.mmio.write(baddr, self.regs[rd], self._write_word)
        elif op == 1:
            off7, f_b = trits_to_int(tr20[3:10]), trits_to_int(tr20[0:3])
            if (self.regs[rs1] == self.regs[rd] if f_b == 0 else self.regs[rs1] != self.regs[rd]): next_pc = self.pc + off7
        elif op == 2:
            off7, f_b = trits_to_int(tr20[3:10]), trits_to_int(tr20[0:3])
            if (self.regs[rs1] < self.regs[rd] if f_b == -1 else self.regs[rs1] >= self.regs[rd]): next_pc = self.pc + off7
        elif op == 3:
            off_n, off_p = trits_to_int(tr20[5:10]), trits_to_int(tr20[0:5])
            if self.regs[rs1] < 0: next_pc = self.pc + off_n
            elif self.regs[rs1] > 0: next_pc = self.pc + off_p
        elif op in (4, 5):
            p_val, off7 = trits_to_int(tr20[7:10]), trits_to_int(tr20[0:7])
            b_idx = 9 if p_val == -1 else (11 if p_val == 0 else 13)
            addr = self.regs[b_idx] + self.regs[b_idx + 1]
            if op == 4: self._set_reg(rd, trits_to_int(unpack_word_to_trits(self._read_word(addr))[:18]))
            else: self._write_word(addr, pack_word_from_trits(int_to_trits(self.regs[rd], 20)))
            self.regs[b_idx + 1] += off7
        elif op == 13:
            self.halted = True; return
        self.pc, self.slot = next_pc, 0

    def step(self) -> bool:
        if self.halted: return False
        tr20 = unpack_word_to_trits(self._read_word(self.pc))
        top = tr20[19]
        self.active_blocks = ["mem", "decoder", "alu"]

        if top == 2:
            self._exec_trv20full(tr20); return not self.halted

        exec_fn = self._exec_setun9 if top == 1 else self._exec_trv20c9
        t9_mode = tr20[9]

        if t9_mode == 2 and self.slot == 0:
            npc, nsl, jumped = exec_fn(tr20[10:19], 0, self.pc + 1, 0)
            if not jumped:
                npc, nsl, _ = exec_fn(tr20[0:9], 1, self.pc + 1, 0)
            self.pc, self.slot = npc, nsl
            return not self.halted

        sl = tr20[10:19] if self.slot == 0 else tr20[0:9]
        next_pc = self.pc + (1 if self.slot == 1 else 0)
        next_slot = 1 if self.slot == 0 else 0
        npc, nsl, _ = exec_fn(sl, self.slot, next_pc, next_slot)
        if t9_mode == 0 and nsl == 1 and self.omega == 1:
            npc, nsl = self.pc + 1, 0
        self.pc, self.slot = npc, nsl
        return not self.halted
