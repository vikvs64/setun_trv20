# -*- mode: tcl -*-
# Vivado Sandbox Project Builder for TRV20 SoC (Verilog CDU + Verilog T-Bus-20 Adapter + HLS CPU)

set board_name [expr {[info exists ::env(BOARD)] ? $::env(BOARD) : "pz-a7100-kfb"}]
set part_name  [expr {[info exists ::env(PART)]  ? $::env(PART)  : "xc7a100tfgg484-2"}]
set repo_root  [file normalize [file dirname [info script]]/..]
set viv_root   "$repo_root/hw/vivado"
set cpu_ip     "$repo_root/sandbox/hls_proj/prj_cpu/sol_artix7/impl/ip"

puts "=== Vivado Sandbox Build: BOARD=$board_name, PART=$part_name ==="

if {![file exists "$cpu_ip/component.xml"]} {
    puts "ERROR: Не найден IP-компонент CPU в $cpu_ip! Сначала выполните: make hls"
    exit 1
}

create_project -force trv20_soc . -part $part_name
set_property ip_repo_paths [list $cpu_ip] [current_project]
update_ip_catalog

set rtl_files [glob -nocomplain "$repo_root/hw/rtl/*.sv" "$repo_root/hw/rtl/*.v" "$repo_root/hw/rtl/*.mem"]
if {[llength $rtl_files] > 0} { add_files -norecurse $rtl_files }

set xdc_file "$viv_root/constraints/${board_name}.xdc"
if {[file exists $xdc_file]} {
    add_files -fileset constrs_1 -norecurse $xdc_file
} else {
    puts "ERROR: Файл ограничений $xdc_file не найден!"
    exit 1
}

source "$repo_root/scripts/create_bd.tcl"

make_wrapper -files [get_files system.bd] -top
add_files -norecurse "./trv20_soc.gen/sources_1/bd/system/hdl/system_wrapper.v"
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts "=== Проект Vivado успешно собран в sandbox/vivado_proj/trv20_soc.xpr ==="
exit
