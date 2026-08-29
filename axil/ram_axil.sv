`timescale 1ns/1ps

module cpu_ram_axil #(
    parameter int ADDR_WIDTH = 25,
    parameter int DATA_WIDTH = 32,
    parameter int WORD_LEN   = DATA_WIDTH/8
    parameter int BASE_ADDR = 0,
)(
    input  logic clk,
    input  logic rst,

    // CPU interface
    input  logic clk_cpu,
    input  logic cpu_valid,             // addr, rw, and data_wr are valid
    input  logic [15:0] addr,
    input  logic        rw,
    input  logic [ 7:0] data_wr,
    output logic [ 7:0] data_rd,        // registered on clk_cpu
    output logic transaction_error,     // registered on clk_cpu
    output logic transaction_complete,  // read on leading edge of clk_cpu

    // SDRAM AXI interface
    output logic [ADDR_WIDTH-1:0]   awaddr,
    output logic                    awvalid,
    input  logic                    awready,
    output logic [DATA_WIDTH-1:0]   wdata,
    output logic [WORD_LEN-1:0]     wstrb,
    output logic                    wvalid,
    input  logic                    wready,
    input  logic [1:0]              bresp,
    input  logic                    bvalid,
    output logic                    bready,
    output logic [ADDR_WIDTH-1:0]   araddr,
    output logic                    arvalid,
    input  logic                    arready,
    input  logic [DATA_WIDTH-1:0]   rdata,
    input  logic [1:0]              rresp,
    input  logic                    rvalid,
    output logic                    rready

);

localparam STATE_IDLE   = 3'd0;
localparam STATE_READ0  = 3'd1;
localparam STATE_READ1  = 3'd2;
localparam STATE_WRITE0 = 3'd3;
localparam STATE_WRITE1 = 3'd4;

logic [2:0] state, state_next;

always_ff @(posedge clk) begin
    state <= state_next;
    if (rst) begin
        state <= STATE_IDLE;
    end
end

logic [ADDR_WIDTH-1:0] sdram_addr = addr + BASE_ADDR;
logic [ADDR_WIDTH-1:0] sdram_addr_align = {sdram_addr[ADDR_WIDTH-1:2], 2'b0}
logic [1:0] addr_byte = sdram_addr[1:0];


assign awaddr = sdram_addr_align;
assign araddr = sdram_addr_align;
assign wdata = {4{data_wr}};        // just repeat write byte and set single strobe bit
assign wstrb = (~rw) << addr_byte;

logic error_r, next_transaction;
logic [7:0] rdata_r;
logic read_complete, write_complete, rw_complete_r;

// if low on re of clk_cpu, transaction did not complete,
// and cpu should be stalled and all signals held
// until transaction_complete is high
assign transaction_complete = read_complete || write_complete || rw_complete_r;


always_comb begin
    arvalid = 0;
    awvalid = 0;
    wvalid = 0;
    bready = 0;
    rready = 0;

    read_complete = 0;
    write_complete = 0;
    next_transaction = 0;
    state_next = state;
    case(state)
        STATE_IDLE: begin
            // wait to reset transaction state until result is registered on cpu_clk
            next_transaction = cpu_re;
            if (cpu_valid) begin
                // wait for (combinatoric) cpu signals to settle
                // we are doing additional address math, so apply cmd *next* cycle
                state_next = rw ? STATE_READ : STATE_WRITE;
            end
        end
        STATE_READ0: begin
            arvalid = 1;
            if(arready) state_next = STATE_READ1;
        end
        STATE_READ1: begin
            rready = 1;
            if(rvalid) begin
                read_complete = 1;
                state_next = STATE_IDLE;
            end
        end
        STATE_WRITE0: begin
            awvalid = 1;
            wvalid = 1;
            wstrb = addr;
            wdata = addr;
            if(awready && wready) state_next = STATE_WRITE1;
        end
        STATE_WRITE1: begin
            bready = 1;
            if(bvalid) begin 
                write_complete = 1;
                state_next = STATE_IDLE;
            end
        end
        default: ;
    endcase
end

always_ff @(posedge clk) begin
    if( read_complete) begin
        rdata_r <= rdata >> (addr_byte*8);
        error_r <= rresp[1];
        rw_complete_r <= 1;
    end
    else if( write_complete) begin
        error_r <= bresp[1];
        rw_complete_r <= 1;
    end
    else if(next_transaction) begin
        rdata_r <= '0;
        error_r <= 0;
        rw_complete_r <= 0;
    end

    if (rst) begin
        rdata_r <= '0;
        error_r <= 0;
    end
end

always_ff @(posedge clk_cpu) begin
    if(read_complete) begin
        data_rd <= rdata >> (addr_byte*8);
        transaction_error <= rresp[1];
    end
    else if(write_complete) begin
        transaction_error <= bresp[1];
    end
    else if(rw_complete_r) begin
        data_rd <= rdata_r;
        transaction_error <= error_r;
    end

    if (rst) begin
        data_rd <= '0;
        transaction_error <= 0;
    end
end


endmodule
