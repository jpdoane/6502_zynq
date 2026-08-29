`timescale 1ns/1ps

// clk_div.sv
//
// Generates a divided clock that ticks every DIV cycles of clk_master
module clk_div #(
    parameter int DIV = 24      // output period = DIV * clk_master period
)(
    input  logic clk_master,    // fast source clock
    input  logic rst_master,    // synchronous reset
    output logic clk_buf,       // buffered copy of clk_master, phase-matched to clk_div
    output logic rst_buf,       // buffered copy of rst_master
    input  logic clk_div_en,    // enable clk_div. Pull low to disable clk_div
    output logic clk_div,       // divided clock, ticks every DIV cycles of clk_master
    output logic rst_div,       // resigter reset on divided clock
    output logic cpu_cycle,     // high on clk_div cycles.
    output logic cpu_stall      // goes high for duration of disabled/masked clk_div cycle
);

    localparam int CNT_W = $clog2(DIV);

    logic [CNT_W-1:0] cnt;
    logic cpu_cycle_ungated;

    always_ff @(negedge clk_master) begin
        if (rst_master) begin
            cnt    <= '0;
            cpu_cycle_ungated <= 1'b0;
        end else begin
            if (cnt == CNT_W'(DIV - 1)) begin
                cnt    <= '0;
                cpu_cycle_ungated <= 1'b1;
            end else begin
                cnt    <= cnt + 1'b1;
                cpu_cycle_ungated <= 1'b0;
            end
        end
    end
    assign cpu_cycle = cpu_cycle_ungated & clk_div_en;

    BUFGCE BUFGCE_div (
        .O  (clk_div),
        .CE (cpu_cycle),
        .I  (clk_master)
    );

    BUFG BUFG_buf (
        .O  (clk_buf),
        .I  (clk_master)
    );

    // dont bother, just make this a false path...
    assign rst_buf = rst_master;

    // buffer the reset deassertion
    // logic rst_r1, rst_r2;
    // always @(posedge clk_buf or posedge rst_master) begin
    //     if(rst_master) begin
    //         rst_buf <= 1'b1;
    //         rst_r1 <= 1'b1;
    //         rst_r2 <= 1'b1;
    //     end else begin
    //         rst_r1 <= 1'b0;
    //         rst_r2 <= rst_r1;
    //         rst_buf <= rst_r2;
    //     end
    // end

    // register reset for slow clock
    logic rst_div_r;
    always_ff @(posedge clk_buf) begin
        if(cpu_cycle) begin
            rst_div_r <= 0;
            rst_div <= rst_div_r;
        end
        if (cpu_cycle_ungated) begin
            cpu_stall <= ~clk_div_en;
        end
        if(rst_buf) begin
            rst_div_r <= 1;
            rst_div <= 1;
            cpu_stall <= 0;
        end
    end    

endmodule
