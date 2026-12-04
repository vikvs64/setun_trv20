# -*- mode: tcl -*-
# Vivado Block Design generator for TRV20 SoC (Puzhi PZ-A7100-KFB)

create_bd_design "system"
# 1. Внешний сброс
create_bd_port -dir I -type rst sys_rst_n
set_property CONFIG.POLARITY ACTIVE_LOW [get_bd_ports sys_rst_n]

# 2. Clocking Wizard (дифференциальный вход 200 МГц -> выход 100 МГц)
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_0
set_property -dict [list \
    CONFIG.PRIM_SOURCE {Differential_clock_capable_pin} \
    CONFIG.PRIM_IN_FREQ {200.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {100.000} \
    CONFIG.RESET_TYPE {ACTIVE_LOW} \
    CONFIG.RESET_PORT {resetn} \
] [get_bd_cells clk_wiz_0]
make_bd_intf_pins_external [get_bd_intf_pins clk_wiz_0/CLK_IN1_D]
set_property name sys_clk [get_bd_intf_ports CLK_IN1_D_0]

# 3. Модуль сброса
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_clk_wiz_0_100M

# 4. Наше троичное ядро TRV20
create_bd_cell -type ip -vlnv xilinx.com:hls:trv20_core_hls:1.0 trv20_core_hls_0

# 5. JTAG-to-AXI Master (Аппаратный монитор с ПК по USB-JTAG)
create_bd_cell -type ip -vlnv xilinx.com:ip:jtag_axi:1.2 jtag_axi_0

# 6. AXI SmartConnect (2 мастера -> 4 слейва: BRAM, UART, GPIO, Control ядра)
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 smartconnect_0
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {4}] [get_bd_cells smartconnect_0]

# 7. Память BRAM 64 КБ
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 axi_bram_ctrl_0
set_property -dict [list CONFIG.SINGLE_PORT_BRAM {1}] [get_bd_cells axi_bram_ctrl_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:blk_mem_gen:8.4 blk_mem_gen_0
set_property -dict [list \
    CONFIG.Memory_Type {Single_Port_RAM} \
    CONFIG.Write_Width_A {32} \
    CONFIG.Write_Depth_A {16384} \
] [get_bd_cells blk_mem_gen_0]

# 8. UARTLite (115200 бод)
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0
set_property -dict [list CONFIG.C_BAUDRATE {115200}] [get_bd_cells axi_uartlite_0]
make_bd_intf_pins_external [get_bd_intf_pins axi_uartlite_0/UART]
set_property name uart_rtl [get_bd_intf_ports UART_0]

# 9. GPIO для 5 светодиодов (адрес 0x4000_0000)
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_0
set_property -dict [list CONFIG.C_GPIO_WIDTH {5} CONFIG.C_ALL_OUTPUTS {1}] [get_bd_cells axi_gpio_0]
create_bd_port -dir O -from 4 -to 0 led
connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_ports led]

# 10. Тактирование и сброс
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins clk_wiz_0/resetn]
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins rst_clk_wiz_0_100M/ext_reset_in]
connect_bd_net [get_bd_pins clk_wiz_0/locked] [get_bd_pins rst_clk_wiz_0_100M/dcm_locked]

set sys_clk [get_bd_pins clk_wiz_0/clk_out1]
set periph_rst [get_bd_pins rst_clk_wiz_0_100M/peripheral_aresetn]
set ic_rst [get_bd_pins rst_clk_wiz_0_100M/interconnect_aresetn]

foreach pin {rst_clk_wiz_0_100M/slowest_sync_clk trv20_core_hls_0/ap_clk jtag_axi_0/aclk smartconnect_0/aclk axi_bram_ctrl_0/s_axi_aclk axi_uartlite_0/s_axi_aclk axi_gpio_0/s_axi_aclk} {
    connect_bd_net $sys_clk [get_bd_pins $pin]
}
foreach pin {trv20_core_hls_0/ap_rst_n jtag_axi_0/aresetn axi_bram_ctrl_0/s_axi_aresetn axi_uartlite_0/s_axi_aresetn axi_gpio_0/s_axi_aresetn} {
    connect_bd_net $periph_rst [get_bd_pins $pin]
}
connect_bd_net $ic_rst [get_bd_pins smartconnect_0/aresetn]

# 11. Соединения AXI
connect_bd_intf_net [get_bd_intf_pins trv20_core_hls_0/m_axi_gmem] [get_bd_intf_pins smartconnect_0/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins jtag_axi_0/M_AXI] [get_bd_intf_pins smartconnect_0/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M00_AXI] [get_bd_intf_pins axi_bram_ctrl_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M01_AXI] [get_bd_intf_pins axi_uartlite_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M02_AXI] [get_bd_intf_pins axi_gpio_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M03_AXI] [get_bd_intf_pins trv20_core_hls_0/s_axi_control]
connect_bd_intf_net [get_bd_intf_pins axi_bram_ctrl_0/BRAM_PORTA] [get_bd_intf_pins blk_mem_gen_0/BRAM_PORTA]

# 12. Адресация: BRAM = 0x0000_0000 (64K), GPIO = 0x4000_0000, UART = 0x4060_0000, TRV20 Ctrl = 0x44A0_0000
assign_bd_address -target_address_space /trv20_core_hls_0/Data_m_axi_gmem [get_bd_addr_segs axi_bram_ctrl_0/S_AXI/Mem0] -force
set_property offset 0x00000000 [get_bd_addr_segs {trv20_core_hls_0/Data_m_axi_gmem/SEG_axi_bram_ctrl_0_Mem0}]
set_property range 64K [get_bd_addr_segs {trv20_core_hls_0/Data_m_axi_gmem/SEG_axi_bram_ctrl_0_Mem0}]

assign_bd_address
validate_bd_design
save_bd_design

