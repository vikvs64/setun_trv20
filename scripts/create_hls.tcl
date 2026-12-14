set part_name [expr {[info exists ::env(PART)] ? $::env(PART) : "xc7a100tfgg484-2"}]
set clk_per   [expr {[info exists ::env(CLK_PERIOD)] ? $::env(CLK_PERIOD) : "10"}]
set repo_root [file normalize [file dirname [info script]]/..]
set hls_root  "$repo_root/hw/hls"

puts "=== Creating HLS IP Project: prj_cpu (TOP=trv20_cpu_hls, T-Bus-20) ==="
open_project -reset prj_cpu
set_top trv20_cpu_hls
foreach f [glob -nocomplain "$hls_root/src/*.cpp"] { add_files $f -cflags "-I$hls_root/include" }
foreach f [glob -nocomplain "$hls_root/tb/*.cpp"]  { add_files -tb $f -cflags "-I$hls_root/include" }
open_solution -reset "sol_artix7"
set_part $part_name
create_clock -period $clk_per -name default
set_clock_uncertainty 1.5
close_project
exit
