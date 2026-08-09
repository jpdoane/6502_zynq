TOP = tb_6502_sdram

ROOT   = $(abspath $(dir $(firstword $(MAKEFILE_LIST)))/..)
RTL_6502  = $(ROOT)/6502/rtl
SDRAM_RTL = $(ROOT)/sdram/rtl
RTL       = $(ROOT)/rtl
MODELS    = $(ROOT)/sdram/models

SRC = \
    $(RTL_6502)/alu.sv \
    $(RTL_6502)/control.sv \
    $(RTL_6502)/decode.sv \
    $(RTL_6502)/core.sv \
    $(SDRAM_RTL)/dual_master_sdram.sv \
    $(SDRAM_RTL)/sdram_core.sv \
    $(MODELS)/MT48LC8M16A2.sv \
    $(RTL)/axil_regs.sv \
    $(RTL)/cpu_debug.sv \
    $(RTL)/cpu_debug_sdram.sv \
    $(RTL)/clk_div.sv \
    $(TOP).sv

all: simulate

compile:
	verilator \
	    --binary \
	    --timing \
	    -Wall \
	    -Wno-fatal \
	    --trace-fst \
	    -I$(RTL_6502) \
	    $(SRC) \
	    --top-module $(TOP)

simulate: compile
	./obj_dir/V$(TOP)

wave:
	gtkwave $(TOP).fst &

clean:
	rm -rf obj_dir *.fst
