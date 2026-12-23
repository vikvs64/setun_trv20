SHELL := /bin/bash
BOARD ?= pz-a7100-kfb
VER ?= 2022.2
TB ?= tb_soc_gtb
export LANG := en_US
export LC_ALL := en_US.UTF-8

ifeq ($(BOARD),pz-a7100-kfb)
	PART ?= xc7a100tfgg484-2
	CLK_PERIOD ?= 10
else ifeq ($(BOARD),artix100t)
	PART ?= xc7a100tcsg324-1
	CLK_PERIOD ?= 10
else ifeq ($(BOARD),artix50t)
	PART ?= xc7a50tcsg324-1
	CLK_PERIOD ?= 10
else ifeq ($(BOARD),kintex325t)
	PART ?= xc7k325tffg900-2
	CLK_PERIOD ?= 6.66
else
	$(error Неизвестная плата BOARD=$(BOARD). Используйте pz-a7100-kfb, artix100t, artix50t, kintex325t)
endif
export BOARD PART CLK_PERIOD TB

CHECK_ENV = @which vivado >/dev/null 2>&1 || { echo "Ошибка: окружение Xilinx не активно! Выполните: make env VER=$(VER)"; exit 1; }

.PHONY: help all update env vivado vivado-gui sim waves bitstream save-bd program clean web docs docs-open
.DEFAULT_GOAL := help
all: vivado

help:
	@echo ""
	@echo "Основные команды проекта setun_trv20 (BOARD=$(BOARD), VER=$(VER)):"
	@echo "  make update       - обновление репозитория из origin (git pull)"
	@echo "  make env          - активация окружения Xilinx Vivado/Vitis"
	@echo "  make vivado       - развёртывание и синтез проекта Vivado в sandbox/"
	@echo "  make vivado-gui   - открытие проекта Vivado в графическом режиме"
	@echo "  make sim          - поведенческая симуляция GTB (TB=$(TB)) с записью .wdb"
	@echo "  make waves        - открытие сохранённых вэйвформ (.wdb) в xsim GUI"
	@echo "  make bitstream    - сборка прошивки (.bit) в пакетном режиме"
	@echo "  make save-bd      - сохранение изменений Block Design в scripts/"
	@echo "  make program      - прошивка и прогон аппаратного теста на плате"
	@echo "  make docs         - генерация HTML и PDF документации (Doxygen)"
	@echo "  make docs-open    - открытие HTML-документации в браузере"
	@echo "  make clean        - полная очистка песочницы и логов"
	@echo "  make web          - запуск веб-сервера/интерфейса отладки"
	@echo ""
update:
	git pull
	git status -s

env:
	@bash --rcfile <(cat ~/.bashrc; echo 'source $(CURDIR)/scripts/env_xilinx $(VER); export PS1="(Xilinx $(VER)) "$$PS1')

vivado:
	$(CHECK_ENV)
	mkdir -p sandbox/vivado_proj
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/build_proj.tcl

vivado-gui:
	$(CHECK_ENV)
	export XILINX_VIVADO_DISABLE_WEBTALK=1 SWT_GTK3=0 && cd sandbox/vivado_proj && vivado trv20_soc.xpr &

sim:
	$(CHECK_ENV)
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/run_sim.tcl

waves:
	$(CHECK_ENV)
	export XILINX_VIVADO_DISABLE_WEBTALK=1 SWT_GTK3=0 && cd sandbox/vivado_proj/trv20_soc.sim/sim_1/behav/xsim && xsim --gui $(TB)_behav.wdb &

bitstream:
	$(CHECK_ENV)
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/gen_bitstream.tcl

program:
	$(CHECK_ENV)
	cd sandbox/vivado_proj && vivado -mode batch -notrace -source ../../scripts/program_fpga.tcl

save-bd:
	$(CHECK_ENV)
	cd sandbox/vivado_proj && vivado -mode batch -source ../../scripts/save_bd.tcl

docs:
	./tools/build_docs.sh

docs-open:
	xdg-open docs/doxygen/html/index.html >/dev/null 2>&1 &

clean:
	rm -rf sandbox/hls_proj/* sandbox/vivado_proj/* docs/doxygen/* *.log *.jou response.txt

web:
	python3 -m sw.toolchain.web.server
