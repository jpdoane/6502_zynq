#!/usr/bin/env python3
"""
6502 FPGA Debugger - Interactive debugging tool for 6502 hardware design on Zynq

Provides interactive control and inspection of CPU state, memory, and execution flow.

AI was used to generate the initial template for the debugger tool.
"""

import argparse
import cmd
import os
import time
from typing import Optional, List, Tuple

from xsct_utils import Xsct


# =============================================================================
# Register Map Definition (from rtl/cpu_debug.sv)
# =============================================================================
"""
6502 DEBUGGER REGISTER MAP (16 x 32-bit registers)

Base Address: 0x42000000 (configurable)
CPU Memory: 0x40000000 - 0x42000000 (directly accessible via xsct)

REGISTER DEFINITIONS (offsets in 32-bit words, multiply by 4 for byte address):

[0] STATUS Register (RO) @ 0x42000000
    [0]     ~halt (running flag, active high)
    [1]     halt (halted flag, active high)
    [2]     rst_cpu (CPU in reset)
    [3]     jam (CPU jam condition)
    [4]     sync (instruction sync, indicates opcode fetch)
    [5-31]  Reserved

[1] CONTROL Register (WO) @ 0x42000004
    [0]     RUN (write 1 to resume CPU execution)
    [1]     HALT (write 1 to pause CPU)
    [2]     STEP_CYCLE (write 1 to step one clock cycle)
    [3]     STEP_INSTR (write 1 to step one instruction)
    [4-31]  Reserved
    Note: Writes trigger on debug_wflag[1]

[2] CPU_PC Register (RO) @ 0x42000008
    [15:0]  Program Counter (16-bit)
    [31:16] Reserved

[3] CPU_ACC Register (RO) @ 0x4200000C
    [7:0]   Accumulator (A register)
    [31:8]  Reserved

[4] CPU_X Register (RO) @ 0x42000010
    [7:0]   X Index Register
    [31:8]  Reserved

[5] CPU_Y Register (RO) @ 0x42000014
    [7:0]   Y Index Register
    [31:8]  Reserved

[6] CPU_SP Register (RO) @ 0x42000018
    [7:0]   Stack Pointer (S register)
    [31:8]  Reserved

[7] CPU_P Register (RO) @ 0x4200001C
    [7:0]   Processor Status Register (flags: NV-BDIZC)
            bit 0: C (Carry)
            bit 1: Z (Zero)
            bit 2: I (Interrupt Disable)
            bit 3: D (Decimal Mode)
            bit 4: B (Break)
            bit 5: - (unused)
            bit 6: V (Overflow)
            bit 7: N (Negative)
    [31:8]  Reserved

[8] ADDR_BUS Register (RO) @ 0x42000020
    [15:0]  Current address bus value
    [31:16] Reserved

[9] DATA_BUS Register (RO) @ 0x42000024
    [7:0]   Data Read (from memory)
    [15:8]  Data Write (to memory)
    [31:16] Reserved

[10] RW_CYCLE Register (RO) @ 0x42000028
    [0]     ~rw (write cycle indicator: 1=write, 0=read)
    [31:1]  Reserved

[11] BREAKPOINT Register (RW) @ 0x4200002C
    [15:0]  Breakpoint address (0=disabled)
    [31:16] Reserved

[12] IRQ_CTRL Register (RW) @ 0x42000030
    [0]     RST (write 1 to reset CPU)
    [1]     IRQ (Interrupt Request signal)
    [2]     NMI (Non-Maskable Interrupt signal)
    [3]     RDY (Ready signal)
    [4-31]  Reserved

[13-15] RESERVED @ 0x42000034-0x4200003C

MEMORY MAP:
  0x40000000 - 0x41FFFFFF: CPU Memory (32 MB, directly accessible)
  0x42000000 - 0x4200003C: CPU Debug Registers (16 x 32-bit)
"""


class CPUState:
    """Current CPU state snapshot"""
    def __init__(self):
        self.pc = 0
        self.acc = 0
        self.x = 0
        self.y = 0
        self.sp = 0
        self.sr = 0
        self.addr_bus = 0
        self.data_bus = 0
        self.status = 0
        self.running = False
        self.halted = False
        self.in_reset = False
        self.rw_cycle = False
        self.cycle_in_progress = False

    def __str__(self) -> str:
        sr_str = self._format_sr()
        return (
            f"PC: {self.pc:04X}  A: {self.acc:02X}  X: {self.x:02X}  Y: {self.y:02X}  "
            f"SP: {self.sp:02X}  P: {self.sr:02X} [{sr_str}]\n"
            f"Addr Bus: {self.addr_bus:04X}  Data Bus ({'W' if self.rw_cycle else 'R'}): {self.data_bus:02X}\n"
            f"Status: {'RUN' if self.running else 'HALT'} {'RESET' if self.in_reset else ''}"
        )

    def _format_sr(self) -> str:
        """Format status register as NV-BDIZC"""
        flags = ''
        flags += 'N' if self.sr & 0x80 else '-'
        flags += 'V' if self.sr & 0x40 else '-'
        flags += '-'
        flags += 'B' if self.sr & 0x10 else '-'
        flags += 'D' if self.sr & 0x08 else '-'
        flags += 'I' if self.sr & 0x04 else '-'
        flags += 'Z' if self.sr & 0x02 else '-'
        flags += 'C' if self.sr & 0x01 else '-'
        return flags


class CPU6502Debugger(cmd.Cmd):
    """Interactive 6502 debugger"""

    intro = """
╔═══════════════════════════════════════════════════════════════════════════╗
║                    6502 FPGA Debugger                                     ║
║                                                                           ║
║  Type 'help' for available commands, 'help <cmd>' for detailed help       ║
╚═══════════════════════════════════════════════════════════════════════════╝
"""

    prompt = "(6502-dbg) "

    def __init__(self, xsct: Xsct, reg_addr: int = 0x42000000, cpu_mem_base: int = 0x40000000):
        super().__init__()
        self.xsct = xsct
        self.base = reg_addr
        self.cpu_mem_base = cpu_mem_base
        self.state = CPUState()
        self.last_pc = 0
        self.breakpoint = 0
        self.history = []
        self.histfile = os.path.expanduser('~/.6502_dbg_history')

        # Register offsets (in bytes, as used by xsct.read32/write32)
        # These correspond to register indices [0-15] in cpu_debug.sv
        self.REG_STATUS = 0x00      # [0]  RO - status flags
        self.REG_CONTROL = 0x04     # [1]  WO - run/halt/step commands
        self.REG_PC = 0x08          # [2]  RO - program counter
        self.REG_ACC = 0x0C         # [3]  RO - accumulator
        self.REG_X = 0x10           # [4]  RO - X register
        self.REG_Y = 0x14           # [5]  RO - Y register
        self.REG_SP = 0x18          # [6]  RO - stack pointer
        self.REG_P = 0x1C          # [7]  RO - status register
        self.REG_ADDR_BUS = 0x20    # [8]  RO - address bus
        self.REG_DATA_BUS = 0x24    # [9]  RO - data bus (read/write)
        self.REG_RW_CYCLE = 0x28    # [10] RO - write cycle indicator
        self.REG_BREAKPOINT = 0x2C  # [11] RW - breakpoint address
        self.REG_IRQ_CTRL = 0x30    # [12] RW - interrupt control
        self.REG_JUMP = 0x34        # [13] RW - jump to PC

        # Control bits (CONTROL register [1])
        self.CTRL_RUN = 1 << 0          # Resume execution
        self.CTRL_HALT = 1 << 1         # Pause execution
        self.CTRL_STEP_CYCLE = 1 << 2   # Step one clock cycle
        self.CTRL_STEP_INSTR = 1 << 3   # Step one instruction

        self.aliases = {
            'c': self.do_run,
            'x': self.do_halt,
            's': self.do_stepi,
            'n': self.do_stepc,
            'b': self.do_breakpoint,
            'j': self.do_jump,
            'q': self.do_exit,
            'h': self.do_help
        }

        print("Connecting to hardware...")
        self.refresh_state()
        print("Ready!")

    # 1. Intercept input to check for aliases
    def default(self, line):
        cmd_name, space, args = line.partition(' ')
        if cmd_name in self.aliases:
            # Execute the mapped function with any arguments passed
            return self.aliases[cmd_name](args)
        else:
            # Fall back to default unrecognized command behavior
            super().default(line)

    def _read_reg(self, offset: int) -> int:
        return self.xsct.read32(self.base + offset)

    def _write_reg(self, offset: int, value: int):
        self.xsct.write32(self.base + offset, value)

    def _read_mem(self, addr: int) -> int:
        return self.xsct.read('b', self.cpu_mem_base + addr) & 0xFF

    def _write_mem(self, addr: int, value: int):
        self.xsct.write('b', self.cpu_mem_base + addr, value & 0xFF)

    def _read_mem_block(self, addr: int, length: int) -> List[int]:
        return self.xsct.read_block(self.cpu_mem_base + addr, length)

    def _write_mem_block(self, addr: int, data: List[int]):
        self.xsct.write_block(self.cpu_mem_base + addr, data)

    def refresh_state(self):
        """Refresh CPU state from hardware"""
        try:
            status = self._read_reg(self.REG_STATUS)
            self.state.status = status
            self.state.pc = self._read_reg(self.REG_PC) & 0xFFFF
            self.state.acc = self._read_reg(self.REG_ACC) & 0xFF
            self.state.x = self._read_reg(self.REG_X) & 0xFF
            self.state.y = self._read_reg(self.REG_Y) & 0xFF
            self.state.sp = self._read_reg(self.REG_SP) & 0xFF
            self.state.sr = self._read_reg(self.REG_P) & 0xFF
            self.state.addr_bus = self._read_reg(self.REG_ADDR_BUS) & 0xFFFF
            data_bus = self._read_reg(self.REG_DATA_BUS)
            self.state.data_bus_r = data_bus & 0xFF
            self.state.data_bus_w = (data_bus >> 16) & 0xFF
            rw = self._read_reg(self.REG_RW_CYCLE)
            self.state.rw_cycle = bool(rw & 0x01)
            self.state.data_bus = self.state.data_bus_w if self.state.rw_cycle else self.state.data_bus_r

            # STATUS register format from cpu_debug.sv:
            # [0] ~halt (running), [1] halt, [2] rst_cpu, [3] jam, [4] sync
            self.state.running = bool(status & 0x01)      # ~halt bit
            self.state.halted = bool(status & 0x02)       # halt bit
            self.state.in_reset = bool(status & 0x04)     # rst_cpu bit
        except Exception as e:
            print(f"Error reading state: {e}")

    def do_status(self, args = None):
        """Show current CPU state"""
        self.refresh_state()
        print(f"\n{self.state}\n")

    def do_reset(self, args):
        """Reset the CPU"""
        print("Resetting CPU...")
        self._write_reg(self.REG_IRQ_CTRL, 0x01)  # Set RST bit [0]
        time.sleep(0.1)
        self._write_reg(self.REG_IRQ_CTRL, 0x00)  # clear RST bit [0]
        time.sleep(0.1)
        self.do_status()

    def do_run(self, args):
        """Resume CPU execution"""
        print("Running...")
        self._write_reg(self.REG_CONTROL, self.CTRL_RUN)
        self.state.running = True

    def do_halt(self, args):
        """Halt CPU execution"""
        print("Halting CPU...")
        self._write_reg(self.REG_CONTROL, self.CTRL_HALT)
        time.sleep(0.05)
        self.do_status()

    def do_stepc(self, args):
        """Single-step one clock cycle"""
        self._write_reg(self.REG_CONTROL, self.CTRL_STEP_CYCLE)
        time.sleep(0.01)
        self.do_status()

    def do_stepi(self, args):
        """Single-step one instruction"""
        self._write_reg(self.REG_CONTROL, self.CTRL_STEP_INSTR)
        time.sleep(0.05)
        self.do_status()

    def do_jump(self, args):
        """Jump to PC"""
        try:
            pc = int(args, 16)
            print(f'Jumping to {pc:04X}...')
            self._write_reg(self.REG_JUMP, pc)
            time.sleep(0.05)
            self.do_status()
        except ValueError:
            print("Error: Invalid address format")


    def do_setpc(self, args):
        """Set program counter: setpc <hex_addr>
        
        Note: This command modifies PC by jumping. The CPU registers (A, X, Y, SP, P)
        are read-only from the debugger as they reflect the live CPU state.
        """
        try:
            addr = int(args, 16)
            if addr > 0xFFFF:
                print("Error: PC must be 16-bit (0x0000-0xFFFF)")
                return
            self._write_reg(self.REG_PC, addr)
            self.refresh_state()
            print(f"PC set to {self.state.pc:04X}")
        except ValueError:
            print("Error: Invalid address format")

    def do_setacc(self, args):
        """Set accumulator: setacc <hex_value>
        
        Note: CPU registers (A, X, Y, SP, P) are read-only from the debugger.
        This command is provided for reference but will not modify the hardware.
        To modify CPU state, you would need to step the CPU or add writable registers.
        """
        print("Note: CPU registers (A, X, Y, SP, P) are read-only in this hardware design.")
        print("      Modify registers by running code on the CPU, not via debugger.")

    def do_setx(self, args):
        """Set X register: setx <hex_value>
        
        Note: CPU registers are read-only (see setacc for details).
        """
        print("Note: CPU registers are read-only in this hardware design.")

    def do_sety(self, args):
        """Set Y register: sety <hex_value>
        
        Note: CPU registers are read-only (see setacc for details).
        """
        print("Note: CPU registers are read-only in this hardware design.")

    def do_setsp(self, args):
        """Set stack pointer: setsp <hex_value>
        
        Note: CPU registers are read-only (see setacc for details).
        """
        print("Note: CPU registers are read-only in this hardware design.")

    def do_setsr(self, args):
        """Set status register: setsr <hex_value>
        
        Note: CPU registers are read-only (see setacc for details).
        """
        print("Note: CPU registers are read-only in this hardware design.")

    def do_read(self, args):
        """Read from CPU memory: read <addr> [length]"""
        try:
            parts = args.split()
            if not parts:
                print("Usage: read <addr> [length]")
                return
            addr = int(parts[0], 16)
            length = int(parts[1], 16) if len(parts) > 1 else 16
            if addr > 0xFFFF or length > 0x100:
                print("Error: Address/length out of range")
                return

            data = self._read_mem_block(addr, length)
            print(f"\nMemory dump from {addr:04X}:")
            for i in range(0, len(data), 16):
                hex_str = ' '.join(f'{b:02X}' for b in data[i:i+16])
                ascii_str = ''.join(chr(b) if 32 <= b < 127 else '.' for b in data[i:i+16])
                print(f"{addr + i:04X}:  {hex_str:<48}  {ascii_str}")
            print()
        except ValueError:
            print("Error: Invalid address/length format")

    def do_write(self, args):
        """Write to CPU memory: write <addr> <bytes...>"""
        try:
            parts = args.split()
            if len(parts) < 2:
                print("Usage: write <addr> <bytes...>")
                print("Example: write 0x400 0x4C 0x00 0x04")
                return
            addr = int(parts[0], 16)
            data = [int(b, 16) for b in parts[1:]]
            self._write_mem_block(addr, data)
            print(f"Wrote {len(data)} bytes to {addr:04X}")
        except ValueError:
            print("Error: Invalid address or byte format")

    def do_load(self, args):
        """Load binary file to CPU memory: load <filename> [addr]"""
        try:
            parts = args.split()
            if not parts:
                print("Usage: load <filename> [addr]")
                return
            filename = parts[0]
            addr = int(parts[1], 16) if len(parts) > 1 else 0x0

            if not os.path.exists(filename):
                print(f"Error: File not found: {filename}")
                return

            self.xsct.write_file(addr + self.cpu_mem_base, filename)
            print(f"Loaded {filename} to {addr:04X}")
        except ValueError as e:
            print(f"Error: {e}")

    def do_dump(self, args):
        """Dump memory to file: dump <addr> <length> <filename>"""
        try:
            parts = args.split()
            if len(parts) < 3:
                print("Usage: dump <addr> <length> <filename>")
                return
            addr = int(parts[0], 16)
            length = int(parts[1], 16)
            filename = ' '.join(parts[2:])

            data = self._read_mem_block(addr, length)
            with open(filename, 'wb') as f:
                f.write(bytes(data))
            print(f"Dumped {len(data)} bytes from {addr:04X} to {filename}")
        except ValueError as e:
            print(f"Error: {e}")

    def do_breakpoint(self, args):
        """Set breakpoint: breakpoint <addr> or show current breakpoint"""
        if not args:
            print(f"Breakpoint at: {self.breakpoint:04X}" if self.breakpoint else "No breakpoint set")
        else:
            try:
                addr = int(args, 16)
                if addr > 0xFFFF:
                    print("Error: Address must be 16-bit")
                    return
                self._write_reg(self.REG_BREAKPOINT, addr)
                self.breakpoint = addr
                print(f"Breakpoint set at {addr:04X}")
            except ValueError:
                print("Error: Invalid address format")

    def do_registers(self, args):
        """Show all CPU registers"""
        self.refresh_state()
        print("\n" + "="*70)
        print("CPU REGISTERS")
        print("="*70)
        print(f"PC (Program Counter): {self.state.pc:04X}")
        print(f"A  (Accumulator):     {self.state.acc:02X}")
        print(f"X  (X Register):      {self.state.x:02X}")
        print(f"Y  (Y Register):      {self.state.y:02X}")
        print(f"SP (Stack Pointer):   {self.state.sp:02X}")
        print(f"P (Status Register): {self.state.sr:02X}  [{self.state._format_sr()}]")
        print("="*70 + "\n")

    def do_buses(self, args):
        """Show bus states"""
        self.refresh_state()
        print(f"\nAddr Bus: {self.state.addr_bus:04X}  Data Bus: {self.state.data_bus:02X}({'W' if self.state.rw_cycle else 'R'})")

    def do_disasm(self, args):
        """Disassemble memory: disasm <addr> [lines]"""
        try:
            parts = args.split()
            if not parts:
                print("Usage: disasm <addr> [lines]")
                return
            addr = int(parts[0], 16)
            length = int(parts[1]) if len(parts) > 1 else 10

            # Read memory for disassembly
            data = self._read_mem_block(addr, length * 4)  # Read extra bytes for safety
            print(f"\nDisassembly from {addr:04X}:")
            print("(Note: Full disassembler not yet implemented. Use 'read' to view bytes.)")
            # Could integrate a 6502 disassembler library here
        except ValueError as e:
            print(f"Error: {e}")

    def do_monitor(self, args):
        """Monitor CPU execution: monitor [duration_ms] [interval_ms]"""
        try:
            parts = args.split()
            duration = int(parts[0]) if parts else 5000
            interval = int(parts[1]) if len(parts) > 1 else 100

            print(f"Monitoring for {duration}ms...")
            print(f"{'PC':<6} {'A':<4} {'X':<4} {'Y':<4} {'SP':<4} {'P':<8} {'Addr':<6} {'Cycle':<4}")
            print("-" * 60)

            start = time.time()
            while (time.time() - start) * 1000 < duration:
                self.refresh_state()
                sr_str = self.state._format_sr()
                cycle = "W" if self.state.rw_cycle else "R"
                print(f"{self.state.pc:04X}   {self.state.acc:02X}   {self.state.x:02X}   {self.state.y:02X}   "
                      f"{self.state.sp:02X}   {sr_str}  {self.state.addr_bus:04X}   {cycle}")
                time.sleep(interval / 1000.0)
            print()
        except ValueError:
            print("Error: Invalid duration/interval format")

    def do_help(self, arg):
        """Show help"""
        if not arg:
            print("""
Available Commands:

CPU Control:
  status                 - Show current CPU state
  reset                  - Reset CPU
  run   (c)              - Resume execution
  halt  (x)              - Pause execution
  stepc (s)              - Single-step one clock cycle
  stepi (n)              - Single-step one instruction

Register Operations:
  registers              - Show all CPU registers
  setpc <addr>           - Set program counter
  setacc <val>           - Set accumulator
  setx <val>             - Set X register
  sety <val>             - Set Y register
  setsp <val>            - Set stack pointer
  setsr <val>            - Set status register

Memory Operations:
  read <addr> [len]      - Read from memory
  write <addr> <bytes>   - Write to memory
  load <file> [addr]     - Load binary file
  dump <addr> <len> <f>  - Dump memory to file
  buses                  - Show bus states

Debugging:
  jump (j) [PC]          - jump to PC
  breakpoint (b) [addr]  - Set/show breakpoint
  disasm <addr> [lines]  - Disassemble memory
  monitor [dur] [int]    - Monitor execution

Other:
  help (h)               - Show this help
  exit (q)               - Exit debugger
""")
        else:
            super().do_help(arg)

    def do_exit(self, args):
        """Exit the debugger"""
        print("Exiting...")
        return True

    def do_EOF(self, args):
        """Handle Ctrl-D"""
        print()
        return True

    def emptyline(self) -> bool:
        """Override empty line to not repeat last command"""
        return False


def main():
    parser = argparse.ArgumentParser(description='6502 FPGA Debugger')
    parser.add_argument('romfile', nargs='?', default=None,
                        help='ROM file to load at startup')
    parser.add_argument('--reg-addr', type=lambda x: int(x, 0), default=0x42000000,
                        help='Base address of debugger registers (default: 0x42000000)')
    parser.add_argument('--cpu-base', type=lambda x: int(x, 0), default=0x40000000,
                        help='Base address of CPU memory (default: 0x40000000)')

    args = parser.parse_args()

    xsct = Xsct()
    xsct.connect()

    time.sleep(0.5)

    try:
        debugger = CPU6502Debugger(xsct, args.reg_addr, args.cpu_base)
        
        # Load ROM file if provided
        if args.romfile:
            if os.path.exists(args.romfile):
                print(f'Loading ROM from {args.romfile}')
                try:
                    xsct.write_file(debugger.cpu_mem_base, args.romfile)
                except Exception as e:
                    print(f'Error loading ROM: {e}\n')
            else:
                print(f'Error: ROM file not found: {args.romfile}\n')
        
        debugger.cmdloop()
    except KeyboardInterrupt:
        print("\nInterrupted by user")
    except Exception as e:
        print(f"Error: {e}")
        import traceback
        traceback.print_exc()
    finally:
        xsct.close()


if __name__ == '__main__':
    main()
