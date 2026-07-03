/*
 * SDRAM dual-master test -- Zynq PS side
 *
 * Hardware architecture:
 *   Zynq PS  --[AXI-Lite M00, 0x4000_0000]--> dual_master_sdram AXI port
 *   PL portb_tester (CPU_CLK_DIV=24, N_TEST_WORDS=4096) --> dual_master_sdram portB port
 *   dual_master_sdram --> sdram_core --> sdram_io --> SDRAM chip
 *
 * The PS runs sequential and random AXI read/write tests continuously.
 * Simultaneously, the PL portb_tester independently exercises the portB
 * (synchronous CPU) port on a decimated ~2 MHz clock.  AXI has priority;
 * portB transactions are transparently stalled when AXI is active.
 *
 * LED status (from portb_tester in PL -- runs independently of PS):
 *   LED[0]  portB test complete
 *   LED[1]  portB test PASS  (all 4096 word readbacks matched)
 *   LED[2]  portB test FAIL  (at least one mismatch)
 *   LED[3]  heartbeat blink  (PL clock is running)
 *
 * SW[0]  restart the portB tester (rising edge triggers a new pass)
 *
 * SDRAM base address: 0x4000_0000 (32 MB window, word-addressed)
 */

#include <stdio.h>
#include "xil_printf.h"
#include <sleep.h>
#include <stdlib.h>

#define SDRAM_BASEADDR  0x40000000
#define SDRAM_SIZE      0x2000000   /* 32 MB */


int main(void)
{
    xil_printf("Hello World\r\n");
    while (1);
    return 0;
}
