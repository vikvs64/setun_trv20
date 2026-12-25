set board_name [expr {[info exists ::env(BOARD)] ? $::env(BOARD) : "pz-a7100-kfb"}]
set part_name  [expr {[info exists ::env(PART)]  ? $::env(PART)  : "xc7a100tfgg484-2"}]
set repo_root  [file normalize [file dirname [info script]]/..]
set viv_root   "$repo_root/hw/vivado"

puts "=== Vivado Sandbox Build (Pure Verilog): BOARD=$board_name, PART=$part_name ==="
create_project -force trv20_soc . -part $part_name

set rtl_files [glob -nocomplain "$repo_root/hw/rtl/*.sv" "$repo_root/hw/rtl/*.v" "$repo_root/hw/rtl/lib/*.v" "$repo_root/hw/rtl/*.mem"]
if {[llength $rtl_files] > 0} { add_files -norecurse $rtl_files; add_files -fileset sim_1 -norecurse [glob -nocomplain "$repo_root/hw/rtl/*.mem"] }

set xdc_file "$viv_root/constraints/${board_name}.xdc"
if {[file exists $xdc_file]} { add_files -fileset constrs_1 -norecurse $xdc_file } else { exit 1 }

source "$repo_root/scripts/create_bd.tcl"

make_wrapper -files [get_files system.bd] -top
add_files -norecurse "./trv20_soc.gen/sources_1/bd/system/hdl/system_wrapper.v"
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts "=== Проект Vivado успешно собран в sandbox/vivado_proj/trv20_soc.xpr ==="
exit
