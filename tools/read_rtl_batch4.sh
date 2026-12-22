#!/usr/bin/env bash
## @file read_rtl_batch4.sh
## @brief Выгрузка файлов uart_axis_bridge.v и trv20_cdu.v для анализа.

{
  echo "=== FILE: hw/rtl/uart_axis_bridge.v ==="
  cat hw/rtl/uart_axis_bridge.v
  echo -e "\n=== FILE: hw/rtl/trv20_cdu.v ==="
  cat hw/rtl/trv20_cdu.v
} > response.txt
