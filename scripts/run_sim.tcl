set repo_root [file normalize [file join [file dirname [info script]] ".."]]
set tb_name [expr {[info exists ::env(TB)] ? $::env(TB) : "tb_soc_gtb"}]
open_project "$repo_root/sandbox/vivado_proj/trv20_soc.xpr"
set_property SOURCE_SET sources_1 [get_filesets sim_1]
add_files -fileset sim_1 -norecurse [glob -nocomplain "$repo_root/hw/rtl/tb/*.v"]
set_property top $tb_name [get_filesets sim_1]
update_compile_order -fileset sim_1
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
set_property -name {xsim.simulate.log_all_signals} -value {true} -objects [get_filesets sim_1]
launch_simulation
close_project
exit
