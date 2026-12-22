#!/usr/bin/env bash
## @file setup_doxygen_check.sh
## @brief Создание структуры каталогов tools/doxygen_plugins и проверка зависимостей.

mkdir -p tools/doxygen_plugins

{
  echo "=== ПРОВЕРКА УТИЛИТ ДЛЯ PDF И ГРАФОВ ==="
  for cmd in dot pdflatex xelatex make; do
    if command -v "$cmd" >/dev/null 2>&1; then
      echo "$cmd: OK ($(command -v "$cmd"))"
    else
      echo "$cmd: ОТСУТСТВУЕТ"
    fi
  done

  echo -e "\n=== ПОИСК ПЛАГИНОВ В PYTHON (PIP) ==="
  python3 -m pip index versions doxyverilog 2>/dev/null || echo "doxyverilog: не найден в PyPI"
  python3 -m pip index versions doxygen-verilog 2>/dev/null || echo "doxygen-verilog: не найден в PyPI"
  python3 -m pip index versions doxypypy 2>/dev/null || echo "doxypypy: не найден в PyPI"
} > response.txt
