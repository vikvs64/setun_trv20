#!/usr/bin/env python3
import json, os, webbrowser
from http.server import HTTPServer, SimpleHTTPRequestHandler
from trv20_asm import assemble, int_to_trits, pack_word_from_trits
from trv20_emu import Trv20Emulator, unpack_word_to_trits, trits_to_int
from trv20_asm import SETUN_OPS

REV_SETUN_OPS = {v: k for k, v in SETUN_OPS.items() if k != "HALT"}

def disasm_word(word):
    tr20 = unpack_word_to_trits(word)
    slots = []
    for sl in (tr20[10:20], tr20[0:10]):
        if sl[9] != 1:
            slots.append("TRV20_OP")
            continue
        mod = "+F" if sl[0] == 2 else ("-F" if sl[0] == 0 else "")
        op = trits_to_int(sl[1:4])
        addr = trits_to_int(sl[4:9])
        mnem = REV_SETUN_OPS.get(op, f"OP({op})")
        if op == 13 and addr == 0 and mod == "":
            slots.append("HALT")
        elif op in (0, 7, 8, 9):
            slots.append(mnem)
        else:
            slots.append(f"{mnem} {addr}" + (f", {mod}" if mod else ""))
    val18 = trits_to_int(tr20[:18])
    return f"{slots[0]:<14} | {slots[1]:<14}  [val={val18}]"


PORT = 8020
UI_FILE = os.path.join(os.path.dirname(__file__), "ide_ui.html")
DEFAULT_ASM = os.path.join(os.path.dirname(__file__), "../../firmware/monitor.asm")

REG_NAMES = [
    ("t0", "0 (zero)"), ("t1", "S (acc)"), ("t2", "R (mul)"), ("t3", "F (idx)"),
    ("t4", "S_BASE"), ("t5", "S_LINK"), ("t6", "ra"), ("t7", "sp"),
    ("t8", "gp"), ("t9", "B-"), ("t10", "I-"), ("t11", "B0"),
    ("t12", "I0"), ("t13", "B+"), ("t14", "I+"), ("t15", "a3"),
    ("t16", "a4"), ("t17", "a5"), ("t18", "a6"), ("t19", "a7"),
    ("t20", "s0"), ("t21", "s1"), ("t22", "s2"), ("t23", "s3"),
    ("t24", "s4"), ("t25", "s5"), ("t26", "s6")
]

class IdeState:
    def __init__(self):
        self.emu = None
        self.mem_image = {}
        self.listing = []
        self.uart_tx_log = ""
        self.last_op = "IDLE"
        self.active_blocks = []

state = IdeState()

def format_trits20(word):
    t = unpack_word_to_trits(word)
    chars = ["-" if x == 0 else ("0" if x == 1 else "+") for x in reversed(t)]
    s = "".join(chars)
    return f"{s[0:5]}_{s[5:10]}_{s[10:15]}_{s[15:20]}"

def get_snapshot():
    e = state.emu
    if not e:
        return {"status": "unloaded"}
    s_word = pack_word_from_trits(int_to_trits(e.s, 20))
    raw_vals = [0] * 27
    raw_vals[1] = e.s
    raw_vals[2] = e.r
    raw_vals[3] = e.f
    raw_vals[4] = e.s_base
    raw_vals[5] = e.call_stack[-1] if e.call_stack else 0
    regs_list = []
    for i, (rname, alias) in enumerate(REG_NAMES):
        w = e.s_base if i == 4 else pack_word_from_trits(int_to_trits(raw_vals[i], 20))
        regs_list.append({"idx": i, "name": rname, "alias": alias, "val": raw_vals[i], "hex": f"0x{w:08X}"})

    return {
        "status": "ok",
        "halted": e.halted,
        "pc": e.pc,
        "slot": e.slot,
        "s": e.s,
        "s_hex": f"0x{s_word:08X}",
        "s_trits": format_trits20(s_word),
        "f": e.f,
        "s_base": f"0x{e.s_base:08X}",
        "omega": "-" if e.omega == 0 else ("0" if e.omega == 1 else "+"),
        "leds": e.leds,
        "call_stack": list(e.call_stack),
        "uart_tx": state.uart_tx_log,
        "active_blocks": state.active_blocks,
        "listing": state.listing,
        "mem_dump": [{"addr": a, "hex": f"0x{e.mem[a]:08X}", "disasm": disasm_word(e.mem[a])}
                     for a in sorted(e.mem.keys())[:128]],
        "mem_words": [{"addr": a, "hex": f"0x{e.mem.get(a, 0x79797979):08X}",
                       "trits": format_trits20(e.mem.get(a, 0x79797979)),
                       "val": trits_to_int(unpack_word_to_trits(e.mem.get(a, 0x79797979))[:18]),
                       "used": a in e.mem}
                      for a in range(max(128, (max(e.mem.keys()) + 8) if e.mem else 128))],
        "regs": regs_list
    }

class IdeHandler(SimpleHTTPRequestHandler):
    def log_message(self, format, *args): pass

    def _send_json(self, data, code=200):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/":
            with open(UI_FILE, "rb") as f:
                html = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            self.wfile.write(html)
        elif self.path == "/api/default_src":
            src = open(DEFAULT_ASM, encoding="utf-8").read() if os.path.exists(DEFAULT_ASM) else ""
            self._send_json({"src": src})
        elif self.path == "/api/state":
            self._send_json(get_snapshot())

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        payload = json.loads(self.rfile.read(length).decode("utf-8")) if length else {}

        if self.path == "/api/load":
            mem, listing, err = assemble(payload.get("src", "").splitlines())
            if err:
                return self._send_json({"status": "error", "error": err, "listing": listing}, 400)
            state.mem_image = dict(mem)
            state.listing = listing
            state.uart_tx_log = ""
            state.emu = Trv20Emulator(dict(mem), interactive=False)
            # Перехват вывода UART TX в буфер Web-IDE
            def web_mmio_write(addr, val):
                if addr == 0x04060004:
                    state.uart_tx_log += chr(val & 0xFF)
                    state.active_blocks = ["mmio", "uart"]
                elif addr == 0x00010000:
                    state.emu.leds = val & 0x1F
                    state.active_blocks = ["mmio", "gpio"]
                else:
                    state.emu.mem[addr >> 2] = val & 0xFFFFFFFF
                    state.active_blocks = ["mem", "agu"]
            state.emu.mmio_write = web_mmio_write
            state.active_blocks = ["mem"]
            self._send_json(get_snapshot())

        elif self.path == "/api/reset":
            if state.mem_image:
                state.uart_tx_log = ""
                state.emu = Trv20Emulator(dict(state.mem_image), interactive=False)
                def web_mmio_write(addr, val):
                    if addr == 0x04060004:
                        state.uart_tx_log += chr(val & 0xFF)
                        state.active_blocks = ["mmio", "uart"]
                    elif addr == 0x00010000:
                        state.emu.leds = val & 0x1F
                        state.active_blocks = ["mmio", "gpio"]
                    else:
                        state.emu.mem[addr >> 2] = val & 0xFFFFFFFF
                        state.active_blocks = ["mem", "agu"]
                state.emu.mmio_write = web_mmio_write
                state.active_blocks = ["mem"]
            self._send_json(get_snapshot())

        elif self.path == "/api/step":
            steps = int(payload.get("steps", 1))
            if state.emu:
                for _ in range(steps):
                    state.active_blocks = ["mem", "decoder", "alu", "agu"]
                    if not state.emu.step():
                        break
            self._send_json(get_snapshot())

        elif self.path == "/api/uart_rx":
            text = payload.get("text", "")
            if state.emu:
                for ch in text:
                    state.emu.rx_fifo.append(ord(ch))
            self._send_json(get_snapshot())

if __name__ == "__main__":
    print(f"=== TRV20 Web IDE запущена: http://localhost:{PORT} ===")
    HTTPServer.allow_reuse_address = True
    srv = HTTPServer(("127.0.0.1", PORT), IdeHandler)
    webbrowser.open(f"http://localhost:{PORT}")
    srv.serve_forever()

