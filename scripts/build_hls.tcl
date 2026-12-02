set part_name [expr {[info exists ::env(PART)] ? $::env(PART) : "xc7a100tcsg324-1"}]
set repo_root [file normalize [file dirname [info script]]/..]

open_project trv20_hls_prj
open_solution "sol_${part_name}"

csim_design
csynth_design
export_design -format ip_catalog -output "$repo_root/sandbox/hls_proj/trv20_ip.zip"
exit

