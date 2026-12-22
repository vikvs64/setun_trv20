#!/usr/bin/env bash
## @file read_rtl_batch2.sh
## @brief Выгрузка файлов trv20_logic_shifter.v и trv20_regfile.v для анализа.

{
  echo "=== FILE: hw/rtl/lib/trv20_logic_shifter.v ==="
  cat hw/rtl/lib/trv20_logic_shifter.v
  echo -e "\n=== FILE: hw/rtl/lib/trv20_regfile.v ==="
  cat hw/rtl/lib/trv20_regfile.v
} > response.txt
