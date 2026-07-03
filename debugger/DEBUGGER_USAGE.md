# 6502 Debugger - Usage Examples

## Command-Line Arguments

```bash
./6502_debugger.py [romfile] [options]
```

### Positional Arguments

- `romfile` - Optional ROM file to load at startup

### Optional Arguments

- `--addr ADDR` - Address to load ROM at (hex, default: 0x0000)
- `--base-addr ADDR` - Base address of debugger registers (hex, default: 0x42000000)
- `--mem-base ADDR` - Base address of CPU memory (hex, default: 0x40000000)

## Usage Examples

### Start Debugger Without Loading ROM

```bash
./6502_debugger.py
```

Then use the `load` command to load a ROM:
```
(6502-dbg) load roms/6502_functional_test.bin 0x0000
(6502-dbg) run
```

### Start Debugger and Auto-Load ROM

Load ROM at default address (0x0000):
```bash
./6502_debugger.py roms/program.bin
```

Load ROM at specific address:
```bash
./6502_debugger.py roms/program.bin --addr 0x0400
```

### Custom Register/Memory Base Addresses

If your hardware uses different addresses:
```bash
./6502_debugger.py program.bin --base-addr 0x50000000 --mem-base 0x30000000
```

### Load with Relative Path

```bash
./6502_debugger.py ./roms/test.bin
```

### Load from Another Directory

```bash
./6502_debugger.py /path/to/program.bin --addr 0x0400
```

## Typical Workflows

### Workflow 1: Load and Run Immediately

```bash
./6502_debugger.py roms/6502_functional_test.bin
(6502-dbg) run
(6502-dbg) monitor 10000
```

### Workflow 2: Load, Single-Step, and Debug

```bash
./6502_debugger.py roms/test.bin --addr 0x0400
(6502-dbg) setpc 0x0400
(6502-dbg) step_instr
(6502-dbg) step_instr
(6502-dbg) registers
```

### Workflow 3: Load at Custom Address

```bash
./6502_debugger.py roms/bootloader.bin --addr 0x8000
(6502-dbg) status
(6502-dbg) setpc 0x8000
(6502-dbg) run
```

### Workflow 4: Different Register Layout

If testing with custom register base:
```bash
./6502_debugger.py program.bin \
  --base-addr 0x44000000 \
  --mem-base 0x38000000
```

## Output Examples

### Auto-Load Success

```
$ ./6502_debugger.py roms/test.bin --addr 0x0400
Loading ROM from roms/test.bin at address 0x0400...
Loaded 512 bytes

(6502-dbg) 
```

### Auto-Load with Custom Address

```
$ ./6502_debugger.py roms/program.bin --addr 0x1000
Loading ROM from roms/program.bin at address 0x1000...
Loaded 2048 bytes

(6502-dbg) 
```

### File Not Found

```
$ ./6502_debugger.py roms/missing.bin
Error: ROM file not found: roms/missing.bin

(6502-dbg) 
```

## Interactive Commands After Startup

Once the debugger is running, you can use any of these commands:

```
(6502-dbg) status              # Check CPU state
(6502-dbg) run                 # Start execution
(6502-dbg) halt                # Pause execution
(6502-dbg) step_instr          # Single-step instruction
(6502-dbg) registers           # Show all registers
(6502-dbg) read 0x0400 16      # Read memory
(6502-dbg) load other.bin 0x2000  # Load another ROM at runtime
(6502-dbg) help                # Show all commands
```

## Shortcuts

### Run a Program Immediately

Load and run in one command:
```bash
./6502_debugger.py roms/test.bin
(6502-dbg) run
```

### Reset and Reload Program

If you need to reload:
```
(6502-dbg) reset
(6502-dbg) load roms/test.bin 0x0000
(6502-dbg) run
```

## Error Handling

### ROM File Not Found

If you specify a file that doesn't exist:
```
$ ./6502_debugger.py /nonexistent/rom.bin
Error: ROM file not found: /nonexistent/rom.bin

(6502-dbg) 
```

The debugger still starts, allowing you to load a file manually.

### Invalid Address Format

Addresses use hex notation (prefix with `0x` or just hex digits):
```bash
./6502_debugger.py program.bin --addr 0x1000   # OK
./6502_debugger.py program.bin --addr 1000     # Also OK (hex)
./6502_debugger.py program.bin --addr 4096     # ERROR (decimal, not supported)
```

## Advanced Usage

### Batch Testing

Create a shell script to run multiple tests:
```bash
#!/bin/bash
for rom in roms/*.bin; do
    echo "Testing $rom..."
    ./6502_debugger.py "$rom" << EOF
run
monitor 5000
quit
EOF
done
```

### Custom Initialization

Load program, set initial state, then enter interactive mode:
```bash
./6502_debugger.py program.bin --addr 0x0400
(6502-dbg) setpc 0x0400
(6502-dbg) breakpoint 0x0500
(6502-dbg) run
```

## Help

To see all available options:
```bash
./6502_debugger.py --help
```

Output:
```
usage: 6502_debugger.py [-h] [--addr ADDR] [--base-addr ADDR] [--mem-base ADDR] [romfile]

6502 FPGA Debugger

positional arguments:
  romfile               ROM file to load at startup

optional arguments:
  -h, --help            show this help message and exit
  --addr ADDR           Address to load ROM at (default: 0x0000)
  --base-addr ADDR      Base address of debugger registers (default: 0x42000000)
  --mem-base ADDR       Base address of CPU memory (default: 0x40000000)
```

## Tips and Tricks

### Load ROM Without Running

```bash
./6502_debugger.py program.bin
(6502-dbg) status          # Check initial state
(6502-dbg) read 0x0000 32  # Verify ROM loaded
(6502-dbg) run             # Now start
```

### Multiple Program Loads

Load one program, then another:
```bash
./6502_debugger.py bootloader.bin --addr 0x0000
(6502-dbg) load program.bin --addr 0x1000
(6502-dbg) run
```

### Monitor After Loading

Auto-load and monitor without manual intervention:
```bash
./6502_debugger.py test.bin
(6502-dbg) run
(6502-dbg) monitor 10000
(6502-dbg) halt
(6502-dbg) registers
```
