#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
echo "=== Проверка прошивки ПЛИС ==="
tail -n 10 response.txt 2>/dev/null || true

echo -e "\n=== Запуск Web-IDE на http://127.0.0.1:8765 (Ctrl+C для остановки) ==="
python3 -m sw.toolchain.web.server
