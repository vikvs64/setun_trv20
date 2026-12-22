#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
set -e

python3 - << 'PYEOF'
from pathlib import Path
p = Path("sw/toolchain/web/server.py")
txt = p.read_text(encoding="utf-8")
if '__name__ == "__main__"' not in txt:
    txt = txt.rstrip() + '\n\nif __name__ == "__main__":\n    run_server()\n'
    p.write_text(txt, encoding="utf-8")

mk = Path("Makefile")
mtxt = mk.read_text(encoding="utf-8")
if "\nweb:" not in mtxt:
    mtxt = mtxt.rstrip() + "\n\nweb:\n\tpython3 -m sw.toolchain.web.server\n"
    mk.write_text(mtxt, encoding="utf-8")
PYEOF

python3 -m sw.toolchain.web.server
