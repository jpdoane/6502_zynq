# 6502 FPGA Debugger - Complete Documentation Index

## Overview

A comprehensive interactive debugger for your 6502 FPGA design on Zynq, providing real-time CPU control, memory inspection, and debugging features through a Python interactive shell.

**Repository:** This project (6502_zynq)  
**Main Script:** `6502_debugger.py` (612 lines, fully commented)  
**Hardware:** `rtl/cpu_debug.sv` (register definitions)  
**Interface:** xsct via `zynq_tools/xsct_utils.py`

---

## Documentation Files

### 1. **DEBUGGER_README.md** (Primary Documentation)
   - **Purpose:** Complete user guide and reference
   - **Contents:**
     - Quick start instructions
     - Full register map with bit definitions
     - Register layout table
     - All interactive commands with examples
     - Typical debugging workflows
     - Output format examples
     - Implementation notes for hardware
     - Configuration options
     - Troubleshooting guide
   - **Length:** ~300 lines
   - **Best For:** Learning how to use the debugger, full reference

### 2. **DEBUGGER_QUICK_REF.md** (Quick Reference)
   - **Purpose:** One-page command and register summary
   - **Contents:**
     - Condensed register table
     - Quick command list
     - CPU status register bit layout
     - Memory map
     - Control signal reference
     - Typical workflow example
   - **Length:** ~150 lines
   - **Best For:** Quick lookup while debugging, command reference

### 3. **DEBUGGER_IMPLEMENTATION.md** (Technical Details)
   - **Purpose:** Implementation details for developers
   - **Contents:**
     - Register map from actual hardware
     - Design decisions and rationale
     - Usage examples with code
     - Hardware requirements
     - Register interpretation in code
     - Architecture diagram
     - Testing procedures
     - Future enhancements
     - Troubleshooting technical issues
   - **Length:** ~400 lines
   - **Best For:** Understanding implementation, integrating with hardware

### 4. **DEBUGGER_INDEX.md** (This File)
   - **Purpose:** Navigation guide to all documentation
   - **Contents:** Cross-references, quick navigation

---

## Quick Start

```bash
# Make sure FPGA is programmed and connected

./6502_debugger.py

# At the interactive prompt:
(6502-dbg) status              # Check CPU state
(6502-dbg) load program.bin    # Load a program
(6502-dbg) run                 # Execute
(6502-dbg) halt                # Pause
(6502-dbg) help                # Show all commands
```

---

## File Structure

```
6502_zynq/
├── 6502_debugger.py                    ← Main debugger application
├── zynq_tools/
│   └── xsct_utils.py                  ← xsct interface (existing)
├── rtl/
│   └── cpu_debug.sv                   ← Hardware register definitions
├── DEBUGGER_README.md                  ← Full documentation (START HERE)
├── DEBUGGER_QUICK_REF.md               ← Quick reference card
├── DEBUGGER_IMPLEMENTATION.md          ← Technical/implementation guide
└── DEBUGGER_INDEX.md                   ← This file
```

---

## Register Map Overview

From `rtl/cpu_debug.sv`: 16 x 32-bit registers at 0x42000000

| Reg | Offset | Name | Access | Purpose |
|-----|--------|------|--------|---------|
| 0 | +0x00 | STATUS | RO | CPU state (running, halted, reset, sync, jam) |
| 1 | +0x04 | CONTROL | WO | Run/halt/step commands (edge-triggered) |
| 2-7 | +0x08-0x1C | CPU_PC, ACC, X, Y, SP, SR | RO | CPU register snapshots |
| 8-10 | +0x20-0x28 | ADDR_BUS, DATA_BUS, RW_CYCLE | RO | Bus observation |
| 11-12 | +0x2C-0x30 | BREAKPOINT, IRQ_CTRL | RW | Debugging control |

**Memory Layout:**
- `0x40000000 - 0x41FFFFFF`: CPU Memory (32 MB, directly accessible)
- `0x42000000 - 0x4200003C`: Debug Registers

---

## Command Categories

### CPU Control
```
status              # Show CPU state
reset               # Reset CPU
run                 # Resume execution
halt                # Pause execution
step_cycle          # Single-step clock
step_instr          # Single-step instruction
```

### Register Inspection
```
registers           # Show all CPU registers
buses               # Show bus states
```

### Memory Operations
```
read <addr> [len]   # Read from memory
write <addr> <b>... # Write to memory
load <file> [addr]  # Load binary file
dump <addr> <len> <f> # Dump to file
```

### Debugging
```
breakpoint [addr]   # Set/show breakpoint
monitor [dur] [int] # Monitor execution
disasm <addr>       # Disassemble (basic)
```

For detailed help: `help <command>` in the debugger

---

## Common Workflows

### Load and Run a Program
```bash
./6502_debugger.py
(6502-dbg) reset
(6502-dbg) load program.bin 0x0000
(6502-dbg) run
(6502-dbg) monitor 10000  # Monitor for 10 seconds
(6502-dbg) halt
(6502-dbg) registers
```

### Single-Step Through Code
```
(6502-dbg) reset
(6502-dbg) load test.bin 0x0400
(6502-dbg) setpc 0x0400
(6502-dbg) step_instr
(6502-dbg) step_instr
(6502-dbg) status
(6502-dbg) read 0x0400 16
```

### Memory Inspection
```
(6502-dbg) read 0x0000 256     # Dump first 256 bytes
(6502-dbg) dump 0x0000 0x100 memory.bin
(6502-dbg) write 0x0400 0x4C 0x00 0x04   # Write JMP $0400
```

### Hardware-Level Debugging
```
(6502-dbg) halt
(6502-dbg) status              # Check JAM, SYNC, etc.
(6502-dbg) buses               # Monitor address/data bus
(6502-dbg) monitor 5000 100    # Sample every 100ms
```

---

## Hardware Integration Checklist

- [ ] `rtl/cpu_debug.sv` module instantiated in top design
- [ ] Debug registers connected to AXI slave at 0x42000000
- [ ] CPU memory accessible via xsct at 0x40000000
- [ ] FPGA programmed with correct bitfile
- [ ] xsct hw_server running and connected
- [ ] All signals properly named in debug.xdc

---

## FAQ

**Q: How do I load a program?**
```
(6502-dbg) load program.bin 0x0000
```

**Q: Can I modify CPU registers?**  
CPU registers (A, X, Y, SP, SR) are read-only snapshots. Modify them by running code on the CPU or adding writable register mirrors.

**Q: How do I set a breakpoint?**
```
(6502-dbg) breakpoint 0x1000
(6502-dbg) run
# CPU will halt when PC reaches 0x1000 (if implemented in hardware)
```

**Q: How do I reset the CPU?**
```
(6502-dbg) reset
```

**Q: Can I monitor execution?**
```
(6502-dbg) run
(6502-dbg) monitor 5000 100  # Monitor for 5 seconds, sample every 100ms
```

**Q: How do I dump memory?**
```
(6502-dbg) dump 0x0000 0x1000 memory.bin
```

---

## Status Register Bit Layout

```
Bit   7   6   5   4   3   2   1   0
      ~h  h  rst jam syn  -   -   -
      
Bit 0: ~halt    (1 = CPU running)
Bit 1: halt     (1 = CPU halted)
Bit 2: rst_cpu  (1 = CPU in reset)
Bit 3: jam      (1 = CPU jam condition)
Bit 4: sync     (1 = Opcode fetch cycle)
```

---

## CPU Status Register (SR) Bit Layout

6502 standard status register:

```
Bit   7   6   5   4   3   2   1   0
      N   V   -   B   D   I   Z   C
      
N = Negative
V = Overflow
B = Break
D = Decimal
I = Interrupt Disable
Z = Zero
C = Carry
```

---

## Control Register Write Protocol

Write any combination of bits to trigger actions:

```
Bit 0: 1 = RUN          (Resume execution)
Bit 1: 1 = HALT         (Pause execution)
Bit 2: 1 = STEP_CYCLE   (Step one clock)
Bit 3: 1 = STEP_INSTR   (Step one instruction)
```

Examples:
```python
write_register(1, 0x01)  # RUN
write_register(1, 0x02)  # HALT
write_register(1, 0x04)  # STEP_CYCLE
write_register(1, 0x08)  # STEP_INSTR
```

---

## Performance Considerations

- **Register reads:** ~10-50ms via xsct (includes roundtrip latency)
- **Memory reads:** ~1-5ms per byte for sequential access
- **CPU cycles:** ~10ns typical
- **Control latency:** ~100-500ns from write to CPU response

For real-time analysis, use the hardware breakpoint or `monitor` command.

---

## Troubleshooting Guide

### Debugger Won't Connect
- Check xsct is running: `xsct` in terminal
- Verify FPGA is programmed
- Check JTAG connection

### Register Reads Return Garbage
- Verify register addresses: see DEBUGGER_README.md
- Check `rtl/cpu_debug.sv` is instantiated
- Confirm AXI slave address mapping

### CPU Doesn't Respond to Commands
- Verify CONTROL register writes reach hardware
- Check debug_wflag[1] is connected properly
- Ensure halt output is used in hardware

### Memory Operations Fail
- Halt CPU before accessing memory: `halt`
- Verify memory base address (default 0x40000000)
- Check AXI slave supports byte access

---

## Related Files

- `cpu_test.py` - Original simple test harness
- `rtl/cpu_debug.sv` - Hardware debugger module
- `zynq_tools/xsct_utils.py` - xsct interface library

---

## Document Reading Guide

**For Quick Start:**
1. Read this file (DEBUGGER_INDEX.md)
2. Jump to "Quick Start" section
3. Reference DEBUGGER_QUICK_REF.md while debugging

**For Learning:**
1. Read DEBUGGER_README.md cover to cover
2. Try examples in "Typical Debugging Workflow" section
3. Keep DEBUGGER_QUICK_REF.md handy

**For Integration/Debugging Hardware:**
1. Read DEBUGGER_IMPLEMENTATION.md technical section
2. Reference "Architecture Overview" diagram
3. Follow "Hardware Integration Checklist"

**For Specific Topics:**
- **Register definitions:** → DEBUGGER_README.md, section "Register Map"
- **Commands:** → DEBUGGER_QUICK_REF.md or DEBUGGER_README.md section "Interactive Commands"
- **Workflows:** → DEBUGGER_README.md section "Typical Debugging Workflow"
- **Implementation:** → DEBUGGER_IMPLEMENTATION.md
- **Hardware:** → rtl/cpu_debug.sv and DEBUGGER_IMPLEMENTATION.md section "Architecture Overview"

---

## Version Information

- **Debugger Version:** 1.0
- **Hardware Interface:** rtl/cpu_debug.sv
- **Python Version:** 3.6+
- **Dependencies:** xsct (Xilinx), Python 3
- **Date Created:** July 2, 2026

---

## Support

For issues or questions:
1. Check DEBUGGER_README.md "Troubleshooting" section
2. Review DEBUGGER_IMPLEMENTATION.md technical notes
3. Verify hardware connections with debug.xdc
4. Check rtl/cpu_debug.sv register definitions

---

**Last Updated:** July 2, 2026  
**Maintained By:** OpenCode (autogenerated debugger framework)
