# 6502 Debugger Quick Reference

## Register Map (from rtl/cpu_debug.sv)

16 x 32-bit registers at base address 0x42000000

| # | Offset | Name | Type | Notes |
|---|--------|------|------|-------|
| 0 | +0x00 | STATUS | RO | Bits: ~halt[0], halt[1], rst_cpu[2], jam[3], sync[4] |
| 1 | +0x04 | CONTROL | WO | Bits: run[0], halt[1], step_cycle[2], step_instr[3] |
| 2 | +0x08 | CPU_PC | RO | Program Counter [15:0] |
| 3 | +0x0C | CPU_ACC | RO | Accumulator [7:0] |
| 4 | +0x10 | CPU_X | RO | X Register [7:0] |
| 5 | +0x14 | CPU_Y | RO | Y Register [7:0] |
| 6 | +0x18 | CPU_SP | RO | Stack Pointer [7:0] |
| 7 | +0x1C | CPU_SR | RO | Status Register [7:0] (NV-BDIZC) |
| 8 | +0x20 | ADDR_BUS | RO | Address Bus [15:0] |
| 9 | +0x24 | DATA_BUS | RO | Data: Read[7:0], Write[15:8] |
| 10 | +0x28 | RW_CYCLE | RO | Write indicator: ~rw[0] |
| 11 | +0x2C | BREAKPOINT | RW | Breakpoint Address [15:0] |
| 12 | +0x30 | IRQ_CTRL | RW | Bits: rst[0], irq[1], nmi[2], rdy[3] |
| 13-15 | +0x34-0x3C | RESERVED | - | - |

## Quick Commands

### Execution Control
```
status              # Show CPU state
halt                # Pause CPU
run                 # Resume CPU
reset               # Reset CPU
step_cycle          # Step one clock
step_instr          # Step one instruction
```

### Register Inspection
```
registers           # Show all CPU registers
setpc 0x400         # Set program counter
setacc 0xFF         # Set accumulator
```

### Memory Operations
```
read 0x400 32       # Read 32 bytes from 0x400
write 0x400 0x4C 0x00 0x04    # Write to memory
load program.bin 0x400        # Load binary file
dump 0x400 0x100 out.bin      # Dump to file
```

### Debugging
```
breakpoint 0x500    # Set breakpoint
monitor 5000 100    # Monitor for 5 seconds
```

## CPU Status Register Format

```
Bit 7 6 5 4 3 2 1 0
    N V - B D I Z C

N = Negative flag
V = Overflow flag
B = Break flag
D = Decimal mode
I = Interrupt disable
Z = Zero flag
C = Carry flag
```

## Typical Workflow

```bash
# Connect to hardware
./6502_debugger.py

# At debugger prompt:
reset
load program.bin 0x400
setpc 0x400
run

# ... CPU executes ...

halt
registers           # Check state
read 0x400 16       # Inspect memory
```

## Hardware Breakpoint

The BREAKPOINT register [11] holds an address for hardware breakpoint support. Currently, the core does not implement this, but the register is provided for future use:

```
breakpoint 0x500    # Set address in register
# When implemented in hardware, CPU will halt when PC reaches 0x500
```

## Signal Control (IRQ_CTRL Register)

```
Bit 0 (RST):   Write 1 to hold CPU in reset (write 0 to release)
Bit 1 (IRQ):   Set interrupt request signal level
Bit 2 (NMI):   Set non-maskable interrupt signal level  
Bit 3 (RDY):   Set ready signal level (normally 1)
```

Example - Hold CPU in reset:
```
# Write 0x01 to IRQ_CTRL register to assert RST
# Write 0x00 to release CPU from reset
```

## Memory Map

```
0x40000000 - 0x41FFFFFF    CPU Memory (32 MB) - directly accessible via xsct
0x42000000 - 0x4200003C    Debug Registers (16 x 32-bit)
```

## Notes

- All numeric arguments use hexadecimal (prefix with 0x or just use hex digits)
- CPU registers (A, X, Y, SP, SR, PC) are READ-ONLY from debugger
  (PC can be set via setpc command, but others are captured state only)
- Memory access is direct via xsct, not through registers
- Control register writes are edge-triggered (write bit pattern to trigger action)
