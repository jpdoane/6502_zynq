# 6502 FPGA Debugger

A comprehensive interactive debugger for the 6502 CPU FPGA design on Zynq.

## Quick Start

```bash
./6502_debugger.py [--reprogram] [--base-addr 0x42000000] [--mem-base 0x40000000]
```

### Examples

Connect to running hardware (no reprogramming):
```bash
./6502_debugger.py
```

Reprogram and connect:
```bash
./6502_debugger.py --reprogram
```

## Register Map (from rtl/cpu_debug.sv)

The debugger uses a 16-register interface starting at base address `0x42000000`. CPU memory is directly accessible via xsct at `0x40000000`.

### Register Definitions (offset from base address, in bytes)

| Offset | Reg# | Name | Type | Description |
|--------|------|------|------|-------------|
| +0x00 | [0] | STATUS | RO | CPU status (running, halted, reset, sync, jam) |
| +0x04 | [1] | CONTROL | WO | Control commands (run, halt, step cycle/instr) |
| +0x08 | [2] | CPU_PC | RO | Program Counter (16-bit) |
| +0x0C | [3] | CPU_ACC | RO | Accumulator (A register) |
| +0x10 | [4] | CPU_X | RO | X Index register |
| +0x14 | [5] | CPU_Y | RO | Y Index register |
| +0x18 | [6] | CPU_SP | RO | Stack Pointer (S register) |
| +0x1C | [7] | CPU_SR | RO | Processor Status Register (flags: NV-BDIZC) |
| +0x20 | [8] | ADDR_BUS | RO | Current address bus value |
| +0x24 | [9] | DATA_BUS | RO | Data bus (read/write values) |
| +0x28 | [10] | RW_CYCLE | RO | Write cycle indicator (~rw) |
| +0x2C | [11] | BREAKPOINT | RW | Breakpoint address (0=disabled) |
| +0x30 | [12] | IRQ_CTRL | RW | Interrupt/reset control (RST, IRQ, NMI, RDY) |
| +0x34 | [13] | RESERVED | - | Reserved for future use |
| +0x38 | [14] | RESERVED | - | Reserved for future use |
| +0x3C | [15] | RESERVED | - | Reserved for future use |

### CONTROL Register (+0x04) - Write Only

Write to this register to trigger control actions (on write flag):

- Bit 0: `RUN` - Resume CPU execution
- Bit 1: `HALT` - Pause CPU execution  
- Bit 2: `STEP_CYCLE` - Step one clock cycle
- Bit 3: `STEP_INSTR` - Step one instruction
- Bits 4-31: Reserved

### STATUS Register (+0x00) - Read Only

Current CPU state (from cpu_debug.sv line 61):

- Bit 0: `~halt` (running) - High when CPU is not halted
- Bit 1: `halt` - High when CPU is halted
- Bit 2: `rst_cpu` - High when CPU is in reset
- Bit 3: `jam` - High when CPU jam condition detected
- Bit 4: `sync` - Instruction sync (opcode fetch pulse)
- Bits 5-31: Reserved

### IRQ_CTRL Register (+0x30) - Read/Write

Interrupt and reset control:

- Bit 0: `RST` - Write 1 to reset CPU (holds in reset while 1)
- Bit 1: `IRQ` - Interrupt Request signal level
- Bit 2: `NMI` - Non-Maskable Interrupt signal level
- Bit 3: `RDY` - Ready signal level (normally 1)
- Bits 4-31: Reserved

### Status Register Format (CPU_SR register, offset +0x1C)

Standard 6502 processor status register:
```
N V - B D I Z C
| | | | | | | |
| | | | | | | +- Carry (C)
| | | | | | +--- Zero (Z)
| | | | | +----- Interrupt Disable (I)
| | | | +------- Decimal Mode (D)
| | | +--------- Break Command (B)
| | +----------- (unused)
| +------------- Overflow (V)
+--------------- Negative (N)
```

## Memory Layout

| Address Range | Description |
|---------------|-------------|
| 0x40000000 - 0x41FFFFFF | CPU Memory (32 MB) - directly accessible via xsct |
| 0x42000000 - 0x42000030 | Debugger Register Interface |

## Interactive Commands

### CPU Control

```
status              Show current CPU state
reset               Reset CPU to known state
run                 Resume execution
halt                Pause execution at next opportunity
step_cycle          Single-step one clock cycle
step_instr          Single-step one instruction
```

### Register Operations

```
registers           Display all CPU registers in readable format
setpc <addr>        Set program counter (hex)
setacc <val>        Set accumulator (hex)
setx <val>          Set X register (hex)
sety <val>          Set Y register (hex)
setsp <val>         Set stack pointer (hex)
setsr <val>         Set status register (hex)
```

Examples:
```
(6502-dbg) setpc 0x400
(6502-dbg) setacc 0xFF
(6502-dbg) setsr 0x00
```

### Memory Operations

```
read <addr> [len]       Read from CPU memory (hex addr, optional length)
write <addr> <bytes>    Write bytes to memory
load <file> [addr]      Load binary file into memory
dump <addr> <len> <f>   Dump memory range to binary file
buses                   Show current address/data bus states
```

Examples:
```
(6502-dbg) read 0x400 32
(6502-dbg) write 0x400 0x4C 0x00 0x04
(6502-dbg) load program.bin 0x400
(6502-dbg) dump 0x400 0x100 memory.bin
```

### Debugging

```
breakpoint [addr]       Set breakpoint at address or show current
disasm <addr> [lines]   Disassemble memory (basic support)
monitor [dur] [int]     Monitor execution state over time
```

Examples:
```
(6502-dbg) breakpoint 0x500
(6502-dbg) breakpoint          # Show current breakpoint
(6502-dbg) monitor 5000 100    # Monitor for 5 seconds, sample every 100ms
```

## Typical Debugging Workflow

### 1. Load and Run Program

```
(6502-dbg) reset
(6502-dbg) load program.bin 0x400
(6502-dbg) setpc 0x400
(6502-dbg) run
```

### 2. Pause and Inspect

```
(6502-dbg) halt
(6502-dbg) status
(6502-dbg) registers
(6502-dbg) read 0x400 16
```

### 3. Step Through Code

```
(6502-dbg) step_instr
(6502-dbg) step_instr
(6502-dbg) status
```

### 4. Set Breakpoint and Run

```
(6502-dbg) breakpoint 0x500
(6502-dbg) run
# CPU will halt when reaching 0x500
(6502-dbg) status
```

### 5. Modify State and Continue

```
(6502-dbg) setacc 0x42
(6502-dbg) setpc 0x450
(6502-dbg) run
```

## Output Format

### Status Display

```
PC: 0400  A: 00  X: 00  Y: 00  SP: FF  SR: 34 [NV-B-IZC]
Addr Bus: 0400  Data Bus: 0000  Status: RUN
```

### Memory Dump

```
Memory dump from 0400:
0400:  4C 00 04 00 00 00 00 00 00 00 00 00 00 00 00 00  L...............
0410:  00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00  ................
```

### Register Display

```
======================================================================
CPU REGISTERS
======================================================================
PC (Program Counter): 0400
A  (Accumulator):     00
X  (X Register):      00
Y  (Y Register):      00
SP (Stack Pointer):   FF
SR (Status Register): 34  [NV-B-IZC]
======================================================================
```

## Implementation Notes

### For FPGA Developers

The register interface is implemented in `rtl/cpu_debug.sv` and provides:

1. **STATUS register** - Read-only snapshot of CPU state (running, halted, reset, sync, jam)
2. **CONTROL register** - Write-triggered control commands (run, halt, step)
3. **CPU register mirrors** - Read-only copies of PC, A, X, Y, SP, SR
4. **Bus observation** - ADDR_BUS, DATA_BUS, RW_CYCLE for monitoring
5. **Interrupt control** - RST, IRQ, NMI, RDY signal control
6. **Breakpoint** - Hardware breakpoint address (not yet implemented in core)

### Memory Access

CPU memory is directly accessible via xsct at the cpu_mem_base address (default 0x40000000). The debugger reads/writes memory using the standard xsct byte-level access functions, making memory inspection simple and non-intrusive.

## Configuration Options

```bash
./6502_debugger.py --help
```

- `--bitfile` - FPGA bitfile to program
- `--xsa` - Xilinx hardware description file
- `--ps7` - PS7 initialization script
- `--reprogram` - Reprogram FPGA before connecting
- `--base-addr` - Base address of debugger registers (default: 0x42000000)
- `--mem-base` - Base address of CPU memory (default: 0x40000000)

## Troubleshooting

### "Error reading state"
- Ensure FPGA is programmed
- Check xsct connection: `xsct` should be available in PATH
- Verify register addresses match hardware implementation

### Hardware doesn't respond
- Connect JTAG debugger
- Run: `./6502_debugger.py --reprogram`

### Memory read/write issues
- Halt CPU before accessing memory: `halt`
- Verify memory address is within valid range
- Memory is accessed directly via xsct, not through registers

## Future Enhancements

- [ ] Full 6502 disassembler integration
- [ ] Instruction tracing and history
- [ ] Conditional breakpoints
- [ ] Watch points on memory addresses
- [ ] Real-time execution speed monitoring
- [ ] Test script execution
- [ ] State snapshots and restoration
- [ ] Register change notifications
