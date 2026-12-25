# -*- mode: tcl -*-
# Vivado Block Design generator for TRV20 SoC (T-Bus-20 Adapter + Autonomous Verilog CDU + HLS CPU)

create_bd_design "system"

# 1. Внешний сброс всей системы (rst_sys_n) и тактирование 200 -> 100 МГц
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

# 2. Основные модули SoC: Verilog CDU + Verilog T-Bus-20 Adapter (6 BRAM) + HLS CPU
create_bd_cell -type module -reference trv20_cdu trv20_cdu_0
create_bd_cell -type module -reference trv20_tbus_adapter trv20_tbus_adapter_0
create_bd_cell -type module -reference trv20_cpu trv20_cpu_0
create_bd_cell -type module -reference trv20_tbus_fabric trv20_tbus_fabric_0
create_bd_cell -type module -reference trv20_uart trv20_uart_0

# 3. Прямая 20-тритная шина T-Bus-20: CPU <-> T-Bus-20 Adapter
foreach {p q} {out out in in err err as as we we valid valid ready ready} {
    connect_bd_net [get_bd_pins trv20_cpu_0/tbus_$p] [get_bd_pins trv20_tbus_fabric_0/s0_$q]
    connect_bd_net [get_bd_pins trv20_cdu_0/cdu_tbus_$p] [get_bd_pins trv20_tbus_fabric_0/s1_$q]
    connect_bd_net [get_bd_pins trv20_tbus_fabric_0/m0_$q] [get_bd_pins trv20_tbus_adapter_0/tbus_$p]
    connect_bd_net [get_bd_pins trv20_tbus_fabric_0/m2_$q] [get_bd_pins trv20_uart_0/tbus_$p]
}
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 xlconst_zero
set_property -dict [list CONFIG.CONST_WIDTH {1} CONFIG.CONST_VAL {0}] [get_bd_cells xlconst_zero]
connect_bd_net [get_bd_pins xlconst_zero/dout] [get_bd_pins trv20_tbus_adapter_0/cdu_tbus_valid]
connect_bd_intf_net [get_bd_intf_pins trv20_cdu_0/m_cpu] [get_bd_intf_pins trv20_cpu_0/s_axi_dbg]

# 4. Канал отладчика USB-UART (V18/V19)
create_bd_cell -type module -reference uart_axis_bridge uart_cdu_bridge_0
create_bd_port -dir I uart_cdu_rxd
create_bd_port -dir O uart_cdu_txd
connect_bd_net [get_bd_ports uart_cdu_rxd] [get_bd_pins uart_cdu_bridge_0/uart_rxd]
connect_bd_net [get_bd_ports uart_cdu_txd] [get_bd_pins uart_cdu_bridge_0/uart_txd]
connect_bd_intf_net [get_bd_intf_pins uart_cdu_bridge_0/m_axis] [get_bd_intf_pins trv20_cdu_0/s_axis_rx]
connect_bd_intf_net [get_bd_intf_pins trv20_cdu_0/m_axis_tx] [get_bd_intf_pins uart_cdu_bridge_0/s_axis]

# 5. Стандартный AXI SmartConnect (T-Bus Adapter + CDU Mem + JTAG -> BRAM 64 КБ + UART + GPIO)
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 smartconnect_0
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {2}] [get_bd_cells smartconnect_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:jtag_axi:1.2 jtag_axi_0

create_bd_cell -type ip -vlnv xilinx.com:ip:blk_mem_gen:8.4 blk_mem_gen_0
set_property -dict [list CONFIG.Memory_Type {Single_Port_RAM} CONFIG.Write_Width_A {32} CONFIG.Write_Depth_A {16384}] [get_bd_cells blk_mem_gen_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 axi_bram_ctrl_0
set_property -dict [list CONFIG.SINGLE_PORT_BRAM {1}] [get_bd_cells axi_bram_ctrl_0]
connect_bd_intf_net [get_bd_intf_pins axi_bram_ctrl_0/BRAM_PORTA] [get_bd_intf_pins blk_mem_gen_0/BRAM_PORTA]

create_bd_port -dir I uart_cpu_rxd
create_bd_port -dir O uart_cpu_txd
connect_bd_net [get_bd_ports uart_cpu_rxd] [get_bd_pins trv20_uart_0/uart_rxd]
connect_bd_net [get_bd_ports uart_cpu_txd] [get_bd_pins trv20_uart_0/uart_txd]

# LED[3:0] <- GPIO, LED[4] <- CDU Heartbeat
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_0
set_property -dict [list CONFIG.C_GPIO_WIDTH {4} CONFIG.C_ALL_OUTPUTS {1}] [get_bd_cells axi_gpio_0]
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 xlconcat_led
set_property -dict [list CONFIG.IN0_WIDTH {4} CONFIG.IN1_WIDTH {1}] [get_bd_cells xlconcat_led]
connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_pins xlconcat_led/In0]
connect_bd_net [get_bd_pins trv20_cdu_0/heartbeat_led] [get_bd_pins xlconcat_led/In1]
create_bd_port -dir O -from 4 -to 0 led
connect_bd_net [get_bd_pins xlconcat_led/dout] [get_bd_ports led]

# 6. Тактирование и раздельные сбросы (rst_sys_n vs rst_cpu_n)
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins clk_wiz_0/resetn]
connect_bd_net [get_bd_ports sys_rst_n] [get_bd_pins rst_clk_wiz_0_100M/ext_reset_in]
connect_bd_net [get_bd_pins clk_wiz_0/locked] [get_bd_pins rst_clk_wiz_0_100M/dcm_locked]
set sys_clk [get_bd_pins clk_wiz_0/clk_out1]
set periph_rst [get_bd_pins rst_clk_wiz_0_100M/peripheral_aresetn]
set ic_rst [get_bd_pins rst_clk_wiz_0_100M/interconnect_aresetn]

foreach pin {rst_clk_wiz_0_100M/slowest_sync_clk trv20_cpu_0/ap_clk trv20_cdu_0/clk trv20_tbus_adapter_0/clk uart_cdu_bridge_0/clk jtag_axi_0/aclk smartconnect_0/aclk axi_bram_ctrl_0/s_axi_aclk trv20_tbus_fabric_0/clk trv20_uart_0/clk axi_gpio_0/s_axi_aclk} {
    connect_bd_net $sys_clk [get_bd_pins $pin]
}
foreach pin {trv20_cdu_0/rst_sys_n trv20_tbus_adapter_0/rst_n uart_cdu_bridge_0/rst_n jtag_axi_0/aresetn axi_bram_ctrl_0/s_axi_aresetn trv20_tbus_fabric_0/rst_n trv20_uart_0/rst_n axi_gpio_0/s_axi_aresetn} {
    connect_bd_net $periph_rst [get_bd_pins $pin]
}
connect_bd_net [get_bd_pins trv20_cdu_0/rst_cpu_n] [get_bd_pins trv20_cpu_0/ap_rst_n]
connect_bd_net $ic_rst [get_bd_pins smartconnect_0/aresetn]

# 7. Соединения SmartConnect и карта адресов (BRAM = 0x79790000 / 0x00000000, Perif = 0x01000000)
connect_bd_intf_net [get_bd_intf_pins trv20_tbus_adapter_0/m_axi] [get_bd_intf_pins smartconnect_0/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins jtag_axi_0/M_AXI] [get_bd_intf_pins smartconnect_0/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M00_AXI] [get_bd_intf_pins axi_bram_ctrl_0/S_AXI]
connect_bd_intf_net [get_bd_intf_pins smartconnect_0/M01_AXI] [get_bd_intf_pins axi_gpio_0/S_AXI]

assign_bd_address
foreach space {/trv20_tbus_adapter_0/m_axi /jtag_axi_0/Data} {
    set_property offset 0x00000000 [get_bd_addr_segs "$space/SEG_axi_bram_ctrl_0_Mem0"]
    set_property range  64K        [get_bd_addr_segs "$space/SEG_axi_bram_ctrl_0_Mem0"]
    set_property offset 0x00010000 [get_bd_addr_segs "$space/SEG_axi_gpio_0_Reg"]
    set_property range  4K         [get_bd_addr_segs "$space/SEG_axi_gpio_0_Reg"]
}
validate_bd_design
save_bd_design
