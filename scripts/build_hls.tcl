open_project prj_cpu
open_solution "sol_artix7"
csim_design
csynth_design
export_design -format ip_catalog
close_project
exit
