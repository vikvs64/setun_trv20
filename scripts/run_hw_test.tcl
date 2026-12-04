# -*- mode: tcl -*-
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target

set dev [lindex [get_hw_devices xc7a100t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE {./trv20_soc.runs/impl_1/system_wrapper.bit} $dev
program_hw_devices $dev
refresh_hw_device $dev

source [file normalize [file dirname [info script]]/hw_test_only.tcl]

close_hw_manager
exit

