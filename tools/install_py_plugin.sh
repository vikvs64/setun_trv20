#!/usr/bin/env bash
## @file install_py_plugin.sh
## @brief Локальная установка doxypypy в tools/doxygen_plugins/py_libs и создание обёртки.

TARGET_DIR="tools/doxygen_plugins/py_libs"
mkdir -p "$TARGET_DIR"

python3 -m pip install --upgrade --target="$TARGET_DIR" doxypypy > response.txt 2>&1

cat << 'WRAP' > tools/doxygen_plugins/py_filter.sh
#!/usr/bin/env bash
## @file py_filter.sh
## @brief Фильтр Doxygen для Python-файлов через локальный doxypypy.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHONPATH="$SCRIPT_DIR/py_libs" python3 -m doxypypy.doxypypy -a -c "$1"
WRAP

chmod +x tools/doxygen_plugins/py_filter.sh
