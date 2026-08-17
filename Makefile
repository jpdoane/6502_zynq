PROJECT=zynq_6502
FPGA_TOP = zynq_6502

ROOT = $(abspath $(dir $(firstword $(MAKEFILE_LIST))))
BUILD = $(ROOT)/build
ZYNQ_TOOLS = $(abspath $(ROOT)/zynq_tools)

# board 
DEVICE_LONG = xc7z020clg400-1
DEVICE_SHORT = xc7z020

# tools
HW_SERVER = 127.0.0.1:3121
FLASH_TARGET_ID = 3
TTY_DEV = /dev/ttyUSB0

# configure ila debug
ILA_DEBUG = 1 #set to nonzero to insert ila

# PL RTL sources
SDRAM_RTL = $(ROOT)/sdram/rtl
6502_RTL = $(ROOT)/6502/rtl
6502_ZYNQ_RTL = $(ROOT)/rtl

RTL_FILES  = $(6502_RTL)/alu.sv
RTL_FILES += $(6502_RTL)/6502_defs.vh
RTL_FILES += $(6502_RTL)/control.sv
RTL_FILES += $(6502_RTL)/core.sv
RTL_FILES += $(6502_RTL)/decode.sv
RTL_FILES += $(SDRAM_RTL)/dual_master_sdram.sv
RTL_FILES += $(SDRAM_RTL)/sdram_core.sv
RTL_FILES += $(SDRAM_RTL)/sdram_io.sv
RTL_FILES += $(6502_ZYNQ_RTL)/cpu_debug_sdram.sv
RTL_FILES += $(6502_ZYNQ_RTL)/cpu_debug.sv
RTL_FILES += $(6502_ZYNQ_RTL)/clk_div.sv
RTL_FILES += $(6502_ZYNQ_RTL)/axil_regs.sv
RTL_FILES += $(6502_ZYNQ_RTL)/top.sv

# constraints
XDC_FILES = $(ZYNQ_TOOLS)/boards/artyz7.xdc
XDC_FILES += $(ZYNQ_TOOLS)/boards/arty_sdram.xdc
XDC_FILES += $(ROOT)/clocks.xdc

# TCL sources (eg. PS with AXI)
TCL_FILES = $(ZYNQ_TOOLS)/zynq_ps.tcl

# TCL project-specific config (run before all other scripts)
CONFIG_TCL_FILES = $(ROOT)/config.tcl          

# PS software
PS_SOURCE = $(ROOT)/ps_src/main.c

include $(ZYNQ_TOOLS)/zynq.mk

test: loadhw
	export PYTHONPATH=$(ZYNQ_TOOLS); \
	python3 cpu_test.py

debugger: loadhw
	export PYTHONPATH=$(ZYNQ_TOOLS); \
	python3 debugger/6502_debugger.py $(ROOT)/roms/6502_functional_test.bin
