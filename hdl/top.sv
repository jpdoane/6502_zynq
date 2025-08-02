`timescale 1ns/1ps

module 6502_sdram
(
    input  wire logic    clk,
    input  wire logic    rst,
    input  wire logic    clk_cpu,
    input  wire logic    rst_cpu,
    input  wire logic    nmi, irq,
    taxi_axil_if.sub     axi_if
);

    logic [15:0] addr_cpu;
    logic [7:0] data_cpu_i, data_cpu_o;
    logic cpu_rw, cpu_rdy;

    core u_6502_core
    (
    .clk (clk_cpu),
    .rst (rst_cpu),
    .addr (addr_cpu),
    .data_o (data_cpu_o),
    .rw (cpu_rw),
    .data_i (data_cpu_i),
    .ready (cpu_rdy),
    .so (),
    .nmi (nmi),
    .irq (irq),
    .sync (),
    .jam ()
    );

    sdram_ctrl_if ctrl_if();
    sdram_ctrl_if sdram_ctrl_axi();
    sdram_ctrl_if sdram_ctrl_cpu();

    assign sdram_ctrl_cpu.wr = !cpu_rw;
    assign sdram_ctrl_cpu.rd = cpu_rw;

    axil_sdram u_axil_sdram
    (
        .clk    (clk),
        .rst    (rst),
        .axi_if  (axi_if),
        .sdram_ctrl (sdram_ctrl_axi)
    );

    sdram_arb u_sdram_arb
    (
        .clk (clk),
        .rst (rst),
        .ctrl_if (ctrl_if),
        .portA_if (sdram_ctrl_axi),
        .portB_if (sdram_ctrl_cpu)
    );

    sdram_core u_sdram_core(
        .clk      (clk      ),
        .rst      (rst      ),
        .ctrl_if  (ctrl_if),
        .dev_if  (dev_if)
    );    


endmodule
