#!/usr/bin/env bash
## @file read_rtl_batch3.sh
## @brief Выгрузка файлов trv20_alu.v и trv20_tbus_adapter.v для анализа.

{
  echo "=== FILE: hw/rtl/trv20_alu.v ==="
  cat hw/rtl/trv20_alu.v
  echo -e "\n=== FILE: hw/rtl/trv20_tbus_adapter.v ==="
  cat hw/rtl/trv20_tbus_adapter.v
} > response.txt
