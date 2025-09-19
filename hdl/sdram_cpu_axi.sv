`timescale 1ns / 100ps

// Dual-manager sdram controller for AXI + 8-bit CPU
// Intended use case for AXI bus is memory init, inspection & debug
// CPU performs r/w on every cycle of clk_cpu, (16bit address bus and 8bit data bus)
// stall_cpu goes high if sdram is busy and cannot respond to cpu (e.g. due to axi transaction)
// AXI has 32bit address bus and 32bit data bus, shares clk with axi
// clk_cpu is assumed to be slower and synchronous (integer-divided) with clk (no explicit CDC)
module sdram_cpu_axi
#( parameter int CPU_ADDR_BASE=0 )
(
    input  logic          clk,          // clk for sdram and axi bus
    input  logic          rst,
    input  logic          clk_cpu,      // clk for cpu
    input  logic          en_cpu,
    input  logic          rw_cpu,
    input  logic [  15:0] addr_cpu_i,
    input  logic [ 7:0]   data_cpu_i,
    output  logic [ 7:0]  data_cpu_o,
    output  logic         stall_cpu,
    taxi_axil_if.sub      axi_if,
    sdram_ctrl_if.man     ctrl_if,
);

// control interface for axi
sdram_ctrl_if sdram_ctrl_axi();
axil_sdram u_axil_sdram
(
    .clk    (clk),
    .rst    (rst),
    .axi_if  (axi_if),
    .sdram_ctrl (sdram_ctrl_axi)
);

// cpu_cycle marks start of each cpu_clk cycle
logic cpu_clk_ff, cpu_clk_ff_r;
always_ff @(posedge clk_cpu) cpu_clk_ff <= rst ? 0 : !cpu_clk_ff;
always_ff @(posedge clk) cpu_clk_ff_r <= rst ? 0 : cpu_clk_ff;
wire cpu_cycle = (cpu_clk_ff_r != cpu_clk_ff) & en_cpu;

wire req_axi = (axi_if.rd | (axi_if.wr != 0));
wire req_cpu = cpu_cycle;
logic cpu_transaction, axi_transaction;


logic [31:0] data_cpu_read, cpu_read32;
always_ff @ (posedge clk) begin
    if(cpu_transaction && ctrl_if.rvalid) data_cpu_read <= ctrl_if.read_data;
    if (rst) cpu_read32 <= 0;
end
// register cpu outputs
always_ff @(posedge clk_cpu) begin
    stall_cpu <= axi_transaction | !ctrl_if.rdy;
    cpu_read32 <= data_cpu_read;
end

// manage active transaction
logic [1:0] state, state_next;
localparam IDLE = 2'b0;
localparam AXI_ACTIVE = 2'b01;
localparam CPU_ACTIVE = 2'b10;
always_ff @(posedge clk) state <= rst ? IDLE : state_next;

always_comb begin
    axi_transaction = 0;
    cpu_transaction = 0;
    state_next = state;

    if(ctrl_if.rdy) begin
        if(axi_req) begin
            axi_transaction = 1;
            state_next = AXI_ACTIVE;
        end else if(req_cpu) begin
            cpu_transaction = 1;
            state_next = CPU_ACTIVE;
        end else state_next = IDLE;
    end else begin
        case(state)
            AXI_ACTIVE: axi_transaction = 1;
            CPU_ACTIVE: cpu_transaction = 1;
            default: begin end; //IDLE
        endcase
    end
end

// align cpu byte:
logic cpu_rd;
logic [3:0] cpu_wr;
logic [31:0] cpu_write32;
logic [31:0] cpu_read8;
logic [31:0] cpu_addr32;
always_comb begin
    cpu_rd = rw_cpu;
    case(addr_cpu_i[1:0])
        0: begin
            cpu_wr = 4'(!rw_cpu);
            cpu_write32 = 32'(data_cpu_i);
            cpu_read8 = 8'(cpu_read32);
          end
        1: begin
            cpu_wr = 4'(!rw_cpu << 1);
            cpu_write32 = 32'(data_cpu_i << 8);
            cpu_read8 = 8'(cpu_read32 >> 8);
          end
        2: begin
            cpu_wr = 4'(!rw_cpu << 2);
            cpu_write32 = 32'(data_cpu_i << 16);
            cpu_read8 = 8'(cpu_read32 >> 16);
          end
        3: begin
            cpu_wr = 4'(!rw_cpu << 3);
            cpu_write32 = 32'(data_cpu_i << 24);
            cpu_read8 = 8'(cpu_read32 >> 24);
          end
    endcase
    cpu_addr32 = addr_cpu_i + CPU_ADDR_BASE;
end
assign data_cpu_o = cpu_read8;

// manage sdram interface
always_comb begin
    ctrl_if.wr = '0;
    ctrl_if.rd = '0;
    ctrl_if.addr = '0;
    ctrl_if.write_data = '0;

    sdram_ctrl_axi.read_data = '0;
    sdram_ctrl_axi.rvalid = '0;
    sdram_ctrl_axi.wvalid = '0;
    sdram_ctrl_axi.error = '0;
    sdram_ctrl_axi.rdy = ctrl_if.rdy & !cpu_transaction;

    if(axi_transaction) begin
        ctrl_if.wr = sdram_ctrl_axi.wr;
        ctrl_if.rd = sdram_ctrl_axi.rd;
        ctrl_if.addr = sdram_ctrl_axi.addr;
        ctrl_if.write_data = sdram_ctrl_axi.write_data;

        sdram_ctrl_axi.read_data = ctrl_if.read_data;
        sdram_ctrl_axi.rvalid = ctrl_if.rvalid;
        sdram_ctrl_axi.wvalid = ctrl_if.wvalid;
        sdram_ctrl_axi.error = ctrl_if.error;
    end else if(cpu_transaction) begin
        ctrl_if.wr = cpu_wr; 
        ctrl_if.rd = cpu_rd;
        ctrl_if.addr = cpu_addr32;
        ctrl_if.write_data = cpu_write32;
    end
end


endmodule
