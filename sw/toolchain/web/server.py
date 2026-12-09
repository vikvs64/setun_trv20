import json, os, webbrowser
from http.server import HTTPServer, SimpleHTTPRequestHandler
from ..core.ternary import int_to_trits, trits_to_int, pack_word_from_trits, unpack_word_to_trits, format_trits20
from ..core.isa import REG_ABI
from ..asm.assembler import assemble
from ..asm.disassembler import disasm_word
from ..emu.cpu import Trv20Cpu
from ..emu.mmio import MmioController

PORT = 8020
STATIC_DIR = os.path.join(os.path.dirname(__file__), "static")
DEFAULT_ASM = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../firmware/monitor.asm"))

class IdeState:
    def __init__(self):
        self.cpu: Trv20Cpu | None = None
        self.mem_image: dict[int, int] = {}
        self.listing: list[dict] = []
        self.breakpoints: set[tuple[int, int]] = set()
        self.hit_bp: bool = False

state = IdeState()

def build_cpu(mem: dict[int, int]) -> Trv20Cpu:
    mmio = MmioController(interactive=False)
    return Trv20Cpu(mem, mmio=mmio)

def get_snapshot() -> dict:
    c = state.cpu
    if not c:
        return {"status": "unloaded"}
    s_word = pack_word_from_trits(int_to_trits(c.s, 20))
    regs_list = []
    for i, (rname, alias) in enumerate(REG_ABI):
        w = c.s_base if i == 4 else pack_word_from_trits(int_to_trits(c.regs[i], 20))
        regs_list.append({"idx": i, "name": rname, "alias": alias, "val": c.regs[i], "hex": f"0x{w:08X}"})

    max_addr = max(128, (max(c.mem.keys()) + 8) if c.mem else 128)
    return {
        "status": "ok",
        "halted": c.halted,
        "hit_bp": state.hit_bp,
        "breakpoints": [f"{a}:{sl}" for a, sl in sorted(state.breakpoints)],
        "pc": c.pc,
        "slot": c.slot,
        "s": c.s,
        "s_hex": f"0x{s_word:08X}",
        "s_trits": format_trits20(s_word),
        "omega": "-" if c.omega == 0 else ("0" if c.omega == 1 else "+"),
        "leds": c.mmio.leds,
        "call_stack": list(c.call_stack),
        "uart_tx": c.mmio.tx_log,
        "active_blocks": c.active_blocks,
        "listing": state.listing,
        "mem_dump": [{"addr": a, "hex": f"0x{c.mem[a]:08X}", "disasm": disasm_word(c.mem[a])}
                     for a in sorted(c.mem.keys())[:128]],
        "mem_words": [{"addr": a, "hex": f"0x{c.mem.get(a, 0x79797979):08X}",
                       "trits": format_trits20(c.mem.get(a, 0x79797979)),
                       "val": trits_to_int(unpack_word_to_trits(c.mem.get(a, 0x79797979))[:18]),
                       "used": a in c.mem}
                      for a in range(max_addr)],
        "regs": regs_list
    }

class IdeHandler(SimpleHTTPRequestHandler):
    def log_message(self, format, *args): pass

    def _send_json(self, data: dict, code: int = 200):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _serve_static(self, rel_path: str, mime: str):
        full_path = os.path.join(STATIC_DIR, rel_path)
        with open(full_path, "rb") as f:
            content = f.read()
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def do_GET(self):
        if self.path == "/":
            self._serve_static("index.html", "text/html; charset=utf-8")
        elif self.path == "/style.css":
            self._serve_static("style.css", "text/css; charset=utf-8")
        elif self.path == "/app.js":
            self._serve_static("app.js", "application/javascript; charset=utf-8")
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
            state.breakpoints.clear()
            state.hit_bp = False
            state.cpu = build_cpu(mem)
            self._send_json(get_snapshot())

        elif self.path == "/api/reset":
            state.hit_bp = False
            if state.mem_image:
                state.cpu = build_cpu(state.mem_image)
            self._send_json(get_snapshot())

        elif self.path == "/api/toggle_bp":
            a, sl = int(payload["addr"]), int(payload["slot"])
            key = (a, sl)
            if key in state.breakpoints: state.breakpoints.remove(key)
            else: state.breakpoints.add(key)
            self._send_json(get_snapshot())

        elif self.path == "/api/step":
            steps = int(payload.get("steps", 1))
            state.hit_bp = False
            if state.cpu:
                for i in range(steps):
                    if i > 0 and (state.cpu.pc, state.cpu.slot) in state.breakpoints:
                        state.hit_bp = True
                        break
                    if not state.cpu.step():
                        break
                    if steps > 1 and (state.cpu.pc, state.cpu.slot) in state.breakpoints:
                        state.hit_bp = True
                        break
            self._send_json(get_snapshot())

        elif self.path == "/api/uart_rx":
            text = payload.get("text", "")
            if state.cpu:
                for ch in text:
                    state.cpu.mmio.rx_fifo.append(ord(ch))
            self._send_json(get_snapshot())

def run_server():
    HTTPServer.allow_reuse_address = True
    srv = HTTPServer(("127.0.0.1", PORT), IdeHandler)
    print(f"=== TRV20 Toolchain Web IDE запущена: http://localhost:{PORT} ===")
    webbrowser.open(f"http://localhost:{PORT}")
    srv.serve_forever()
