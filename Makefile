SHELL := /bin/bash
BOARD ?= artix100t
VER ?= 2024.2
export LANG := en_US
export LC_CTYPE := en_US.UTF-8
export LC_NUMERIC := en_US.UTF-8
export LC_TIME := en_US.UTF-8
export LC_COLLATE := en_US.UTF-8
export LC_MONETARY := en_US.UTF-8
export LC_MESSAGES := en_US.UTF-8
export LC_PAPER := en_US.UTF-8
export LC_NAME := en_US.UTF-8
export LC_ADDRESS := en_US.UTF-8
export LC_TELEPHONE := en_US.UTF-8
export LC_MEASUREMENT := en_US.UTF-8
export LC_IDENTIFICATION := en_US.UTF-8
export LC_ALL := en_US.UTF-8
ifeq ($(BOARD),artix100t)
	PART ?= xc7a100tcsg324-1
	CLK_PERIOD ?= 10
else ifeq ($(BOARD),artix50t)
	PART ?= xc7a50tcsg324-1
	CLK_PERIOD ?= 10
else ifeq ($(BOARD),kintex325t)
	PART ?= xc7k325tffg900-2
	CLK_PERIOD ?= 6.66
else
	$(error Неизвестная плата BOARD=$(BOARD). Используйте artix100t, artix50t, kintex325t или задайте PART=...)
endif
export BOARD PART CLK_PERIOD
CHECK_ENV = @which vivado >/dev/null 2>&1 || { echo "Ошибка: окружение Xilinx не активно! Сначала выполните: make env VER=$(VER)"; exit 1; }
HLS_RUN = $(shell if command -v vitis-run >/dev/null 2>&1; then echo "vitis-run --mode hls --tcl"; else echo "vitis_hls -f"; fi)
HLS_GUI = $(shell if command -v vitis >/dev/null 2>&1; then echo "vitis -w . &"; else echo "vitis_hls -p trv20_hls_prj &"; fi)
.PHONY: all env hls-proj hls-gui hls-csim hls vivado save-bd clean

all: hls vivado

# 1. Активация окружения Xilinx (вызывать: make env VER=2022.2)
env:
	@bash --rcfile <(cat ~/.bashrc; echo 'for tool in Vivado Vitis Vitis_HLS; do [ -f "/opt/Xilinx/$$tool/$(VER)/settings64.sh" ] && source "/opt/Xilinx/$$tool/$(VER)/settings64.sh"; done; export PS1="(Xilinx $(VER)) "$$PS1; echo "Xilinx $(VER) env activated"')

# 2. Создание проекта Vitis HLS в песочнице
hls-proj:
	$(CHECK_ENV)
	mkdir -p sandbox/hls_proj
	cd sandbox/hls_proj && $(HLS_RUN) ../../scripts/create_hls.tcl

# 3. Запуск графической IDE Vitis HLS
hls-gui:
	$(CHECK_ENV)
	@if [ ! -d "sandbox/hls_proj/trv20_hls_prj" ]; then $(MAKE) hls-proj; fi
	cd sandbox/hls_proj && vitis_hls -p trv20_hls_prj &

# 4. Только C-Simulation (быстрая проверка тестов из консоли)
hls-csim:
	$(CHECK_ENV)
	@if [ ! -d "sandbox/hls_proj/trv20_hls_prj" ]; then $(MAKE) hls-proj; fi
	cd sandbox/hls_proj && $(HLS_RUN) ../../scripts/csim_hls.tcl

# 5. Полная сборка Vitis HLS из консоли (CSim + CSynth + Export IP)
hls: hls-proj
	$(CHECK_ENV)
	cd sandbox/hls_proj && $(HLS_RUN) ../../scripts/build_hls.tcl

# 6. Развёртывание проекта Vivado в песочнице
vivado:
	$(CHECK_ENV)
	mkdir -p sandbox/vivado_proj
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/build_proj.tcl

# 7. Сохранение Block Design из песочницы в scripts/
save-bd:
	$(CHECK_ENV)
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/save_bd.tcl

# 8. Полная очистка песочницы и логов перед коммитом
clean:
	rm -rf sandbox/hls_proj/* sandbox/vivado_proj/* *.log *.jou
