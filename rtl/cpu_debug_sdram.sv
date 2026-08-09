`timescale 1ns/1ps

// cpu_debug_sdram.sv
// Wrapper around cpu_debug that handles conversion of 8bit cpu bus to 32bit bit sdram bus
module cpu_debug_sdram
#(
    parameter int N_DEBUG_REGS    = 16,
    parameter int SDRAM_ADDR_WIDTH = 25
)
(
    // System clock and reset (AXI domain)
    input  logic clk,
    input  logic rst,

    // SDRAM portB interface (to dual_master_sdram)
    output logic [3:0]                   sdram_wr,
    output logic [SDRAM_ADDR_WIDTH-1:0]  sdram_addr,
    output logic [31:0]                  sdram_write_data,
    input  logic [31:0]                  sdram_read_data,
    input  logic                         sdram_rdy,    // portB_rdy

    output logic cpu_rdy,               // cpu ready (not gated by mem_rdy)
    output logic cpu_mem_rdy,           // cpu_rdy & sdram_rdy: use as periph_rdy for axil_regs

    // Debug register file (wired to axil_regs)
    output logic [31:0]             debug_r[N_DEBUG_REGS],
    input  logic [31:0]             debug_w[N_DEBUG_REGS],
    input  logic [N_DEBUG_REGS-1:0] debug_wflag
);

    // -----------------------------------------------------------------------
    // cpu_debug signals
    // -----------------------------------------------------------------------
    logic [15:0] addr_cpu;
    logic [7:0]  data_cpu_wr;
    logic        cpu_rw;
    logic [7:0]  data_cpu_rd;    // byte-selected, fed back into cpu_debug

    // -----------------------------------------------------------------------
    // cpu_debug instance (unchanged)
    // -----------------------------------------------------------------------
    cpu_debug #(
        .N_DEBUG_REGS(N_DEBUG_REGS)
    ) u_cpu_debug (
        .clk         (clk),
        .rst         (rst),
        .mem_rdy     (sdram_rdy),
        .cpu_rdy     (cpu_rdy),
        .addr        (addr_cpu),
        .data_wr     (data_cpu_wr),
        .rw          (cpu_rw),
        .data_rd     (data_cpu_rd),
        .debug_r     (debug_r),
        .debug_w     (debug_w),
        .debug_wflag (debug_wflag)
    );

    // -----------------------------------------------------------------------
    // 8-bit CPU -> 32-bit SDRAM address and write data
    // -----------------------------------------------------------------------
    wire [1:0] byte_sel = addr_cpu[1:0];

    assign sdram_addr       = SDRAM_ADDR_WIDTH'({addr_cpu[15:2], 2'b0});
    assign sdram_write_data = {data_cpu_wr, data_cpu_wr, data_cpu_wr, data_cpu_wr};

    // logic [1:0] byte_sel_r;
    // always_ff @(posedge clk) begin
    //     if(cpu_mem_rdy) byte_sel_r <= byte_sel;
    //     if(rst) byte_sel_r <= '0;
    // end

    always_comb begin
        if (cpu_rw) sdram_wr = 4'b0000;
        else case (byte_sel)
            2'b00: sdram_wr = 4'b0001;
            2'b01: sdram_wr = 4'b0010;
            2'b10: sdram_wr = 4'b0100;
            2'b11: sdram_wr = 4'b1000;
        endcase
    end

    assign cpu_mem_rdy = cpu_rdy & sdram_rdy;

    always_ff @(posedge clk) begin
        if(cpu_mem_rdy) begin
            case (byte_sel)
                2'b00: data_cpu_rd <= sdram_read_data[ 7: 0];
                2'b01: data_cpu_rd <= sdram_read_data[15: 8];
                2'b10: data_cpu_rd <= sdram_read_data[23:16];
                2'b11: data_cpu_rd <= sdram_read_data[31:24];
            endcase
        end
    end

endmodule
