import sys
from collections import deque

class MmioController:
    """Контроллер периферии AXI4-Lite (UARTLite 0x04060000, GPIO 0x00010000)."""
    def __init__(self, rx_seed: str = "", interactive: bool = False, on_tx=None, on_led=None):
        self.rx_fifo = deque(ord(c) for c in rx_seed)
        self.interactive = interactive
        self.on_tx = on_tx
        self.on_led = on_led
        self.leds = 0
        self.tx_log = ""

    def read(self, byte_addr: int, mem_get):
        if byte_addr == 0x04060000:  # UART RX_FIFO
            return self.rx_fifo.popleft() if self.rx_fifo else 0
        if byte_addr == 0x04060008:  # UART STAT_REG (bit 0 = RX_VALID)
            if not self.rx_fifo and self.interactive:
                try:
                    line = input()
                    for ch in line + "\r":
                        self.rx_fifo.append(ord(ch))
                except EOFError:
                    self.interactive = False
            return 1 if self.rx_fifo else 0
        return mem_get(byte_addr >> 2, 0)

    def write(self, byte_addr: int, val: int, mem_set):
        if byte_addr == 0x04060004:  # UART TX_FIFO
            ch = chr(val & 0xFF)
            self.tx_log += ch
            if self.on_tx:
                self.on_tx(ch)
            else:
                sys.stdout.write(ch)
                sys.stdout.flush()
        elif byte_addr == 0x00010000:  # GPIO LED1..LED5
            self.leds = val & 0x1F
            if self.on_led:
                self.on_led(self.leds)
        else:
            mem_set(byte_addr >> 2, val & 0xFFFFFFFF)
