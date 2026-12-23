## @file gen_bitstream.tcl
## @brief Синхронизация RTL-модулей Block Design, синтез и генерация битстрима Vivado.

open_project ./trv20_soc.xpr

# Обновление RTL-модулей в Block Design при изменении исходных файлов .v
update_module_reference [get_ips]
generate_target all [get_files system.bd]

# Сброс устаревших прогонов синтеза и имплементации
reset_run synth_1
reset_run impl_1

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

puts "=== Bitstream готов: sandbox/vivado_proj/trv20_soc.runs/impl_1/system_wrapper.bit ==="
exit
