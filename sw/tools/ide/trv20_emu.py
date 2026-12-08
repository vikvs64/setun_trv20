#!/usr/bin/env python3
import sys, argparse
from collections import deque
from trv20_asm import assemble, int_to_trits, pack_word_from_trits

BIAS5 = 121
POW3 = [3**i for i in range(20)]

def unpack_word_to_trits(word):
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

def trits_to_int(trits):
    return sum((t - 1) * POW3[i] for i, t in enumerate(trits))

class Trv20Emulator:
    def __init__(self, mem_init, rx_seed="", interactive=True, trace=False):
        self.mem = dict(mem_init)
        self.s = 0          # 18-тритный сумматор S
        self.r = 0          # регистр множителя R
        self.f = 0          # 5-тритный индексный регистр F
        self.s_base = 0     # базовый адрес сегмента (байтовый)
        self.call_stack = []     # адрес возврата CALL/RET
        self.pc = 0
        self.slot = 0
        self.omega = 1      # 0='-', 1='0', 2='+'
        self.rx_fifo = deque(ord(c) for c in rx_seed)
        self.interactive = interactive
        self.trace = trace
        self.leds = 0
        self.halted = False

    def update_omega(self, val):
        self.omega = 2 if val > 0 else (0 if val < 0 else 1)

    def mmio_read(self, byte_addr):
        # UARTLite: 0x0406_0000 (+0 RX, +8 STAT)
        if byte_addr == 0x04060000:
            return self.rx_fifo.popleft() if self.rx_fifo else 0
        if byte_addr == 0x04060008:
            if not self.rx_fifo and self.interactive:
                try:
                    line = input()
                    for ch in line + "\r":
                        self.rx_fifo.append(ord(ch))
                except EOFError:
                    self.interactive = False
            return 1 if self.rx_fifo else 0
        return self.mem.get(byte_addr >> 2, 0)

    def mmio_write(self, byte_addr, val):
        if byte_addr == 0x04060004: # UART TX_FIFO
            sys.stdout.write(chr(val & 0xFF))
            sys.stdout.flush()
        elif byte_addr == 0x00010000: # GPIO LED1..LED5
            self.leds = val & 0x1F
            print(f"\n[HW LED] {self.leds:05b} (0x{self.leds:02X})")
        else:
            self.mem[byte_addr >> 2] = val & 0xFFFFFFFF

    def step(self):
        raw_inst = self.mem.get(self.pc, 0x79797979)
        tr20 = unpack_word_to_trits(raw_inst)
        slot_tr = tr20[10:20] if self.slot == 0 else tr20[0:10]

        mod_t = slot_tr[0]
        op = trits_to_int(slot_tr[1:4])
        addr_a = trits_to_int(slot_tr[4:9])

        mod_val = 1 if mod_t == 2 else (-1 if mod_t == 0 else 0)
        eff_word_offset = addr_a + mod_val * self.f
        byte_addr = (self.s_base + eff_word_offset * 4) & 0xFFFFFFFF
        word_addr = byte_addr >> 2

        if self.trace:
            print(f"PC={self.pc:03d}.{self.slot} op={op:+03d} A={addr_a:+03d} F={self.f} -> S={self.s}")

        next_pc = self.pc
        next_slot = 1 if self.slot == 0 else 0
        if self.slot == 1:
            next_pc += 1

        if op == 0:     # NOP
            pass
        elif op == -13: # LD
            self.s = trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18])
            self.update_omega(self.s)
        elif op == -12: # LDF
            self.f = trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:5])
        elif op == -9:  # ST
            self.mem[word_addr] = pack_word_from_trits(int_to_trits(self.s, 20))
        elif op == -7:  # MIN (потритовый минимум / маска)
            ta = int_to_trits(self.s, 18)
            tb = unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18]
            self.s = trits_to_int([min(a, b) for a, b in zip(ta, tb)])
            self.update_omega(self.s)
        elif op == -4:  # ADD
            self.s += trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18])
            self.update_omega(self.s)
        elif op == -3:  # SUB
            self.s -= trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18])
            self.update_omega(self.s)
        elif op == 1:   # SHL (двоичный сдвиг для работы с HEX/UART в мониторе)
            sh = trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18])
            self.s = (self.s << sh) & 0xFFFFFFFF
            self.update_omega(self.s)
        elif op == 2:   # SHR
            sh = trits_to_int(unpack_word_to_trits(self.mem.get(word_addr, 0x79797979))[:18])
            self.s = (self.s & 0xFFFFFFFF) >> sh
            self.update_omega(self.s)
        elif op == 4:   # IN (прямое чтение 32-битного регистра MMIO)
            self.s = self.mmio_read(byte_addr)
            self.update_omega(self.s)
        elif op == 5:   # OUT (прямая запись 32-битного регистра MMIO)
            self.mmio_write(byte_addr, self.s)
        elif op == 6:   # CALL (аппаратный стек возвратов)
            ret_pc = (self.pc + 1) if self.slot == 1 else self.pc
            self.call_stack.append(ret_pc)
            next_pc, next_slot = word_addr, 0
        elif op == 7:   # RET
            next_pc = self.call_stack.pop() if self.call_stack else 0
            next_slot = 0
        elif op == 8:   # SBASE (прямая склейка 4 трайтов из S в байтовый адрес)
            self.s_base = self.mem.get(word_addr, 0)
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

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="TRV20 / Setun Software Emulator")
    ap.add_argument("src", help="Исходный .asm файл")
    ap.add_argument("--input", default="", help="Строка команд для UART (неинтерактивный прогон)")
    ap.add_argument("--steps", type=int, default=50000, help="Лимит тактов")
    ap.add_argument("--trace", action="store_true", help="Трассировка инструкций")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as f:
        mem, _, err = assemble(f.readlines())
    if err:
        print(err, file=sys.stderr)
        sys.exit(1)

    emu = Trv20Emulator(mem, rx_seed=args.input, interactive=(args.input == ""), trace=args.trace)
    for _ in range(args.steps):
        if not emu.step():
            break
    print(f"\n[EMU STOP] S={emu.s} (0x{pack_word_from_trits(int_to_trits(emu.s, 20)):08X})")

