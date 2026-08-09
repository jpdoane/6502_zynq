`timescale 1ns/1ps

module cpu_debug
#(  parameter int N_DEBUG_REGS = 16
 )
(
    input logic clk,
    input logic rst,

    input logic mem_rdy,        // memory is ready for transaction
    output logic cpu_rdy,       // cpu is ready (unaffected by mem_rdy )
    // actual rdy signal = cpu_rdy & mem_rdy

    output logic [15:0] addr,
    output logic [7:0] data_wr,
    output logic rw,
    input logic [7:0] data_rd,

    // debug registers
    output logic [31:0]  debug_r[N_DEBUG_REGS],
    input logic [31:0]   debug_w[N_DEBUG_REGS],
    input logic [N_DEBUG_REGS-1:0] debug_wflag
);

    (* mark_debug = "true" *) logic dbg_rdy, dbg_nmi, dbg_irq, dbg_rst;
    (* mark_debug = "true" *) logic sync, jam;
    (* mark_debug = "true" *) logic rst_cpu;
    assign rst_cpu = rst | dbg_rst;

    (* mark_debug = "true" *) logic [7:0] data_rd_dbg;

    core6502 u_6502_core
    (
    .clk    (clk),
    .rst    (rst_cpu),
    .addr   (addr),
    .data_o (data_wr),
    .rw     (rw),
    .data_i (data_rd_dbg),
    .ready  (cpu_mem_rdy),
    .nmi    (dbg_nmi),
    .irq    (dbg_irq),
    .sync   (sync),
    .jam    (jam)
    );

    
    // writable registers
    (* mark_debug = "true" *) wire control_trig   = debug_wflag[1];   //trigger on write
    (* mark_debug = "true" *) wire dbg_run        = debug_w[1][0] & control_trig;
    (* mark_debug = "true" *) wire dbg_halt       = debug_w[1][1] & control_trig;
    (* mark_debug = "true" *) wire dbg_stepc      = debug_w[1][2] & control_trig;
    (* mark_debug = "true" *) wire dbg_stepi      = debug_w[1][3] & control_trig;

    (* mark_debug = "true" *) wire [15:0] bp      = debug_w[11][15:0];
    (* mark_debug = "true" *) wire bp_set         = debug_w[11][31];

    assign dbg_rst      = debug_w[12][0];
    assign dbg_irq      = debug_w[12][1];
    assign dbg_nmi      = debug_w[12][2];
    assign dbg_rdy      = 1;

    (* mark_debug = "true" *) wire jump_trig      = debug_wflag[13];   //trigger on write
    (* mark_debug = "true" *) wire [15:0] jump_pc = debug_w[13][15:0];

    logic halt;
    assign cpu_rdy      = dbg_rdy & !halt;
    wire cpu_mem_rdy      = cpu_rdy & mem_rdy;

    // readable registers
    wire [31:0] status_reg = {26'b0, hit_bp, sync, jam, rst_cpu, halt, cpu_mem_rdy};
    assign debug_r[0] = status_reg;
    assign debug_r[1] = '0; // write-only control signals
    assign debug_r[2] = {16'b0, u_6502_core.pc};
    assign debug_r[3] = {24'b0, u_6502_core.a};
    assign debug_r[4] = {24'b0, u_6502_core.x};
    assign debug_r[5] = {24'b0, u_6502_core.y};
    assign debug_r[6] = {24'b0, u_6502_core.s};
    assign debug_r[7] = {24'b0, u_6502_core.p};
    assign debug_r[8] = {16'b0, addr};
    assign debug_r[9] = {16'b0, data_wr, data_rd};
    assign debug_r[10] = {31'b0, ~rw};
    assign debug_r[11] = {bp_set, 15'b0, bp};
    assign debug_r[12] = {28'b0, dbg_rdy, dbg_nmi, dbg_irq, dbg_rst};
    assign debug_r[13] = {16'b0, jump_pc};
    assign debug_r[14] = debug_w[14];   //reserved
    assign debug_r[15] = debug_w[15];   //reserved

    localparam DBG_RUN      = 6'b000000;
    localparam DBG_HALT     = 6'b000001;
    localparam DBG_STEPI    = 6'b000010;
    localparam DBG_STEPC    = 6'b000100;
    localparam DBG_JUMP0    = 6'b001000;
    localparam DBG_JUMP1    = 6'b010000;
    localparam DBG_JUMP2    = 6'b100000;

    (* mark_debug = "true" *) logic [6:0] dbg_state;
    logic [6:0] dbg_state_next;
    logic jump_halt;

    always_ff @(posedge clk) begin
        // remember if we we running or halted when we jump, and resume in that state
        if(jump_trig) jump_halt <= halt;

        dbg_state <= dbg_state_next;

        if(rst) begin
            dbg_state <= DBG_HALT;
            jump_halt <= 0;
        end
    end

    (* mark_debug = "true" *) wire hit_bp = bp_set && (addr == bp);

    always_comb begin
        dbg_state_next = dbg_state;
        data_rd_dbg = data_rd;
        halt = 0;

        case(dbg_state)
            DBG_HALT:   halt = 1;
            DBG_STEPI:  if(sync & cpu_mem_rdy) dbg_state_next = DBG_HALT;
            DBG_STEPC:  if(cpu_mem_rdy) dbg_state_next = DBG_HALT;

            // inject artifical jump by overridding data bus with JMP instruction:
            DBG_JUMP0:  if (sync) begin
                            data_rd_dbg = 8'h4c; // JMP ABS
                            if (cpu_mem_rdy) dbg_state_next = DBG_JUMP1;
                        end
            DBG_JUMP1:  begin
                            data_rd_dbg = jump_pc[7:0]; // ADDR low
                            if (cpu_mem_rdy) dbg_state_next = DBG_JUMP2;
                        end
            DBG_JUMP2:  begin
                            data_rd_dbg = jump_pc[15:8]; // ADDR high
                            if (cpu_mem_rdy) dbg_state_next = jump_halt ? DBG_HALT : DBG_RUN;
                        end
            default:    ;
        endcase

        if (dbg_run) dbg_state_next = DBG_RUN;
        if (dbg_stepc) dbg_state_next = DBG_STEPC;
        if (dbg_stepi) dbg_state_next = DBG_STEPI;
        if (jump_trig) dbg_state_next = DBG_JUMP0;

        if (dbg_halt | hit_bp) begin
            halt = 1;
            dbg_state_next = DBG_HALT;
        end

        // always let the cpu finish a reset before halting
        if (rst_cpu | u_6502_core.rst_event) halt = 0;

    end

endmodule
