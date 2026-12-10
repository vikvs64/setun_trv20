import glob, json, os, webbrowser
from http.server import HTTPServer, SimpleHTTPRequestHandler
from ..asm.assembler import assemble
from ..asm.disassembler import disasm_word
from ..sdb.sim_target import SimTarget
from ..sdb.fpga_target import FpgaUartTarget

PORT = 8020
STATIC_DIR = os.path.join(os.path.dirname(__file__), "static")
DEFAULT_ASM = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../firmware/monitor.asm"))

class IdeSession:
    def __init__(self):
        self.targets = {
            "sim": SimTarget(),
            "fpga": FpgaUartTarget()
        }
        self.active_key = "sim"
        self.listing: list[dict] = []

    @property
    def target(self):
        return self.targets[self.active_key]

session = IdeSession()

def build_snapshot() -> dict:
    snap = session.target.get_state_dict()
    mem_map = session.target.cpu.mem if hasattr(session.target, "cpu") else session.target.cached_mem
    snap["target_key"] = session.active_key
    snap["listing"] = session.listing
    snap["mem_dump"] = [
        {"addr": a, "hex": f"0x{mem_map[a]:08X}", "disasm": disasm_word(mem_map[a])}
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
        elif self.path == "/api/ports":
            ports = sorted(glob.glob("/dev/ttyUSB*") + glob.glob("/dev/ttyACM*"))
            self._send_json({"ports": ports, "active_port": session.targets["fpga"].port})
        elif self.path == "/api/state":
            self._send_json(build_snapshot())

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        payload = json.loads(self.rfile.read(length).decode("utf-8")) if length else {}

        if self.path == "/api/target":
            key = payload.get("target", "sim")
            if "port" in payload and payload["port"]:
                session.targets["fpga"].set_port(payload["port"])
            if key in session.targets:
                session.active_key = key
            self._send_json(build_snapshot())

        elif self.path == "/api/load":
            mem, listing, err = assemble(payload.get("src", "").splitlines())
            if err:
                return self._send_json({"status": "error", "error": err, "listing": listing}, 400)
            session.listing = listing
            session.target.load_image(mem)
            self._send_json(build_snapshot())

        elif self.path == "/api/reset":
            session.target.reset()
            self._send_json(build_snapshot())

        elif self.path == "/api/toggle_bp":
            session.target.toggle_breakpoint(int(payload["addr"]), int(payload["slot"]))
            self._send_json(build_snapshot())

        elif self.path == "/api/step":
            session.target.step(int(payload.get("steps", 1)))
            self._send_json(build_snapshot())

        elif self.path == "/api/uart_rx":
            session.target.send_uart_rx(payload.get("text", ""))
            self._send_json(build_snapshot())

def run_server():
    HTTPServer.allow_reuse_address = True
    srv = HTTPServer(("127.0.0.1", PORT), IdeHandler)
    print(f"=== TRV20 Web IDE (sdb backend) запущена: http://localhost:{PORT} ===")
    webbrowser.open(f"http://localhost:{PORT}")
    srv.serve_forever()
