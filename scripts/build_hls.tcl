foreach {prj top} {prj_cpu trv20_cpu_hls prj_cdu trv20_cdu_hls prj_mcu trv20_mcu_hls} {
    puts "=== Building IP: $top ($prj) ==="
    open_project $prj
    open_solution "sol_artix7"
    if {$prj eq "prj_cpu"} { csim_design }
    csynth_design
    export_design -format ip_catalog
    close_project
}
exit
