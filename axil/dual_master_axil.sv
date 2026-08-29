`timescale 1ns/1ps

module dual_master_axil #(
    parameter int ADDR_WIDTH = 25,
    parameter int DATA_WIDTH = 32,
    parameter int WORD_LEN   = DATA_WIDTH/8
)(
    input  logic clk,
    input  logic rst,

    // AXI-Lite Manager 0
    input  logic [ADDR_WIDTH-1:0]   awaddrM0,
    input  logic                    awvalidM0,
    output logic                    awreadyM0,
    input  logic [DATA_WIDTH-1:0]   wdataM0,
    input  logic [WORD_LEN-1:0]     wstrbM0,
    input  logic                    wvalidM0,
    output logic                    wreadyM0,
    output logic [1:0]              brespM0,
    output logic                    bvalidM0,
    input  logic                    breadyM0,
    input  logic [ADDR_WIDTH-1:0]   araddrM0,
    input  logic                    arvalidM0,
    output logic                    arreadyM0,
    output logic [DATA_WIDTH-1:0]   rdataM0,
    output logic [1:0]              rrespM0,
    output logic                    rvalidM0,
    input  logic                    rreadyM0,

    // AXI-Lite Manager 1
    input  logic [ADDR_WIDTH-1:0]   awaddrM1,
    input  logic                    awvalidM1,
    output logic                    awreadyM1,
    input  logic [DATA_WIDTH-1:0]   wdataM1,
    input  logic [WORD_LEN-1:0]     wstrbM1,
    input  logic                    wvalidM1,
    output logic                    wreadyM1,
    output logic [1:0]              brespM1,
    output logic                    bvalidM1,
    input  logic                    breadyM1,
    input  logic [ADDR_WIDTH-1:0]   araddrM1,
    input  logic                    arvalidM1,
    output logic                    arreadyM1,
    output logic [DATA_WIDTH-1:0]   rdataM1,
    output logic [1:0]              rrespM1,
    output logic                    rvalidM1,
    input  logic                    rreadyM1,

    // AXI-Lite Sub
    output logic [ADDR_WIDTH-1:0]   awaddrS0,
    output logic                    awvalidS0,
    input  logic                    awreadyS0,
    output logic [DATA_WIDTH-1:0]   wdataS0,
    output logic [WORD_LEN-1:0]     wstrbS0,
    output logic                    wvalidS0,
    input  logic                    wreadyS0,
    input  logic [1:0]              brespS0,
    input  logic                    bvalidS0,
    output logic                    breadyS0,
    output logic [ADDR_WIDTH-1:0]   araddrS0,
    output logic                    arvalidS0,
    input  logic                    arreadyS0,
    input  logic [DATA_WIDTH-1:0]   rdataS0,
    input  logic [1:0]              rrespS0,
    input  logic                    rvalidS0,
    output logic                    rreadyS0

);

    wire rd_req0 = arvalidM0;
    wire wr_req0 = awvalidM0 & wvalidM0;
    wire rd_req1 = arvalidM1;
    wire wr_req1 = awvalidM1 & wvalidM1;
    wire rd_complete  = rvalidS0 && rreadyS0;
    wire wr_complete  = bvalidS0 && breadyS0;

    logic rd_busy, rd_owner;
    logic wr_busy, wr_owner;

    // arbitrartion logic    
    wire wr_grant0 = (!wr_busy) && wr_req0;
    wire wr_grant1 = (!wr_busy) && wr_req1 && !wr_grant0;
    wire rd_grant0 = (!rd_busy) && rd_req0;
    wire rd_grant1 = (!rd_busy) && rd_req1 && !rd_grant1;

    always_ff @(posedge clk) begin
        if(rd_grant0) begin
            rd_busy <= 1;
            rd_owner <= 0;
        end
        if(rd_grant1) begin
            rd_busy <= 1;
            rd_owner <= 1;
        end
        if(rd_complete) rd_busy <= 0;

        if(wr_grant0) begin
            wr_busy <= 1;
            wr_owner <= 0;
        end
        if(wr_grant1) begin
            wr_busy <= 1;
            wr_owner <= 1;
        end
        if(wr_complete) wr_busy <= 0;

        if(rst) begin
            wr_busy <= 0;
            wr_owner <= 0;
            rd_busy <= 0;
            rd_owner <= 0;
        end
    end

    // connect active manager
    always_comb begin
        awaddrS0 = '0;
        awvalidS0 = '0;
        wdataS0 = '0;
        wstrbS0 = '0;
        wvalidS0 = '0;
        breadyS0 = '0;
        araddrS0 = '0;
        arvalidS0 = '0;
        rreadyS0 = '0;

        awreadyM0 = '0;
        wreadyM0 = '0;
        brespM0 = '0;
        bvalidM0 = '0;
        arreadyM0 = '0;
        rdataM0 = '0;
        rrespM0 = '0;
        rvalidM0 = '0;

        awreadyM1 = '0;
        wreadyM1 = '0;
        brespM1 = '0;
        bvalidM1 = '0;
        arreadyM1 = '0;
        rdataM1 = '0;
        rrespM1 = '0;
        rvalidM1 = '0;


        if (wr_grant0) begin
            awaddrS0 = awaddrM0;
            awvalidS0 = awvalidM0;
            wdataS0 = wdataM0;
            wstrbS0 = wstrbM0;
            wvalidS0 = wvalidM0;
            awreadyM0 = awreadyS0;
            wreadyM0 = wreadyS0;
        end
        if (wr_grant1) begin
            awaddrS0 = awaddrM1;
            awvalidS0 = awvalidM1;
            wdataS0 = wdataM1;
            wstrbS0 = wstrbM1;
            wvalidS0 = wvalidM1;
            awreadyM1 = awreadyS0;
            wreadyM1 = wreadyS0;
        end 
        if (wr_busy) begin
            if (wr_owner == 0) begin
                breadyS0 = breadyM0;
                brespM0 = brespS0;
                bvalidM0 = bvalidS0;
            end
            else if (wr_owner == 1) begin
                breadyS0 = breadyM1;
                brespM1 = brespS0;
                bvalidM1 = bvalidS0;
            end
        end

        if (rd_grant0) begin
            araddrS0 = araddrM0;
            arvalidS0 = arvalidM0;
            arreadyM0 = arreadyS0;
        end
        else if (rd_grant1) begin
            araddrS0 = araddrM1;
            arvalidS0 = arvalidM1;
            arreadyM1 = arreadyS0;
        end
        if (rd_busy) begin
            if (rd_owner == 0) begin    
                rreadyS0 = rreadyM0;
                rdataM0 = rdataS0;
                rrespM0 = rrespS0;
                rvalidM0 = rvalidS0;
            end
            else if (rd_owner == 1) begin    
                rreadyS0 = rreadyM1;
                rdataM1 = rdataS0;
                rrespM1 = rrespS0;
                rvalidM1 = rvalidS0;
            end
        end
    end


endmodule
