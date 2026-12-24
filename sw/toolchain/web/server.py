from ..core.ternary import word_to_nonary, int_to_nonary
import glob, json, os, subprocess, webbrowser
from http.server import HTTPServer, SimpleHTTPRequestHandler
from pycparser import c_parser
import base64
import base64
from ..cc.codegen import CodeGen
from ..ld.objasm import assemble_object
from ..ld.linker import link_objects
from ..ld.objfmt import unpack_trv, parse_intel_hex, save_object
from ..emu.cpu import Trv20Cpu
from ..emu.mmio import MmioController
from ..ld.objasm import assemble_object
from ..ld.linker import link_objects
from ..ld.objfmt import unpack_trv, parse_intel_hex
from ..asm.assembler import assemble
from ..asm.disassembler import disasm_word
from ..sdb.sim_target import SimTarget
from ..sdb.fpga_target import FpgaUartTarget

PORT = 8020
STATIC_DIR = os.path.join(os.path.dirname(__file__), "static")
INC_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../include"))
DEFAULT_ASM = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../firmware/monitor.asm"))
DEFAULT_C = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../firmware/hello_c.c"))

class IdeSession:
    def __init__(self):
        self.targets = {"sim": SimTarget(), "fpga": FpgaUartTarget()}
        self.active_key = "sim"
        self.listing: list[dict] = []
        self.c_lines: list[str] = []
        self.pc_to_cline: dict[int, int] = {}

    @property
    def target(self):
        return self.targets[self.active_key]

session = IdeSession()

def build_snapshot() -> dict:
    snap = session.target.get_state_dict()
    mem_map = session.target.cpu.mem if hasattr(session.target, "cpu") else session.target.cached_mem
    snap["target_key"] = session.active_key
    snap["pc_nonary"] = int_to_nonary(snap.get("pc", 0)).rjust(4, "0")
    fmt_lst = []
    for row in session.listing:
        r = dict(row)
        if r.get("addr") is not None and r["addr"] in mem_map:
            a9 = int_to_nonary(r["addr"]).rjust(4, "0")
            w9 = word_to_nonary(mem_map[r["addr"]])
            r["prefix"] = f"[{a9}.{r.get('slot', 0)}] {w9}"
        fmt_lst.append(r)
    snap["listing"] = fmt_lst
    snap["c_lines"] = session.c_lines
    snap["cur_c_line"] = session.pc_to_cline.get(snap.get("pc", -1))
    snap["mem_dump"] = [
        {"addr": a, "addr_non": int_to_nonary(a).rjust(4, "0"), "nonary": word_to_nonary(mem_map[a]), "disasm": disasm_word(mem_map[a])}
        for a in sorted(mem_map.keys())[:128]
    ]
    return snap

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
        with open(os.path.join(STATIC_DIR, rel_path), "rb") as f: content = f.read()
        self.send_response(200); self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(content))); self.end_headers(); self.wfile.write(content)

    def do_GET(self):
        if self.path == "/": self._serve_static("index.html", "text/html; charset=utf-8")
        elif self.path == "/style.css": self._serve_static("style.css", "text/css; charset=utf-8")
        elif self.path == "/app.js": self._serve_static("app.js", "application/javascript; charset=utf-8")
        elif self.path == "/api/default_src":
            src = open(DEFAULT_ASM, encoding="utf-8").read() if os.path.exists(DEFAULT_ASM) else ""
            c_src = open(DEFAULT_C, encoding="utf-8").read() if os.path.exists(DEFAULT_C) else ""
            self._send_json({"src": src, "c_src": c_src})
        elif self.path == "/api/ports":
            ports = sorted(glob.glob("/dev/ttyUSB*") + glob.glob("/dev/ttyACM*"))
            self._send_json({"ports": ports, "active_port": session.targets["fpga"].port})
        elif self.path == "/api/state":
            self._send_json(build_snapshot())

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        payload = json.loads(self.rfile.read(length).decode("utf-8")) if length else {}

        if self.path == "/api/target":
            if payload.get("port"): session.targets["fpga"].set_port(payload["port"])
            if payload.get("target") in session.targets: session.active_key = payload["target"]
            self._send_json(build_snapshot())

        elif self.path == "/api/load_c":
            c_src = payload.get("c_src", "")
            session.c_lines = c_src.splitlines()
            try:
                proc = subprocess.run(["gcc", "-E", "-nostdinc", f"-I{INC_DIR}", "-"], input=c_src, capture_output=True, text=True, check=True)
                ast = c_parser.CParser().parse(proc.stdout, filename="main.c")
                asm_text = CodeGen().compile_ast(ast)
            except Exception as e:
                return self._send_json({"status": "error", "error": f"Ошибка C99: {e}"}, 400)
            mem, listing, err = assemble(asm_text.splitlines())
            if err:
                return self._send_json({"status": "error", "error": err, "asm_src": asm_text, "listing": listing}, 400)
            session.listing = listing
            session.pc_to_cline = {r["addr"]: r["c_line"] for r in listing if r.get("addr") is not None and r.get("c_line")}
            session.target.load_image(mem)
            snap = build_snapshot(); snap["asm_src"] = asm_text
            self._send_json(snap)

        elif self.path == "/api/load":
            mem, listing, err = assemble(payload.get("src", "").splitlines())
            if err: return self._send_json({"status": "error", "error": err, "listing": listing}, 400)
            session.listing = listing; session.pc_to_cline = {}
            session.target.load_image(mem)
            self._send_json(build_snapshot())

        elif self.path == "/api/reset":
            session.target.reset(); self._send_json(build_snapshot())

        elif self.path == "/api/toggle_bp":
            session.target.toggle_breakpoint(int(payload["addr"]), int(payload["slot"]))
            self._send_json(build_snapshot())

        elif self.path == "/api/step":
            mode = payload.get("mode", "asm")
            n = int(payload.get("steps", 1))
            if mode == "c" and n == 1 and session.pc_to_cline:
                for _ in range(n):
                    st0 = session.target.get_state_dict()
                    start_cl = session.pc_to_cline.get(st0.get("pc", -1))
                    for _ in range(2000):
                        session.target.step(1)
                        st1 = session.target.get_state_dict()
                        if st1.get("halted") or st1.get("hit_bp"): break
                        cur_cl = session.pc_to_cline.get(st1.get("pc", -1))
                        if cur_cl is not None and cur_cl != start_cl: break
            else:
                session.target.step(n)
            self._send_json(build_snapshot())

        elif self.path == "/api/uart_rx":
            session.target.send_uart_rx(payload.get("text", "")); self._send_json(build_snapshot())

def run_server():
    HTTPServer.allow_reuse_address = True
    srv = HTTPServer(("127.0.0.1", PORT), IdeHandler)
    print(f"=== TRV20 Web IDE (C99 + ASM + Hardware) запущена: http://localhost:{PORT} ===")
    webbrowser.open(f"http://localhost:{PORT}")
    srv.serve_forever()

if __name__ == "__main__":
    run_server()
