#!/usr/bin/env bash
SW_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PYTHONPATH="$SW_DIR" exec python3 -c "from toolchain.web.server import run_server; run_server()"
