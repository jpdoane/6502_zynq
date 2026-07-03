`timescale 1ns/1ps

module cpu_sdram
#(  parameter int CPU_ADDR_BASE=0,
    parameter int SDRAM_ADDR_WIDTH=25,
    parameter int N_DEBUG_REGS = 16
 )
(
    input logic         clk,
    input logic         rst,
    input logic         nmi, irq, 
    output logic        sync,

    // SDRAM control
    output  logic [3:0]                     sdram_wr,
    output  logic [SDRAM_ADDR_WIDTH-1:0]    sdram_addr,
    output  logic [31:0]                    sdram_write_data,
    input   logic [31:0]                    sdram_read_data,
    input   logic                           sdram_rdy,
    output  logic                           cpu_stall,

    // debug registers
    output logic [31:0]  debug_r[N_DEBUG_REGS],
    input logic [31:0]   debug_w[N_DEBUG_REGS],
    input logic [N_DEBUG_REGS-1:0] debug_wflag
);

    (* mark_debug = "true" *) logic [15:0] addr_cpu;
    (* mark_debug = "true" *) logic [7:0] data_cpu_rd, data_cpu_wr;
    (* mark_debug = "true" *) logic cpu_rw, cpu_rdy;


    logic [21:0] hb_cnt;
    always_ff @(posedge clk) hb_cnt <= hb_cnt + 1;
    wire hb = hb_cnt[21];


    assign debug_r[0] = {28'b0, rst, sync, cpu_rdy, hb};
    assign debug_r[1] = {16'b0, u_6502_core.pc};
    assign debug_r[2] = {16'b0, addr_cpu};
    assign debug_r[3] = {cpu_rw, 7'b0, data_cpu_wr, 8'b0, data_cpu_rd};

    (* mark_debug = "true" *) logic debug_int, debug_break, debug_continue, debug_jump, debug_rst, debug_step_clk, debug_step_inst;
    logic [15:0] debug_vector;

    assign debug_int        = debug_wflag[4];
    assign debug_break      = debug_int & debug_w[4][0];
    assign debug_continue   = debug_int & debug_w[4][1];
    assign debug_step_clk   = debug_int & debug_w[4][2];
    assign debug_step_inst  = debug_int & debug_w[4][3];
    assign debug_jump       = debug_int & debug_w[4][4];
    assign debug_rst        = debug_int & debug_w[4][31];

    assign debug_vector     = debug_w[5][15:0];

    logic debug_hold;
    // logic nmi2, nmi_debug;
    logic step_clk, step_inst;

    always_ff @(posedge clk) begin
        if (debug_break) debug_hold <= 1'b1;
        if (debug_continue) debug_hold <= 1'b0;
        if (debug_step_clk) begin
            debug_hold <= 1'b0;
            step_clk <= 1'b1;
        end
        if (debug_step_inst) begin
            debug_hold <= 1'b0;
            step_inst <= 1'b1;
        end
        if (step_clk) begin
            debug_hold <= 1'b1;
            step_clk <= 1'b0;
        end
        if (step_inst & sync) begin
            debug_hold <= 1'b1;
            step_inst <= 1'b0;
        end

        if (rst) debug_hold <= 1'b0;
    end

    // assign nmi2 = nmi | nmi_debug;
    assign cpu_rdy = sdram_rdy & (!debug_hold);
    
    wire rst2 = rst | debug_rst;

    core u_6502_core
    (
    .clk    (clk),
    .rst    (rst2),
    .addr   (addr_cpu),
    .data_o (data_cpu_wr),
    .rw     (cpu_rw),
    .data_i (data_cpu_rd),
    .ready  (cpu_rdy),
    .so     (),
    .nmi    (nmi),
    .irq    (irq),
    .sync   (sync),
    .jam    ()
    );

    // convert 8bit cpu bus to 32bit sdram bus
    logic[1:0] byte_sel;
    assign byte_sel = addr_cpu[1:0];
    assign sdram_addr = CPU_ADDR_BASE + {addr_cpu[15:2], 2'b0};
    assign sdram_wr = cpu_rw << byte_sel; 
    assign sdram_write_data = {data_cpu_wr,data_cpu_wr,data_cpu_wr,data_cpu_wr};

    always_ff @(posedge clk) begin
        if(cpu_rdy) begin
            case (byte_sel)
                2'b00: data_cpu_rd <= sdram_read_data[ 7: 0];
                2'b01: data_cpu_rd <= sdram_read_data[15: 8];
                2'b10: data_cpu_rd <= sdram_read_data[23:16];
                2'b11: data_cpu_rd <= sdram_read_data[31:24];
            endcase
        end
        
        // // inject 
        // if(nmi_debug) begin
        //     if(addr_cpu[15:1] == 16'hfffa >> 1) begin
        //         data_cpu_rd <= addr_cpu[0] ? debug_vector[15:8] : debug_vector[7:0];
        //     end
        //     if(sync) nmi_debug <= 0;
        // end
    end

endmodule
