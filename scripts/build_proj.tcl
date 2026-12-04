# -*- mode: tcl -*-
# Vivado Sandbox Project Builder for TRV20 SoC

set board_name [expr {[info exists ::env(BOARD)] ? $::env(BOARD) : "pz-a7100-kfb"}]
set part_name  [expr {[info exists ::env(PART)]  ? $::env(PART)  : "xc7a100tfgg484-2"}]
set repo_root  [file normalize [file dirname [info script]]/..]
set viv_root   "$repo_root/hw/vivado"
set ip_dir     "$repo_root/sandbox/hls_proj/ip_repo"

puts "=== Vivado Sandbox Build: BOARD=$board_name, PART=$part_name ==="

# 1. Распаковка экспортированного IP из Vitis HLS
file mkdir $ip_dir
set ip_zip "$repo_root/sandbox/hls_proj/trv20_ip.zip"
if {[file exists $ip_zip]} {
    exec unzip -oq $ip_zip -d $ip_dir
} else {
    puts "ERROR: Не найден $ip_zip! Сначала выполните: make hls"
    exit 1
}

# 2. Создание чистого проекта в песочнице
create_project -force trv20_soc . -part $part_name

# 3. Подключение IP-каталога TRV20
set_property ip_repo_paths $ip_dir [current_project]
update_ip_catalog

# 4. Добавление RTL-файлов (если есть)
set rtl_files [glob -nocomplain "$repo_root/hw/rtl/*.sv" "$repo_root/hw/rtl/*.v"]
if {[llength $rtl_files] > 0} {
    add_files -norecurse $rtl_files
}

# 5. Подключение файла ограничений (.xdc)
set xdc_file "$viv_root/constraints/${board_name}.xdc"
if {[file exists $xdc_file]} {
    add_files -fileset constrs_1 -norecurse $xdc_file
    puts "=== Подключен XDC: $xdc_file ==="
} else {
    puts "ERROR: Файл ограничений $xdc_file не найден!"
    exit 1
}

# 6. Создание или восстановление Block Design
set bd_tcl "$viv_root/bd/system_bd.tcl"
if {[file exists $bd_tcl]} {
    source $bd_tcl
} else {
    source "$repo_root/scripts/create_bd.tcl"
}

# 7. Генерация HDL-обёртки верхнего уровня
make_wrapper -files [get_files system.bd] -top
add_files -norecurse "./trv20_soc.gen/sources_1/bd/system/hdl/system_wrapper.v"
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts "=== Проект Vivado успешно собран в sandbox/vivado_proj/trv20_soc.xpr ==="
exit

