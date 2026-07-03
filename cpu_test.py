#!/usr/bin/env python3
import time
import os
import pathlib

from xsct_utils import Xsct

SCRIPT_DIR = pathlib.Path(__file__).parent.resolve()

# ---------------------------------------------------------------------------
# Memory map
# ---------------------------------------------------------------------------

SDRAM_BASE      = 0x40000000   # AXI window start
SDRAM_SIZE      = 0x02000000   # 32 MB

CPU_REGS_BASE   = 0x42000000
CPU_FLAGS       = CPU_REGS_BASE
CPU_PC          = CPU_REGS_BASE+4
CPU_ADDR        = CPU_REGS_BASE+8
CPU_DATABUS     = CPU_REGS_BASE+12
CPU_CTRL        = CPU_REGS_BASE+16
CPU_JUMP_VEC    = CPU_REGS_BASE+20


xsct = Xsct()
xsct.connect()
    
time.sleep(.5)
cpu_jump_addr = 0x400

def read_reg():
    cpu_flags = xsct.read32(CPU_FLAGS)
    cpu_pc = xsct.read32(CPU_PC)
    cpu_addr = xsct.read32(CPU_ADDR)
    cpu_databus = xsct.read32(CPU_DATABUS)
    cpu_data_rd = cpu_databus & 0xff
    cpu_data_wr = (cpu_databus >> 16) & 0xff
    cpu_data_we = (cpu_databus & 0x80000000) == 0
    if cpu_data_we:
        cpu_data = cpu_data_wr
        cpu_datadir = "W"
    else: 
        cpu_data = cpu_data_rd
        cpu_datadir = "R"
    print(f'FLAGS: {cpu_flags:#06b} PC: {cpu_pc:#06x}, ADDR: {cpu_addr:#06x}, DATA({cpu_datadir}): {cpu_data:#04x}\n')

def cpu_rst():
    xsct.write32(CPU_CTRL, 1 << 31)

def cpu_rst_break():
    xsct.write32(CPU_CTRL, (1 << 31) | (1 << 0))

def cpu_break():
    xsct.write32(CPU_CTRL, 1 << 0)

def cpu_continue():
    xsct.write32(CPU_CTRL, 1 << 1)

def cpu_step_clk():
    xsct.write32(CPU_CTRL, 1 << 2)

def cpu_step_inst():
    xsct.write32(CPU_CTRL, 1 << 3)

def cpu_jump(addr: int):
    xsct.write32(CPU_JUMP_VEC, addr)
    xsct.write32(CPU_CTRL, 1 << 4)


input('press key to stop cpu and write ROM...')
cpu_break()
filename = os.path.join(SCRIPT_DIR, 'roms', '6502_functional_test.bin')
print(f'Writing {filename}...\n')
xsct.write_file(SDRAM_BASE, filename)
xsct.write('b', SDRAM_BASE + 0xfffc, 0x00)
xsct.write('b', SDRAM_BASE + 0xfffd, 0x04)

# cpu_rst()

while True:
    cpu_break()
    read_reg()
    input('press key...')
    cpu_continue()

# cpu_rst_break()
# while True:
#     input('press key to step...')
#     cpu_step_clk()
#     read_reg()


# print(f'Initial  back data\n')
# readback = xsct.read_block(SDRAM_BASE, 8)
# print(f'first 8 words:')
# print('[{}]'.format(', '.join(hex(x) for x in readback)))


# print(f'Reading back data\n')
# readback = xsct.read_block(SDRAM_BASE, 8)
# print(f'first 8 words:')
# print('[{}]'.format(', '.join(hex(x) for x in readback)))
