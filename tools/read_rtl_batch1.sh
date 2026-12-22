#!/usr/bin/env bash
## @file read_rtl_batch1.sh
## @brief Выгрузка первых двух RTL-файлов библиотеки для анализа.

{
  echo "=== FILE: hw/rtl/lib/trv20_trit_fa.v ==="
  cat hw/rtl/lib/trv20_trit_fa.v
  echo -e "\n=== FILE: hw/rtl/lib/trv20_univ_adder.v ==="
  cat hw/rtl/lib/trv20_univ_adder.v
} > response.txt
