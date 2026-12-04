# -*- mode: tcl -*-
# Тест ядра TRV20 на плате PZ-A7100-KFB через JTAG-to-AXI (15 + 27 = 42)

if {[llength [get_hw_axis]] == 0} {
    open_hw_manager
    connect_hw_server -allow_non_jtag
    open_hw_target
    refresh_hw_device [lindex [get_hw_devices xc7a100t*] 0]
}

set axi [get_hw_axis hw_axi_1]

# 1. Запись данных в BRAM: mem[10] (+15 = 0x79797988), mem[11] (+27 = 0x79797994)
create_hw_axi_txn wr_d1 $axi -address 00000028 -data 79797988 -type write -force
create_hw_axi_txn wr_d2 $axi -address 0000002C -data 79797994 -type write -force

# 2. Запись программы Сетуни: mem[0] (S=mem[10]; S+=mem[11]), mem[1] (HALT)
create_hw_axi_txn wr_i0 $axi -address 00000000 -data 7B527D1C -type write -force
create_hw_axi_txn wr_i1 $axi -address 00000004 -data 79A07979 -type write -force

# 3. Настройка ядра (0x0002_0000) и запуск
create_hw_axi_txn cfg_mem_l $axi -address 00020010 -data 00000000 -type write -force
create_hw_axi_txn cfg_mem_h $axi -address 00020014 -data 00000000 -type write -force
create_hw_axi_txn cfg_pc    $axi -address 0002001C -data 00000000 -type write -force
create_hw_axi_txn cfg_steps $axi -address 00020024 -data 00000064 -type write -force
create_hw_axi_txn start_cpu $axi -address 00020000 -data 00000001 -type write -force

run_hw_axi wr_d1 wr_d2 wr_i0 wr_i1 cfg_mem_l cfg_mem_h cfg_pc cfg_steps start_cpu
after 100

# 4. Чтение статуса, регистра S и включение светодиодов LED1..LED5 (0x0001_0000)
create_hw_axi_txn rd_ctrl $axi -address 00020000 -type read -force
create_hw_axi_txn rd_s    $axi -address 0002002C -type read -force
create_hw_axi_txn wr_led  $axi -address 00010000 -data 0000001F -type write -force
run_hw_axi rd_ctrl rd_s wr_led

puts "=================================================================="
puts "Статус ядра (0x00020000, бит 1 = ap_done): [get_property DATA [get_hw_axi_txns rd_ctrl]]"
puts "Результат в регистре S (ожидается 797979a3 = 42): [get_property DATA [get_hw_axi_txns rd_s]]"
puts "=================================================================="

