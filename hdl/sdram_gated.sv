
`timescale 1ns / 100ps

// Dual-manager sdram controller for AXI + 8-bit CPU
// Intended use case for AXI bus is memory init, inspection & debug
// CPU performs r/w on every cycle of clk_cpu, (16bit address bus and 8bit data bus)
// stall_cpu goes high if sdram is busy and cannot respond to cpu (e.g. due to axi transaction)
// AXI has 32bit address bus and 32bit data bus, shares clk with axi
// clk_cpu is assumed to be slower and synchronous (integer-divided) with clk (no explicit CDC)
module sdram_cpu_axi
(
    input  logic          clk,
    input  logic          rst,
    input  logic          clk_cpu,
    input  logic          en_cpu,
    input  logic          rw_cpu,
    input  logic [  15:0] addr_cpu,
    input  logic [ 7:0]   data_cpu_i,
    output  logic [ 7:0]  data_cpu_o,
    output  logic         stall_cpu,
    taxi_axil_if.sub      axi_if,
    sdram_ctrl_if.man     ctrl_if,
);

// cpu_cycle marks start of each cpu_clk cycle
logic cpu_clk_ff, cpu_clk_ff_r;
logic cpu_transaction;
always_ff @(posedge clk_cpu) cpu_clk_ff <= rst ? 0 : !cpu_clk_ff;
always_ff @(posedge clk) cpu_clk_ff_r <= rst ? 0 : cpu_clk_ff;
wire cpu_cycle = cpu_clk_ff_r != cpu_clk_ff; 
assign stall_cpu = !cpu_transaction;

// register cpu request
logic          rw_cpu_r;
logic [  15:0] addr_cpu_r;
logic [ 7:0]   data_cpu_read, data_cpu_write;
always_ff @ (posedge clk_cpu) begin
    if(busy) begin
        // either preempted by axi transaction
        // or previous cpu transaction not complete yet
        // so need to stall/pause cpu
        cpu_transaction <= 0;
    end else if(en_cpu) begin
        cpu_transaction <= 1;
        // ram is ready, start a new cpu transation
        rw_cpu_r <= rw_cpu;
        addr_cpu_r <= addr_cpu;
        data_cpu_write <= data_cpu_i;
        // register read data from previous cycle
        data_cpu_o <= data_cpu_read;
    end
    if (rst) begin
        rw_cpu_r <= '0;
        addr_cpu_r <= '0;
        data_cpu_write <= '0;
        data_cpu_o <= '0;
        cpu_transaction <= '0;
    end
end

sdram_ctrl_if sdram_ctrl_axi();
axil_sdram u_axil_sdram
(
    .clk    (clk),
    .rst    (rst),
    .axi_if  (axi_if),
    .sdram_ctrl (sdram_ctrl_axi)
);

wire req_axi = (axi_if.rd | (axi_if.wr != 0));
wire rdy_axi = ctrl_if.rdy;
wire rdy_cpu = ctrl_if.rdy & !req_axi;
wire sdram_ack = ctrl_if.rvalid | ctrl_if.wvalid | ctrl_if.error;


// manage sdram interface
logic axi_transaction;
always_comb begin

    ctrl_if.wr = '0;
    ctrl_if.rd = '0;
    ctrl_if.addr = '0;
    ctrl_if.write_data = '0;

    sdram_ctrl_axi.read_data = '0;
    sdram_ctrl_axi.rvalid = '0;
    sdram_ctrl_axi.wvalid = '0;
    sdram_ctrl_axi.error = '0;

    if(cpu_transaction) begin
        // TODO: extend bytes...
        ctrl_if.wr = !rw_cpu_r; 
        ctrl_if.rd = rw_cpu_r; // extend bytes
        ctrl_if.addr = addr_cpu_r;
        ctrl_if.write_data = data_cpu_write;
    end else begin
        ctrl_if.wr = sdram_ctrl_axi.wr;
        ctrl_if.rd = sdram_ctrl_axi.rd;
        ctrl_if.addr = sdram_ctrl_axi.addr;
        ctrl_if.write_data = sdram_ctrl_axi.write_data;

        sdram_ctrl_axi.read_data = ctrl_if.read_data;
        sdram_ctrl_axi.rvalid = ctrl_if.rvalid;
        sdram_ctrl_axi.wvalid = ctrl_if.wvalid;
        sdram_ctrl_axi.error = ctrl_if.error;
    end
end

always_ff @ (posedge clk) begin
    if(cpu_transaction) begin
        if(ctrl_if.rvalid) cpu_read_data <= ctrl_if.read_data;
        if(sdram_ack) cpu_transaction <= 0;
    end
    if(rst) begin
        data_cpu_read <= '0;
        cpu_transaction <= 0;
    end
end

// manage cpu transations
always_comb begin
    busy = 1;
    state_next = state;
    case(state)
        IDLE: begin
            busy = 0;
        end
        AXI_CMD: begin
            if(ctrl_if.rdy) state_next = AXI_WAIT;
        end
        AXI_WAIT: begin
        end
        CPU_CMD: begin end
        CPU_WAIT: begin end 

    if(sdram_ack) begin
        // done with transaction
        if(req_axi) state_next = AXI_CMD;
        else if(cpu_cycle) state_next = CPU_CMD;
    end

    endcase
end



    if (sdram_ack) cpu_transaction <= 0;

    if(ctrl_if.rvalid && cpu_transaction) begin
        data_cpu_read <= ctrl_if.read_data;
    end

    if ([]) begin
        cpu_transaction <= 0;
    end

    if(rst) begin
        data_cpu_read <= '0;
    end


always_ff @ (posedge clk) begin
    if (sdram_ack) begin
        axi_transaction <= 0;
        cpu_transaction <= 0;
    end
    if (rdy_axi & req_axi) begin
        axi_transaction <= 1'b1;
    end
    if (cpu_cycle) begin
        if (rdy_cpu) begin
            cpu_transaction <= 1'b1;
            stall_cpu <= 1'1;
        end
        else stall_cpu <= 1'0;
    end
    if (rst) begin
        cpu_transaction <= 0;
        axi_transaction <= 0;
        stall_cpu <= 0;
    end
end


always_comb begin
    ctrl_if.wr = '0;
    ctrl_if.rd = 0;
    ctrl_if.addr = '0;
    ctrl_if.write_data = '0;

    if (reqA) begin
        ctrl_if.wr = portA_if.wr;
        ctrl_if.rd = portA_if.rd;
        ctrl_if.addr = portA_if.addr;
        ctrl_if.write_data = portA_if.write_data;
    end
    else if (reqB)  begin
        ctrl_if.wr = portB_if.wr;
        ctrl_if.rd = portB_if.rd;
        ctrl_if.addr = portB_if.addr;
        ctrl_if.write_data = portB_if.write_data;
    end
end

always_comb begin
    portA_if.rdy = rdyA;
    portA_if.error = ctrl_if.error;

    if (usingA) begin
        portA_if.rvalid = ctrl_if.rvalid;
        portA_if.wvalid = ctrl_if.wvalid;
        portA_if.read_data = ctrl_if.read_data;
    end else begin
        portA_if.rvalid = 0;
        portA_if.wvalid = 0;
        portA_if.read_data = '0;
    end
end

always_comb begin
    portB_if.rdy = rdyB;
    portB_if.error = ctrl_if.error;

    if (usingB) begin
        portB_if.rvalid = ctrl_if.rvalid;
        portB_if.wvalid = ctrl_if.wvalid;
        portB_if.read_data = ctrl_if.read_data;
    end else begin
        portB_if.rvalid = 0;
        portB_if.wvalid = 0;
        portB_if.read_data = '0;
    end
end








logic busy;
logic [31:0] read_data;
logic ram_err;
logic gated_r1;
wire next_clk = gated_r1 != gated_r;
wire req = gated_rd_i | (gated_wr_i != 0);

always_ff @ (posedge clk_ram) begin
    if (rst)
        gated_r1 <= 0;
        busy <= 0;
        read_data <= 0;
        ram_err <= 0;
    else begin
        gated_r1 <= gated_r;
        if (ram_ack_i) begin
            busy <= 0;
            read_data <= ram_read_data_i;
            ram_err <= ram_error_i;
        end else if (next_clk) begin
            busy <= req;
            read_data <= 0;
            ram_err <= ram_error_i;
        end
    end
end


always_ff @ (posedge clk_ram) begin
    if (rst)
        ram_wr_o <= 0;
        ram_rd_o <= 0;
        ram_addr_o <= 0;
        ram_write_data_o <= 0;
    else begin
        if(next_clk & !busy) begin
            ram_wr_o <= gated_wr_i;
            ram_rd_o <= gated_rd_i;
            ram_addr_o <= gated_addr_i;
            ram_write_data_o <= gated_write_data_i;
        end else if (ram_ack_i) begin
            ram_wr_o <= 0;
            ram_rd_o <= 0;
            ram_addr_o <= 0;
            ram_write_data_o <= 0;
        end
    end
end

logic gated_r;
always_ff @ (posedge clk_gated) begin
    if (rst_gated)
        gated_r <= 0;
        gated_read_data_o <= 0;
        gated_wait_o <= 0;
        gated_err_o <= 0;
    else begin
        gated_r <= ~gated_r;
        gated_read_data_o <= read_data;
        gated_err_o <= ram_err;
        gated_wait_o <= req & busy;
    end
end

endmodule
