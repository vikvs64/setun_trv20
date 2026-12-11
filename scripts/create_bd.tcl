# -*- mode: tcl -*-
# Vivado Block Design generator for 3-Core TRV20 SoC (Puzhi PZ-A7100-KFB)

create_bd_design "system"

# 1. Внешний сброс и тактирование 200 -> 100 МГц
create_bd_port -dir I -type rst sys_rst_n
set_property CONFIG.POLARITY ACTIVE_LOW [get_bd_ports sys_rst_n]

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
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_clk_wiz_0_100M

# 2. Три независимых ядра: CPU + CDU (Троичный SmartConnect) + MCU
create_bd_cell -type ip -vlnv xilinx.com:hls:trv20_cpu_hls:1.0 trv20_cpu_hls_0
create_bd_cell -type ip -vlnv xilinx.com:hls:trv20_cdu_hls:1.0 trv20_cdu_hls_0
create_bd_cell -type module -reference trv20_mcu trv20_mcu_0
create_bd_cell -type module -reference tbus_axi_adapter tbus_axi_adapter_0

create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero_64
set_property -dict [list CONFIG.CONST_WIDTH {64} CONFIG.CONST_VAL {0}] [get_bd_cells const_zero_64]
connect_bd_net [get_bd_pins const_zero_64/dout] [get_bd_pins trv20_cpu_hls_0/tbus_axi]

# 3. Связи CDU <-> tbus_axi_adapter <-> MCU & CPU_DBG
foreach sig {mcu_taddr mcu_twdata mcu_twe mcu_trdata cpu_dbg_cmd cpu_dbg_reg_idx cpu_dbg_reg_wdata cpu_dbg_reg_rdata cpu_dbg_pc cpu_dbg_status} {
    connect_bd_net [get_bd_pins trv20_cdu_hls_0/$sig] [get_bd_pins tbus_axi_adapter_0/$sig]
}
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_protocol_converter:2.1 axi_pconv_tbus
set_property -dict [list CONFIG.SI_PROTOCOL {AXI4} CONFIG.MI_PROTOCOL {AXI4LITE}] [get_bd_cells axi_pconv_tbus]
connect_bd_intf_net [get_bd_intf_pins trv20_cpu_hls_0/m_axi_m_axi_tbus] [get_bd_intf_pins axi_pconv_tbus/S_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_pconv_tbus/M_AXI] [get_bd_intf_pins trv20_cdu_hls_0/s_axi_s_axi_cpu_tbus]
connect_bd_net [get_bd_pins tbus_axi_adapter_0/mcu_bus_addr] [get_bd_pins trv20_mcu_0/t_addr]
connect_bd_net [get_bd_pins tbus_axi_adapter_0/mcu_bus_wdata] [get_bd_pins trv20_mcu_0/t_wdata]
connect_bd_net [get_bd_pins tbus_axi_adapter_0/mcu_bus_we] [get_bd_pins trv20_mcu_0/t_we]
connect_bd_net [get_bd_pins tbus_axi_adapter_0/mcu_bus_req] [get_bd_pins trv20_mcu_0/t_req]
connect_bd_net [get_bd_pins trv20_mcu_0/t_rdata] [get_bd_pins tbus_axi_adapter_0/mcu_bus_rdata]
connect_bd_net [get_bd_pins trv20_mcu_0/t_ack] [get_bd_pins tbus_axi_adapter_0/mcu_bus_ack]
connect_bd_intf_net [get_bd_intf_pins tbus_axi_adapter_0/m_cpu] [get_bd_intf_pins trv20_cpu_hls_0/s_axi_s_axi_dbg]

# 4. Канал отладчика USB-UART (V18/V19)
create_bd_cell -type module -reference uart_axis_bridge uart_cdu_bridge_0
create_bd_port -dir I uart_cdu_rxd
create_bd_port -dir O uart_cdu_txd
connect_bd_net [get_bd_ports uart_cdu_rxd] [get_bd_pins uart_cdu_bridge_0/uart_rxd]
connect_bd_net [get_bd_ports uart_cdu_txd] [get_bd_pins uart_cdu_bridge_0/uart_txd]
connect_bd_intf_net [get_bd_intf_pins uart_cdu_bridge_0/m_axis] [get_bd_intf_pins trv20_cdu_hls_0/uart_rx]
connect_bd_intf_net [get_bd_intf_pins trv20_cdu_hls_0/uart_tx] [get_bd_intf_pins uart_cdu_bridge_0/s_axis]

# 5. Стандартный AXI SmartConnect на двоичном выходе MCU (BRAM 64 КБ + UART + GPIO)
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 smartconnect_0
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {3}] [get_bd_cells smartconnect_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:jtag_axi:1.2 jtag_axi_0

create_bd_cell -type ip -vlnv xilinx.com:ip:blk_mem_gen:8.4 blk_mem_gen_0
set_property -dict [list CONFIG.Memory_Type {Single_Port_RAM} CONFIG.Write_Width_A {32} CONFIG.Write_Depth_A {16384}] [get_bd_cells blk_mem_gen_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 axi_bram_ctrl_0
set_property -dict [list CONFIG.SINGLE_PORT_BRAM {1}] [get_bd_cells axi_bram_ctrl_0]
connect_bd_intf_net [get_bd_intf_pins axi_bram_ctrl_0/BRAM_PORTA] [get_bd_intf_pins blk_mem_gen_0/BRAM_PORTA]

create_bd_cell -type ip -vlnv xilinx.com:ip:axi_uartlite:2.0 axi_uartlite_0
set_property -dict [list CONFIG.C_BAUDRATE {115200}] [get_bd_cells axi_uartlite_0]
create_bd_port -dir I uart_cpu_rxd
create_bd_port -dir O uart_cpu_txd
connect_bd_net [get_bd_ports uart_cpu_rxd] [get_bd_pins axi_uartlite_0/rx]
connect_bd_net [get_bd_ports uart_cpu_txd] [get_bd_pins axi_uartlite_0/tx]

create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_0
set_property -dict [list CONFIG.C_GPIO_WIDTH {5} CONFIG.C_ALL_OUTPUTS {1}] [get_bd_cells axi_gpio_0]
create_bd_port -dir O -from 4 -to 0 led
connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_ports led]

# 6. Тактирование и сброс
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins clk_wiz_0/resetn]
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins rst_clk_wiz_0_100M/ext_reset_in]
connect_bd_net [get_bd_pins clk_wiz_0/locked] [get_bd_pins rst_clk_wiz_0_100M/dcm_locked]
set sys_clk [get_bd_pins clk_wiz_0/clk_out1]
set periph_rst [get_bd_pins rst_clk_wiz_0_100M/peripheral_aresetn]
set ic_rst [get_bd_pins rst_clk_wiz_0_100M/interconnect_aresetn]

foreach pin {rst_clk_wiz_0_100M/slowest_sync_clk trv20_cpu_hls_0/ap_clk trv20_cdu_hls_0/ap_clk trv20_mcu_0/clk tbus_axi_adapter_0/clk uart_cdu_bridge_0/clk axi_pconv_tbus/aclk jtag_axi_0/aclk smartconnect_0/aclk axi_bram_ctrl_0/s_axi_aclk axi_uartlite_0/s_axi_aclk axi_gpio_0/s_axi_aclk} {
    connect_bd_net $sys_clk [get_bd_pins $pin]
}
foreach pin {trv20_cpu_hls_0/ap_rst_n trv20_cdu_hls_0/ap_rst_n trv20_mcu_0/rst_n tbus_axi_adapter_0/rst_n uart_cdu_bridge_0/rst_n axi_pconv_tbus/aresetn jtag_axi_0/aresetn axi_bram_ctrl_0/s_axi_aresetn axi_uartlite_0/s_axi_aresetn axi_gpio_0/s_axi_aresetn} {
    connect_bd_net $periph_rst [get_bd_pins $pin]
}
connect_bd_net $ic_rst [get_bd_pins smartconnect_0/aresetn]

# 7. Соединения SmartConnect и карта адресов MCU (Perif = 0x0100_0000)
connect_bd_intf_net [get_bd_intf_pins trv20_mcu_0/m_axi] [get_bd_intf_pins smartconnect_0/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins jtag_axi_0/M_AXI] [get_bd_intf_pins smartconnect_0/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M00_AXI] [get_bd_intf_pins axi_bram_ctrl_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M01_AXI] [get_bd_intf_pins axi_uartlite_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M02_AXI] [get_bd_intf_pins axi_gpio_0/S_AXI]

assign_bd_address -target_address_space /trv20_mcu_0/m_axi [get_bd_addr_segs axi_uartlite_0/S_AXI/Reg] -force
set_property offset 0x01000000 [get_bd_addr_segs {trv20_mcu_0/m_axi/SEG_axi_uartlite_0_Reg}]
set_property range 4K [get_bd_addr_segs {trv20_mcu_0/m_axi/SEG_axi_uartlite_0_Reg}]

assign_bd_address -target_address_space /trv20_mcu_0/m_axi [get_bd_addr_segs axi_gpio_0/S_AXI/Reg] -force
set_property offset 0x01010000 [get_bd_addr_segs {trv20_mcu_0/m_axi/SEG_axi_gpio_0_Reg}]
set_property range 4K [get_bd_addr_segs {trv20_mcu_0/m_axi/SEG_axi_gpio_0_Reg}]

assign_bd_address
validate_bd_design
save_bd_design
