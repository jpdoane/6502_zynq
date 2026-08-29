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
    (* mark_debug = "true" *) logic cpu_stall;
    (* mark_debug = "true" *) logic cpu_cycle;
                                    // high for cycles of clk_cpu.  use as enable for sdram interface
    logic rst_cpu_ps;               // reset from PS, registered on clk_cpu 
    (* mark_debug = "true" *) wire  rst_cpu_ext = rst_cpu_btn | rst_cpu_ps;
                                    // reset cpu from PS or button

    (* mark_debug = "true" *) logic cpu_halt;

    // axil interface to sdram
    logic [SDRAM_ADDR_WIDTH-1:0] sdram_awaddr;
    logic        sdram_awvalid;
    logic        sdram_awready;
    logic [31:0] sdram_wdata;
    logic [3:0]  sdram_wstrb;
    logic        sdram_wvalid;
    logic        sdram_wready;
    logic [1:0]  sdram_bresp;
    logic        sdram_bvalid;
    logic        sdram_bready;
    logic [SDRAM_ADDR_WIDTH-1:0] sdram_araddr;
    logic        sdram_arvalid;
    logic        sdram_arready;
    logic [31:0] sdram_rdata;
    logic [1:0]  sdram_rresp;
    logic        sdram_rvalid;
    logic        sdram_rready;

    // axil interface to cpu
    logic [SDRAM_ADDR_WIDTH-1:0] cpu_awaddr;
    logic        cpu_awvalid;
    logic        cpu_awready;
    logic [31:0] cpu_wdata;
    logic [3:0]  cpu_wstrb;
    logic        cpu_wvalid;
    logic        cpu_wready;
    logic [1:0]  cpu_bresp;
    logic        cpu_bvalid;
    logic        cpu_bready;
    logic [SDRAM_ADDR_WIDTH-1:0] cpu_araddr;
    logic        cpu_arvalid;
    logic        cpu_arready;
    logic [31:0] cpu_rdata;
    logic [1:0]  cpu_rresp;
    logic        cpu_rvalid;
    logic        cpu_rready;

    // axil interface to PS
    logic [SDRAM_ADDR_WIDTH-1:0] ps_awaddr;
    logic        ps_awvalid;
    logic        ps_awready;
    logic [31:0] ps_wdata;
    logic [3:0]  ps_wstrb;
    logic        ps_wvalid;
    logic        ps_wready;
    logic [1:0]  ps_bresp;
    logic        ps_bvalid;
    logic        ps_bready;
    logic [SDRAM_ADDR_WIDTH-1:0] ps_araddr;
    logic        ps_arvalid;
    logic        ps_arready;
    logic [31:0] ps_rdata;
    logic [1:0]  ps_rresp;
    logic        ps_rvalid;
    logic        ps_rready;

    // axil interface to debug registers
    logic [SDRAM_ADDR_WIDTH-1:0] reg_awaddr;
    logic        reg_awvalid;
    logic        reg_awready;
    logic [31:0] reg_wdata;
    logic [3:0]  reg_wstrb;
    logic        reg_wvalid;
    logic        reg_wready;
    logic [1:0]  reg_bresp;
    logic        reg_bvalid;
    logic        reg_bready;
    logic [SDRAM_ADDR_WIDTH-1:0] reg_araddr;
    logic        reg_arvalid;
    logic        reg_arready;
    logic [31:0] reg_rdata;
    logic [1:0]  reg_rresp;
    logic        reg_rvalid;
    logic        reg_rready;

    // SDRAM control signals (cpu_sdram -> dual_master_sdram)
    (* mark_debug = "true" *) logic [3:0]                  cpu_sdram_wr;
    (* mark_debug = "true" *) logic [SDRAM_ADDR_WIDTH-1:0] cpu_sdram_addr;
    (* mark_debug = "true" *) logic [31:0]                 cpu_sdram_write_data;
    (* mark_debug = "true" *) logic [31:0]                 cpu_sdram_read_data;
    (* mark_debug = "true" *) logic                        cpu_sdram_complete;
    (* mark_debug = "true" *) logic                        cpu_sdram_err;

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
        .clk_div    (clk_cpu),
        .rst_div    (rst_cpu_ps),
        .clk_div_cycle (cpu_cycle)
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
        .ready(cpu_ready),
        .halt(cpu_halt),
        .addr(addr_cpu),
        .data_wr(data_cpu_wr),
        .rw(cpu_rw),
        .data_rd(data_cpu_rd),
        .debug_r(debug_r),
        .debug_w(debug_w),
        .debug_wflag(debug_wflag)
    );
    assign cpu_rdy = !cpu_halt || !cpu_sdram_complete;


    cpu_ram_axil #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .BASE_ADDR(BASE_ADDR)
    ) u_cpu_ram_axil (
        .clk(clk_axi),
        .rst(rst_axi),
        .clk_cpu(clk_cpu),
        .cpu_valid(cpu_cycle),
        .addr(addr_cpu),
        .rw(cpu_rw),
        .data_wr(data_cpu_wr),
        .data_rd(data_cpu_rd),
        .transaction_error(cpu_sdram_err),
        .transaction_complete(cpu_sdram_complete),
        .awaddr(cpu_awaddr[SDRAM_ADDR_WIDTH-1:0]),
        .awvalid(cpu_awvalid),
        .awready(cpu_awready),
        .wdata(cpu_wdata),
        .wstrb(cpu_wstrb),
        .wvalid(cpu_wvalid),
        .wready(cpu_wready),
        .bresp(cpu_bresp),
        .bvalid(cpu_bvalid),
        .bready(cpu_bready),
        .araddr(cpu_araddr),
        .arvalid(cpu_arvalid),
        .arready(cpu_arready),
        .rdata(cpu_rdata),
        .rresp(cpu_rresp),
        .rvalid(cpu_rvalid),
        .rready(cpu_rready)
    );
    

    dual_master_axil #(
        .ADDR_WIDTH(SDRAM_ADDR_WIDTH),
    ) u_dual_master (
        .clk(clk_axi),
        .rst(rst_axi),
        .awaddrM0  (ps_awaddr),
        .awvalidM0 (ps_awvalid),
        .awreadyM0 (ps_awready),
        .wdataM0   (ps_wdata),
        .wstrbM0   (ps_wstrb),
        .wvalidM0  (ps_wvalid),
        .wreadyM0  (ps_wready),
        .brespM0   (ps_bresp),
        .bvalidM0  (ps_bvalid),
        .breadyM0  (ps_bready),
        .araddrM0  (ps_araddr),
        .arvalidM0 (ps_arvalid),
        .arreadyM0 (ps_arready),
        .rdataM0   (ps_rdata),
        .rrespM0   (ps_rresp),
        .rvalidM0  (ps_rvalid),
        .rreadyM0  (ps_rready),
        .awaddrM1  (cpu_awaddr),
        .awvalidM1 (cpu_awvalid),
        .awreadyM1 (cpu_awready),
        .wdataM1   (cpu_wdata),
        .wstrbM1   (cpu_wstrb),
        .wvalidM1  (cpu_wvalid),
        .wreadyM1  (cpu_wready),
        .brespM1   (cpu_bresp),
        .bvalidM1  (cpu_bvalid),
        .breadyM1  (cpu_bready),
        .araddrM1  (cpu_araddr),
        .arvalidM1 (cpu_arvalid),
        .arreadyM1 (cpu_arready),
        .rdataM1   (cpu_rdata),
        .rrespM1   (cpu_rresp),
        .rvalidM1  (cpu_rvalid),
        .rreadyM1  (cpu_rready),
        .awaddrS0  (sdram_awaddr),
        .awvalidS0 (sdram_awvalid),
        .awreadyS0 (sdram_awready),
        .wdataS0   (sdram_wdata),
        .wstrbS0   (sdram_wstrb),
        .wvalidS0  (sdram_wvalid),
        .wreadyS0  (sdram_wready),
        .brespS0   (sdram_bresp),
        .bvalidS0  (sdram_bvalid),
        .breadyS0  (sdram_bready),
        .araddrS0  (sdram_araddr),
        .arvalidS0 (sdram_arvalid),
        .arreadyS0 (sdram_arready),
        .rdataS0   (sdram_rdata),
        .rrespS0   (sdram_rresp),
        .rvalidS0  (sdram_rvalid),
        .rreadyS0  (sdram_rready),
    );

    axil_sdram #(
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_axil_sdram (
        .clk_axi(clk_axi),
        .rst_axi(rst_axi),
        .axil_awaddr(sdram_awaddr),
        .axil_awvalid(sdram_awvalid),
        .axil_awready(sdram_awready),
        .axil_wdata(sdram_wdata),
        .axil_wstrb(sdram_wstrb),
        .axil_wvalid(sdram_wvalid),
        .axil_wready(sdram_wready),
        .axil_bresp(sdram_bresp),
        .axil_bvalid(sdram_bvalid),
        .axil_bready(sdram_bready),
        .axil_araddr(sdram_araddr),
        .axil_arvalid(sdram_arvalid),
        .axil_arready(sdram_arready),
        .axil_rdata(sdram_rdata),
        .axil_rresp(sdram_rresp),
        .axil_rvalid(sdram_rvalid),
        .axil_rready(sdram_rready),
        .ctrl_wr(ctrl_wr),
        .ctrl_rd(ctrl_rd),
        .ctrl_addr(ctrl_addr),
        .ctrl_write_data(ctrl_write_data),
        .ctrl_rdy(ctrl_rdy),
        .ctrl_rvalid(ctrl_rvalid),
        .ctrl_wvalid(ctrl_wvalid),
        .ctrl_error(ctrl_error),
        .ctrl_read_data(ctrl_read_data)
    );
    
    

    // -----------------------------------------------------------------------
    // SDRAM controller
    // -----------------------------------------------------------------------
    sdram_core #(
        .FREQ_MHZ   (AXI_FREQ_MHZ),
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
        .M00_AXI_0_araddr (ps_araddr),
        .M00_AXI_0_arready(ps_arready),
        .M00_AXI_0_arvalid(ps_arvalid),
        .M00_AXI_0_awaddr (ps_awaddr),
        .M00_AXI_0_awready(ps_awready),
        .M00_AXI_0_awvalid(ps_awvalid),
        .M00_AXI_0_bready (ps_bready),
        .M00_AXI_0_bresp  (ps_bresp),
        .M00_AXI_0_bvalid (ps_bvalid),
        .M00_AXI_0_rdata  (ps_rdata),
        .M00_AXI_0_rready (ps_rready),
        .M00_AXI_0_rresp  (ps_rresp),
        .M00_AXI_0_rvalid (ps_rvalid),
        .M00_AXI_0_wdata  (ps_wdata),
        .M00_AXI_0_wready (ps_wready),
        .M00_AXI_0_wstrb  (ps_wstrb),
        .M00_AXI_0_wvalid (ps_wvalid),

        // M01_AXI_0 -> debug regs
        .M01_AXI_0_araddr (reg_araddr),
        .M01_AXI_0_arready(reg_arready),
        .M01_AXI_0_arvalid(reg_arvalid),
        .M01_AXI_0_awaddr (reg_awaddr),
        .M01_AXI_0_awready(reg_awready),
        .M01_AXI_0_awvalid(reg_awvalid),
        .M01_AXI_0_bready (reg_bready),
        .M01_AXI_0_bresp  (reg_bresp),
        .M01_AXI_0_bvalid (reg_bvalid),
        .M01_AXI_0_rdata  (reg_rdata),
        .M01_AXI_0_rready (reg_rready),
        .M01_AXI_0_rresp  (reg_rresp),
        .M01_AXI_0_rvalid (reg_rvalid),
        .M01_AXI_0_wdata  (reg_wdata),
        .M01_AXI_0_wready (reg_wready),
        .M01_AXI_0_wstrb  (reg_wstrb),
        .M01_AXI_0_wvalid (reg_wvalid)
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
    .axil_awaddr(reg_awaddr),
    .axil_awvalid(reg_awvalid),
    .axil_awready(reg_awready),
    .axil_wdata(reg_wdata),
    .axil_wstrb(reg_wstrb),
    .axil_wvalid(reg_wvalid),
    .axil_wready(reg_wready),
    .axil_bresp(reg_bresp),
    .axil_bvalid(reg_bvalid),
    .axil_bready(reg_bready),
    .axil_araddr(reg_araddr),
    .axil_arvalid(reg_arvalid),
    .axil_arready(reg_arready),
    .axil_rdata(reg_rdata),
    .axil_rresp(reg_rresp),
    .axil_rvalid(reg_rvalid),
    .axil_rready(reg_rready),
    .regs_o(debug_w),
    .regs_i(debug_r),
    .regs_o_flag(debug_wflag)
);



endmodule
