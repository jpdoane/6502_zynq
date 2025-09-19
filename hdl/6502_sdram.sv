`timescale 1ns/1ps

module 6502_sdram
#( parameter int CPU_ADDR_BASE=0 )
(
    input logic         clk,
    input logic         rst,
    input logic         clk_cpu,
    input logic         rst_cpu, en_cpu, nmi, irq, 
    taxi_axil_if.sub    axi_if,
    sdram_dev_if.man    dev_if
);

    logic [15:0] addr_cpu;
    logic [7:0] data_cpu_rd, data_cpu_wr;
    logic cpu_rw, cpu_rdy, stall_cpu;
    assign cpu_rdy = !stall_cpu;
    sdram_ctrl_if ctrl_if();

    core u_6502_core
    (
    .clk    (clk_cpu),
    .rst    (rst_cpu),
    .addr   (addr_cpu),
    .data_o (data_cpu_wr),
    .rw     (cpu_rw),
    .data_i (data_cpu_rd),
    .ready  (cpu_rdy),
    .so     (),
    .nmi    (nmi),
    .irq    (irq),
    .sync   (),
    .jam    ()
    );

    sdram_cpu_axi u_sdram_cpu_axi
    #(.CPU_ADDR_BASE(CPU_ADDR_BASE))
    (
        .clk        (clk),          // clk for sdram and axi bus
        .clk_cpu    (clk_cpu),      // clk for cpu
        .rst        (rst),
        .en_cpu     (en_cpu),
        .rw_cpu     (cpu_rw),
        .addr_cpu_i (addr_cpu),
        .data_cpu_i (data_cpu_wr),
        .data_cpu_o (data_cpu_rd),
        .stall_cpu  (stall_cpu),
        .axi_if     (axi_if),
        .ctrl_if    (ctrl_if)
    );    

    sdram_core u_sdram_core(
        .clk      (clk      ),
        .rst      (rst      ),
        .ctrl_if  (ctrl_if),
        .dev_if   (dev_if)
    );    


endmodule
