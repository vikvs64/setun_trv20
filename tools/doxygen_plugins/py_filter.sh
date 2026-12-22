#!/usr/bin/env bash
## @file py_filter.sh
## @brief Фильтр Doxygen для Python-файлов через локальный doxypypy.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHONPATH="$SCRIPT_DIR/py_libs" python3 -m doxypypy.doxypypy -a -c "$1"
