`timescale 1ns/1ps

module zynq_6502
(
    input  [1:0]  SW,
    input  [3:0]  BTN,
    output [3:0]  LED,

    // SDRAM pins
    inout  logic [15:0] sdram_dq,
    output logic [12:0] sdram_a,
    output logic [1:0]  sdram_ba,
    output logic        clk_sdram,
    output logic        sdram_cke,
    output logic        sdram_we_n,
    output logic        sdram_cas_n,
    output logic        sdram_ras_n,
    output logic        sdram_cs_n,
    output logic [1:0]  sdram_dqm,

    // Zynq DDR and fixed IO
    inout [14:0] DDR_addr,
    inout [2:0]  DDR_ba,
    inout        DDR_cas_n,
    inout        DDR_ck_n,
    inout        DDR_ck_p,
    inout        DDR_cke,
    inout        DDR_cs_n,
    inout [3:0]  DDR_dm,
    inout [31:0] DDR_dq,
    inout [3:0]  DDR_dqs_n,
    inout [3:0]  DDR_dqs_p,
    inout        DDR_odt,
    inout        DDR_ras_n,
    inout        DDR_reset_n,
    inout        DDR_we_n,
    inout        FIXED_IO_ddr_vrn,
    inout        FIXED_IO_ddr_vrp,
    inout [53:0] FIXED_IO_mio,
    inout        FIXED_IO_ps_clk,
    inout        FIXED_IO_ps_porb,
    inout        FIXED_IO_ps_srstb
);
    localparam int AXIL_ADDR_WIDTH  = 32;
    localparam int SDRAM_COL_WIDTH  = 9;
    localparam int SDRAM_ROW_WIDTH  = 13;
    localparam int SDRAM_BANK_WIDTH = 2;
    localparam int SDRAM_ADDR_WIDTH = SDRAM_BANK_WIDTH + SDRAM_COL_WIDTH + SDRAM_ROW_WIDTH + 1;

    localparam int N_DEBUG_REGS = 16;
    logic [31:0] debug_w[N_DEBUG_REGS];
    logic [31:0] debug_r[N_DEBUG_REGS];
    logic [N_DEBUG_REGS-1:0] debug_wflag;

    // Clocks / resets
    localparam real AXI_FREQ_MHZ   = 50.0;

    wire ACLK;                      // 50 MHz from FCLK_CLK1 (drives all PL logic)
    wire ARST;                      // active-high synchronous reset
    wire clk_axi;                   // buffered ACLK
    wire rst_axi;                   // registered ARST

    // cpu is run on slower divided clock
    localparam CPU_CLK_DIV = 24;    
    logic clk_cpu;                  // ACLK / CPU_CLK_DIV divided clock
    (* mark_debug = "true" *) logic cpu_clk_en;
                                   // clk_cpu enable.  Pull this low to stall cpu
    (* mark_debug = "true" *) logic cpu_cycle;
                                    // high for cycles of clk_cpu.  use as enable for sdram interface
    logic rst_cpu_ps;               // reset from PS, registered on clk_cpu 
    (* mark_debug = "true" *) wire  rst_cpu_ext = rst_cpu_btn | rst_cpu_ps;
                                    // reset cpu from PS or button

    (* mark_debug = "true" *) logic cpu_halt;

    // axil interface to dual_master_sdram
    logic [31:0] axil_sdram_awaddr;
    logic        axil_sdram_awvalid;
    logic        axil_sdram_awready;
    logic [31:0] axil_sdram_wdata;
    logic [3:0]  axil_sdram_wstrb;
    logic        axil_sdram_wvalid;
    logic        axil_sdram_wready;
    logic [1:0]  axil_sdram_bresp;
    logic        axil_sdram_bvalid;
    logic        axil_sdram_bready;
    logic [31:0] axil_sdram_araddr;
    logic        axil_sdram_arvalid;
    logic        axil_sdram_arready;
    logic [31:0] axil_sdram_rdata;
    logic [1:0]  axil_sdram_rresp;
    logic        axil_sdram_rvalid;
    logic        axil_sdram_rready;

    // axil interface to debug registers
    logic [31:0] axil_reg_awaddr;
    logic        axil_reg_awvalid;
    logic        axil_reg_awready;
    logic [31:0] axil_reg_wdata;
    logic [3:0]  axil_reg_wstrb;
    logic        axil_reg_wvalid;
    logic        axil_reg_wready;
    logic [1:0]  axil_reg_bresp;
    logic        axil_reg_bvalid;
    logic        axil_reg_bready;
    logic [31:0] axil_reg_araddr;
    logic        axil_reg_arvalid;
    logic        axil_reg_arready;
    logic [31:0] axil_reg_rdata;
    logic [1:0]  axil_reg_rresp;
    logic        axil_reg_rvalid;
    logic        axil_reg_rready;

    // SDRAM control signals (cpu_sdram -> dual_master_sdram)
    (* mark_debug = "true" *) logic [3:0]                  cpu_sdram_wr;
    (* mark_debug = "true" *) logic [SDRAM_ADDR_WIDTH-1:0] cpu_sdram_addr;
    (* mark_debug = "true" *) logic [31:0]                 cpu_sdram_write_data;
    (* mark_debug = "true" *) logic [31:0]                 cpu_sdram_read_data;
    (* mark_debug = "true" *) logic                        cpu_sdram_rdy;

    // SDRAM control signals (dual_master_sdram -> sdram_core)
    (* mark_debug = "true" *) logic [3:0]                     ctrl_wr;
    (* mark_debug = "true" *) logic                           ctrl_rd;
    (* mark_debug = "true" *) logic [SDRAM_ADDR_WIDTH-1:0]    ctrl_addr;
    (* mark_debug = "true" *) logic [31:0]                    ctrl_write_data;
    (* mark_debug = "true" *) logic                           ctrl_rdy;
    (* mark_debug = "true" *) logic                           ctrl_rvalid;
    (* mark_debug = "true" *) logic                           ctrl_wvalid;
    (* mark_debug = "true" *) logic                           ctrl_error;
    (* mark_debug = "true" *) logic [31:0]                    ctrl_read_data;

    // SDRAM device signals: sdram_core -> sdram_io
    logic        dev_cke;
    logic        dev_cs;
    logic [2:0]  dev_cmd;
    logic [1:0]  dev_dqm;
    logic [SDRAM_ROW_WIDTH-1:0] dev_addr;
    logic [1:0]  dev_ba;
    logic [15:0] dev_write_data;
    logic        dev_wr_en;
    logic [15:0] dev_read_data;

    //  I/O buttons and leds
    wire rst_sys =      BTN[0];
    wire rst_cpu_btn =  BTN[1];
    wire cpu_irq =      BTN[2];
    wire cpu_nmi =      BTN[3];
    wire cpu_rdy =      1;

    assign LED[3:0] =   debug_r[2][3:0]; // cpu addr...

    // clock divider
    clk_div #(
        .DIV(24)
    ) u_clk_div (
        .clk_master (ACLK),
        .rst_master (ARST),
        .clk_buf    (clk_axi),
        .rst_buf    (rst_axi),
        .clk_div_en (cpu_clk_en),
        .clk_div    (clk_cpu),
        .rst_div    (rst_cpu_ps),
        .cpu_cycle (cpu_cycle),
        .cpu_stall (cpu_stall)
    );


    //cpu
    (* mark_debug = "true" *) logic [15:0] addr_cpu;
    (* mark_debug = "true" *) logic [7:0] data_cpu_rd, data_cpu_wr;
    (* mark_debug = "true" *) logic cpu_rw;

    cpu_debug #(
        .N_DEBUG_REGS(N_DEBUG_REGS)
    ) u_cpu_debug (
        .clk_axi(clk_axi),
        .rst_axi(rst_axi),
        .clk_cpu(clk_cpu),
        .rst_cpu_ext(rst_cpu_ext), 
        .cpu_cycle(cpu_cycle),
        .halt(cpu_halt),
        .addr(addr_cpu),
        .data_wr(data_cpu_wr),
        .rw(cpu_rw),
        .data_rd(data_cpu_rd),
        .debug_r(debug_r),
        .debug_w(debug_w),
        .debug_wflag(debug_wflag)
    );
    assign cpu_clk_en = cpu_sdram_rdy & !cpu_halt;

    // convert 8bit cpu bus to 32bit sdram bus
    logic[1:0] byte_sel, byte_sel_r;
    always_ff @(posedge clk_cpu) byte_sel_r <= byte_sel;

    assign cpu_sdram_write_data = {data_cpu_wr,data_cpu_wr,data_cpu_wr,data_cpu_wr};
    assign cpu_sdram_addr = {addr_cpu[15:2], 2'b0};
    assign byte_sel = addr_cpu[1:0];
    always_comb begin
        case (byte_sel_r)
            2'b00: data_cpu_rd = cpu_sdram_read_data[ 7: 0];
            2'b01: data_cpu_rd = cpu_sdram_read_data[15: 8];
            2'b10: data_cpu_rd = cpu_sdram_read_data[23:16];
            2'b11: data_cpu_rd = cpu_sdram_read_data[31:24];
        endcase

        if (cpu_rw) cpu_sdram_wr = '0;
        else    case (byte_sel)
                    2'b00: cpu_sdram_wr = 4'b0001;
                    2'b01: cpu_sdram_wr = 4'b0010;
                    2'b10: cpu_sdram_wr = 4'b0100;
                    2'b11: cpu_sdram_wr = 4'b1000;
                endcase
    end

    dual_master_sdram #(
        .ADDR_WIDTH(SDRAM_ADDR_WIDTH),
        .DATA_WIDTH(32)
    ) u_dual_master (
        .clk(clk_axi),
        .rst(rst_axi),
        .axil_awaddr (axil_sdram_awaddr[SDRAM_ADDR_WIDTH-1:0]),
        .axil_awvalid(axil_sdram_awvalid),
        .axil_awready(axil_sdram_awready),
        .axil_wdata  (axil_sdram_wdata),
        .axil_wstrb  (axil_sdram_wstrb),
        .axil_wvalid (axil_sdram_wvalid),
        .axil_wready (axil_sdram_wready),
        .axil_bresp  (axil_sdram_bresp),
        .axil_bvalid (axil_sdram_bvalid),
        .axil_bready (axil_sdram_bready),
        .axil_araddr (axil_sdram_araddr[SDRAM_ADDR_WIDTH-1:0]),
        .axil_arvalid(axil_sdram_arvalid),
        .axil_arready(axil_sdram_arready),
        .axil_rdata  (axil_sdram_rdata),
        .axil_rresp  (axil_sdram_rresp),
        .axil_rvalid (axil_sdram_rvalid),
        .axil_rready (axil_sdram_rready),

        // cpu memory port
        .portB_en        (cpu_cycle),       // every cycle of cpu is a memopry transaction
        .portB_wr        (cpu_sdram_wr),
        .portB_addr      (cpu_sdram_addr),
        .portB_write_data(cpu_sdram_write_data),
        .portB_read_data (cpu_sdram_read_data),
        .portB_rdy       (cpu_sdram_rdy),

        // SDRAM controller port
        .sdram_ctrl_wr        (ctrl_wr),
        .sdram_ctrl_rd        (ctrl_rd),
        .sdram_ctrl_addr      (ctrl_addr),
        .sdram_ctrl_write_data(ctrl_write_data),
        .sdram_ctrl_rdy       (ctrl_rdy),
        .sdram_ctrl_rvalid    (ctrl_rvalid),
        .sdram_ctrl_wvalid    (ctrl_wvalid),
        .sdram_ctrl_error     (ctrl_error),
        .sdram_ctrl_read_data (ctrl_read_data)
    );

    // -----------------------------------------------------------------------
    // SDRAM controller
    // -----------------------------------------------------------------------
    sdram_core #(
        .FREQ_MHZ   (AXI_FREQ_MHZ),
        .DATA_WIDTH (32),
        .ADDR_WIDTH (SDRAM_ADDR_WIDTH),
        .COL_WIDTH  (SDRAM_COL_WIDTH),
        .ROW_WIDTH  (SDRAM_ROW_WIDTH),
        .BANK_WIDTH (SDRAM_BANK_WIDTH)
    ) u_sdram_core (
        .clk            (clk_axi),
        .rst            (rst_axi),
        .ctrl_wr        (ctrl_wr),
        .ctrl_rd        (ctrl_rd),
        .ctrl_addr      (ctrl_addr),
        .ctrl_write_data(ctrl_write_data),
        .ctrl_rdy       (ctrl_rdy),
        .ctrl_rvalid    (ctrl_rvalid),
        .ctrl_wvalid    (ctrl_wvalid),
        .ctrl_error     (ctrl_error),
        .ctrl_read_data (ctrl_read_data),
        .dev_cke        (dev_cke),
        .dev_cs         (dev_cs),
        .dev_cmd        (dev_cmd),
        .dev_dqm        (dev_dqm),
        .dev_addr       (dev_addr),
        .dev_ba         (dev_ba),
        .dev_write_data (dev_write_data),
        .dev_wr_en      (dev_wr_en),
        .dev_read_data  (dev_read_data)
    );


    // -----------------------------------------------------------------------
    // Zynq PS block design (for axi)
    // -----------------------------------------------------------------------
    zynq_ps_axi u_zynq
    (
        .ACLK_in          (clk_axi),        // buffered ACLK
        .ARST             (ARST),
        .ARST_in          (rst_sys),
        .CLK0             (),               // 100 MHz -- unused
        .CLK1             (ACLK),           // 50 MHz  -- main PL clock
        .DDR_addr         (DDR_addr),
        .DDR_ba           (DDR_ba),
        .DDR_cas_n        (DDR_cas_n),
        .DDR_ck_n         (DDR_ck_n),
        .DDR_ck_p         (DDR_ck_p),
        .DDR_cke          (DDR_cke),
        .DDR_cs_n         (DDR_cs_n),
        .DDR_dm           (DDR_dm),
        .DDR_dq           (DDR_dq),
        .DDR_dqs_n        (DDR_dqs_n),
        .DDR_dqs_p        (DDR_dqs_p),
        .DDR_odt          (DDR_odt),
        .DDR_ras_n        (DDR_ras_n),
        .DDR_reset_n      (DDR_reset_n),
        .DDR_we_n         (DDR_we_n),
        .FIXED_IO_ddr_vrn (FIXED_IO_ddr_vrn),
        .FIXED_IO_ddr_vrp (FIXED_IO_ddr_vrp),
        .FIXED_IO_mio     (FIXED_IO_mio),
        .FIXED_IO_ps_clk  (FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb (FIXED_IO_ps_porb),
        .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),

        // M00_AXI_0 -> dual_master_sdram
        .M00_AXI_0_araddr (axil_sdram_araddr),
        .M00_AXI_0_arready(axil_sdram_arready),
        .M00_AXI_0_arvalid(axil_sdram_arvalid),
        .M00_AXI_0_awaddr (axil_sdram_awaddr),
        .M00_AXI_0_awready(axil_sdram_awready),
        .M00_AXI_0_awvalid(axil_sdram_awvalid),
        .M00_AXI_0_bready (axil_sdram_bready),
        .M00_AXI_0_bresp  (axil_sdram_bresp),
        .M00_AXI_0_bvalid (axil_sdram_bvalid),
        .M00_AXI_0_rdata  (axil_sdram_rdata),
        .M00_AXI_0_rready (axil_sdram_rready),
        .M00_AXI_0_rresp  (axil_sdram_rresp),
        .M00_AXI_0_rvalid (axil_sdram_rvalid),
        .M00_AXI_0_wdata  (axil_sdram_wdata),
        .M00_AXI_0_wready (axil_sdram_wready),
        .M00_AXI_0_wstrb  (axil_sdram_wstrb),
        .M00_AXI_0_wvalid (axil_sdram_wvalid),

        // M01_AXI_0 -> debug regs
        .M01_AXI_0_araddr (axil_reg_araddr),
        .M01_AXI_0_arready(axil_reg_arready),
        .M01_AXI_0_arvalid(axil_reg_arvalid),
        .M01_AXI_0_awaddr (axil_reg_awaddr),
        .M01_AXI_0_awready(axil_reg_awready),
        .M01_AXI_0_awvalid(axil_reg_awvalid),
        .M01_AXI_0_bready (axil_reg_bready),
        .M01_AXI_0_bresp  (axil_reg_bresp),
        .M01_AXI_0_bvalid (axil_reg_bvalid),
        .M01_AXI_0_rdata  (axil_reg_rdata),
        .M01_AXI_0_rready (axil_reg_rready),
        .M01_AXI_0_rresp  (axil_reg_rresp),
        .M01_AXI_0_rvalid (axil_reg_rvalid),
        .M01_AXI_0_wdata  (axil_reg_wdata),
        .M01_AXI_0_wready (axil_reg_wready),
        .M01_AXI_0_wstrb  (axil_reg_wstrb),
        .M01_AXI_0_wvalid (axil_reg_wvalid)
    );

    sdram_io #(
        .CLK_MHZ(AXI_FREQ_MHZ)
    ) u_sdram_io (
        .clk           (clk_axi),
        .rst           (rst_axi),
        .dev_cke       (dev_cke),
        .dev_cs        (dev_cs),
        .dev_cmd       (dev_cmd),
        .dev_dqm       (dev_dqm),
        .dev_addr      (dev_addr),
        .dev_ba        (dev_ba),
        .dev_write_data(dev_write_data),
        .dev_wr_en     (dev_wr_en),
        .dev_read_data (dev_read_data),
        .clk_sdram     (clk_sdram),
        .sdram_cke     (sdram_cke),
        .sdram_cs_n    (sdram_cs_n),
        .sdram_ras_n   (sdram_ras_n),
        .sdram_cas_n   (sdram_cas_n),
        .sdram_we_n    (sdram_we_n),
        .sdram_dqm     (sdram_dqm),
        .sdram_a       (sdram_a),
        .sdram_ba      (sdram_ba),
        .sdram_dq      (sdram_dq)
    );    

    axil_regs #(
        .ADDR_WIDTH(AXIL_ADDR_WIDTH),
        .N_REGS(N_DEBUG_REGS)
    ) u_debug_regs (
    .clk(clk_axi),
    .rst(rst_axi),
    .axil_awaddr(axil_reg_awaddr),
    .axil_awvalid(axil_reg_awvalid),
    .axil_awready(axil_reg_awready),
    .axil_wdata(axil_reg_wdata),
    .axil_wstrb(axil_reg_wstrb),
    .axil_wvalid(axil_reg_wvalid),
    .axil_wready(axil_reg_wready),
    .axil_bresp(axil_reg_bresp),
    .axil_bvalid(axil_reg_bvalid),
    .axil_bready(axil_reg_bready),
    .axil_araddr(axil_reg_araddr),
    .axil_arvalid(axil_reg_arvalid),
    .axil_arready(axil_reg_arready),
    .axil_rdata(axil_reg_rdata),
    .axil_rresp(axil_reg_rresp),
    .axil_rvalid(axil_reg_rvalid),
    .axil_rready(axil_reg_rready),
    .regs_o(debug_w),
    .regs_i(debug_r),
    .regs_o_flag(debug_wflag)
);



endmodule
