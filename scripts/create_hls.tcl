set part_name [expr {[info exists ::env(PART)] ? $::env(PART) : "xc7a100tcsg324-1"}]
set clk_per   [expr {[info exists ::env(CLK_PERIOD)] ? $::env(CLK_PERIOD) : "10"}]
set repo_root [file normalize [file dirname [info script]]/..]
set hls_root  "$repo_root/hw/hls"

puts "=== Creating Vitis HLS Project: PART=$part_name, CLK=${clk_per}ns ==="

open_project -reset trv20_hls_prj
set_top trv20_core_hls

foreach f [glob -nocomplain "$hls_root/src/*.cpp"] {
    add_files $f -cflags "-I$hls_root/include"
}
foreach f [glob -nocomplain "$hls_root/tb/*.cpp"] {
    add_files -tb $f -cflags "-I$hls_root/include"
}

open_solution -reset "sol_${part_name}"
set_part $part_name
create_clock -period $clk_per -name default

puts "=== Проект создан в sandbox/hls_proj/trv20_hls_prj ==="
exit

