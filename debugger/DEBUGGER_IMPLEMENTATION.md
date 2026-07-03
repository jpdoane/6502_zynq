# 6502 Debugger Implementation Summary

## Files Created

### 1. `6502_debugger.py` - Main Debugger Application
Complete interactive debugger for the 6502 FPGA design. Features:

- **CPU Control**: run, halt, step (cycle/instruction), reset
- **State Inspection**: View all CPU registers, buses, status flags
- **Memory Operations**: Read, write, load files, dump to files
- **Debugging Features**: Breakpoint support, execution monitoring

### 2. `DEBUGGER_README.md` - Full Documentation
Comprehensive guide including:
- Register map reference
- Complete command reference with examples
- Typical debugging workflows
- Troubleshooting guide
- Configuration options

### 3. `DEBUGGER_QUICK_REF.md` - Quick Reference Card
One-page summary of:
- Register definitions
- Quick command reference
- CPU status register bit definitions
- Memory map
- Example workflows

## Register Map (from rtl/cpu_debug.sv)

The debugger uses the 16-register interface defined in your hardware:

```
Base: 0x42000000 (16 x 32-bit registers)

[0]  STATUS      (RO) - CPU state flags
[1]  CONTROL     (WO) - Control commands (edge-triggered)
[2]  CPU_PC      (RO) - Program Counter
[3]  CPU_ACC     (RO) - Accumulator
[4]  CPU_X       (RO) - X Register  
[5]  CPU_Y       (RO) - Y Register
[6]  CPU_SP      (RO) - Stack Pointer
[7]  CPU_SR      (RO) - Status Register (NV-BDIZC)
[8]  ADDR_BUS    (RO) - Address Bus
[9]  DATA_BUS    (RO) - Data Bus (read/write)
[10] RW_CYCLE    (RO) - Write cycle indicator
[11] BREAKPOINT  (RW) - Breakpoint address
[12] IRQ_CTRL    (RW) - Interrupt/reset control
[13-15] RESERVED
```

## Key Design Decisions

### Memory Access
CPU memory is accessed directly via xsct (not through registers):
- Uses standard `xsct.read('b', addr)` and `xsct.write('b', addr, data)`
- Avoids cluttering register space with indirect access
- Provides direct, non-intrusive memory inspection

### Register Read-Only Design
Most CPU registers (PC, A, X, Y, SP, SR) are read-only:
- These are snapshots of live CPU state captured at read time
- No modification needed for most debugging operations
- If register modification is needed, add writable mirrors or implement via instruction injection

### Edge-Triggered Control
CONTROL register writes are edge-triggered (via debug_wflag[1] in hardware):
- Simple protocol: write bit pattern to trigger action
- Bit 0 = RUN, Bit 1 = HALT, Bit 2 = STEP_CYCLE, Bit 3 = STEP_INSTR
- Write any value with bit set to trigger that action

### Interrupt Control
IRQ/NMI/RDY/RST signals are controlled via IRQ_CTRL register:
- Bit 0: RST - Write 1 to assert reset, 0 to release
- Bit 1: IRQ - Set interrupt request level
- Bit 2: NMI - Set non-maskable interrupt level
- Bit 3: RDY - Set ready signal level

## Usage Examples

### Basic Execution Control

```bash
./6502_debugger.py

(6502-dbg) status
(6502-dbg) reset
(6502-dbg) load program.bin 0x400
(6502-dbg) run
(6502-dbg) halt
(6502-dbg) registers
```

### Single Stepping

```
(6502-dbg) reset
(6502-dbg) load program.bin 0x400
(6502-dbg) setpc 0x400
(6502-dbg) step_instr
(6502-dbg) step_instr
(6502-dbg) registers
```

### Memory Inspection

```
(6502-dbg) read 0x0000 256      # Read first 256 bytes
(6502-dbg) dump 0x0000 0x100 mem.bin
(6502-dbg) write 0x400 0x4C 0x00 0x04  # JMP $0400
```

### Hardware-Level Debugging

```
(6502-dbg) monitor 5000 100     # Monitor for 5 seconds, sample every 100ms
(6502-dbg) halt                 # Pause
(6502-dbg) buses                # Show current bus states
(6502-dbg) status               # Show current state including SYNC, JAM, etc.
```

## Implementation Notes

### Hardware Requirements

The debugger assumes your `rtl/cpu_debug.sv` module is instantiated and connected to:
- AXI master for register access (at 0x42000000)
- CPU core with all required signals exposed
- Memory accessible via xsct at 0x40000000

### Register Interface via AXI

The debugger uses `xsct.read32()` and `xsct.write32()` which issue AXI transactions to:
- Memory addresses 0x42000000 - 0x4200003C for register access
- Memory addresses 0x40000000+ for CPU memory

Your top-level design should bridge these addresses to the appropriate modules.

### Status Register Interpretation

```python
status = read_register(0)
running = (status >> 0) & 1  # ~halt
halted = (status >> 1) & 1   # halt
reset = (status >> 2) & 1    # rst_cpu
jam = (status >> 3) & 1      # jam condition
sync = (status >> 4) & 1     # instruction sync
```

### Control Register Write

```python
# Resume execution
write_register(1, 0x01)  # RUN bit [0]

# Pause execution
write_register(1, 0x02)  # HALT bit [1]

# Single-step clock
write_register(1, 0x04)  # STEP_CYCLE bit [2]

# Single-step instruction
write_register(1, 0x08)  # STEP_INSTR bit [3]
```

## Testing the Debugger

To verify the debugger works with your hardware:

```bash
# With FPGA programmed and connected
./6502_debugger.py

# Try these commands:
(6502-dbg) status
PC: 0000  A: 00  X: 00  Y: 00  SP: FF  SR: 00 [--------]
Addr Bus: 0000  Data Bus: 0000  Status: HALT

# Load a test program
(6502-dbg) load roms/6502_functional_test.bin 0x0000

# Run it
(6502-dbg) run

# Monitor execution
(6502-dbg) monitor 10000 500    # Monitor for 10 seconds

# Halt and check state
(6502-dbg) halt
(6502-dbg) registers
```

## Future Enhancements

Potential improvements to the debugger or hardware:

1. **CPU Register Write Support** - Add writable mirrors of A, X, Y, SP, SR
2. **Breakpoint Implementation** - Implement BREAKPOINT register [11] in core
3. **Instruction Tracing** - Log all instructions executed
4. **Memory Watch Points** - Break on memory access to specific addresses
5. **Script Execution** - Load and run test scripts
6. **Cycle Counting** - Track total cycles and instruction timing
7. **Better Disassembly** - Integrate full 6502 disassembler

## Troubleshooting

### Register reads return garbage
- Verify FPGA is programmed with correct bitfile
- Check xsct connection is active
- Confirm register addresses in debugger match hardware

### CPU doesn't respond to control commands
- Ensure debug_wflag[1] is properly connected in AXI slave
- Verify CONTROL register writes are reaching hardware
- Check that halt signal is connected from cpu_debug module output

### Memory reads fail
- Verify CPU memory is mapped at 0x40000000
- Check AXI slave supports byte-level access
- Try reading from a known location (e.g., stack area 0x0100+)

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                      Python Debugger                        │
│                   (6502_debugger.py)                        │
│                                                              │
│  Interactive Shell (cmd.Cmd)                               │
│  ├─ CPU Control (reset, run, halt, step)                  │
│  ├─ Memory Operations (read, write, load, dump)           │
│  ├─ Register Inspection (status, registers, buses)        │
│  └─ Debugging (breakpoint, monitor)                       │
└──────────────────┬──────────────────────────────────────────┘
                   │ xsct (xsct_utils.py)
                   │ ├─ read32/write32 (AXI transactions)
                   │ └─ read/write (byte-level AXI)
                   │
        ┌──────────┴──────────────┐
        │                         │
        v                         v
┌─────────────────────┐   ┌──────────────────────┐
│  Debug Registers    │   │   CPU Memory (32MB)  │
│  (0x42000000)       │   │   (0x40000000)       │
│                     │   │                      │
│ [0] STATUS          │   │ Directly accessible  │
│ [1] CONTROL         │   │ via xsct             │
│ [2] CPU_PC          │   │                      │
│ ...                 │   │                      │
│ [12] IRQ_CTRL       │   │                      │
└──────────┬──────────┘   └──────────┬───────────┘
           │                          │
           └──────────┬───────────────┘
                      │ AXI Slave Interface
                      │
        ┌─────────────┴─────────────┐
        │   Zynq Processing System  │
        │   (PS7)                   │
        └───────────────────────────┘
                      │
        ┌─────────────┴─────────────┐
        │  FPGA Programmable Logic  │
        │                           │
        │  ┌──────────────────────┐ │
        │  │   cpu_debug.sv       │ │
        │  │                      │ │
        │  │  ┌────────────────┐  │ │
        │  │  │  6502 Core     │  │ │
        │  │  └────────────────┘  │ │
        │  │                      │ │
        │  │  ┌────────────────┐  │ │
        │  │  │  SDRAM Control │  │ │
        │  │  └────────────────┘  │ │
        │  └──────────────────────┘ │
        │                           │
        └───────────────────────────┘
```

## Files Modified/Created

- ✅ `6502_debugger.py` - Created (comprehensive debugger)
- ✅ `DEBUGGER_README.md` - Created (detailed documentation)
- ✅ `DEBUGGER_QUICK_REF.md` - Created (quick reference)
- ✅ `DEBUGGER_IMPLEMENTATION.md` - This file

## Next Steps

1. Test debugger with your FPGA design
2. Verify all register addresses and signals are correct
3. Add any missing register definitions or hardware modifications
4. Extend with additional debugging features as needed
5. Create test scripts for automated debugging workflows
