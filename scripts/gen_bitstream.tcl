# -*- mode: tcl -*-
open_project ./trv20_soc.xpr
reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
puts "=== Bitstream готов: sandbox/vivado_proj/trv20_soc.runs/impl_1/system_wrapper.bit ==="
exit

