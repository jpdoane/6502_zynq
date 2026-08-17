`timescale 1ns/1ps

// tb_6502_sdram.sv
//
// Integration testbench: 6502 CPU + SDRAM subsystem.
//
// Instantiates:
//   cpu_debug_sdram  -- cpu_debug wrapper with clock gating and byte-sel mux
//   dual_master_sdram
//   sdram_core
//   MT48LC8M16A2     -- SDRAM behavioural model
//   axil_regs        -- debug register file (AXI-driven by TB)
//
// The Zynq PS (zynq_ps_axi) and sdram_io (ODDR/IOB) are replaced by
// behavioural AXI-Lite driver tasks in the testbench.
//
// Test sequence:
//   1. Reset / SDRAM init
//   2. Load simple.bin into SDRAM via AXI writes
//   3. Release CPU reset, issue dbg_run
//   4. Poll PC via debug regs until JMP done trap at 0x040C
//   5. Verify A == 0x08 and mem[0x0200] == 0x08

module tb_6502_sdram;

    // -----------------------------------------------------------------------
    // Parameters
    // -----------------------------------------------------------------------
    localparam int  SDRAM_COL_WIDTH  = 9;
    localparam int  SDRAM_ROW_WIDTH  = 13;
    localparam int  SDRAM_BANK_WIDTH = 2;
    localparam int  SDRAM_ADDR_WIDTH = SDRAM_BANK_WIDTH + SDRAM_COL_WIDTH
                                     + SDRAM_ROW_WIDTH + 1; // 25
    localparam int  DATA_WIDTH       = 32;
    localparam int  WORD_LEN         = DATA_WIDTH / 8;
    localparam int  N_DEBUG_REGS     = 16;
    localparam int  CPU_CLK_DIV      = 24;
    localparam real AXI_FREQ_MHZ     = 50.0;
    localparam int  AXIL_ADDR_WIDTH  = 32;

    // ROM and pass condition
    localparam string ROM_FILE   = "../6502/test/testroms/build/simple.bin";
    localparam logic [15:0] DONE_PC   = 16'h040C;
    localparam logic [7:0]  EXPECTED  = 8'h08;

    // -----------------------------------------------------------------------
    // Clock and reset
    // -----------------------------------------------------------------------
    logic clk_master, clk_axi, clk_cpu, clk_div_cycle;
    logic rst_master, rst_axi, rst_cpu;
    logic cpu_rdy, cpu_mem_rdy, clk_cpu_rdy;

    initial clk_master = 0;
    always  #10 clk_master = ~clk_master;   // 50 MHz
    initial begin
        rst_master = 1;
        repeat (20) @(clk_master);
        rst_master = 0;
    end

    clk_div 
    #(
        .DIV (CPU_CLK_DIV )
    )
    u_clk_div(
        .clk_master (clk_master ),
        .rst_master (rst_master ),
        .clk_buf    (clk_axi    ),
        .rst_buf    (rst_axi    ),
        .clk_div    (clk_cpu    ),
        .rst_div    (rst_cpu    ),
        .clk_div_cycle (clk_div_cycle )
    );

    // -----------------------------------------------------------------------
    // AXI-Lite: SDRAM port  (replaces Zynq M00_AXI_0)
    // -----------------------------------------------------------------------
    logic [SDRAM_ADDR_WIDTH-1:0] axil_sdram_awaddr;
    logic                        axil_sdram_awvalid;
    logic                        axil_sdram_awready;
    logic [DATA_WIDTH-1:0]       axil_sdram_wdata;
    logic [WORD_LEN-1:0]         axil_sdram_wstrb;
    logic                        axil_sdram_wvalid;
    logic                        axil_sdram_wready;
    logic [1:0]                  axil_sdram_bresp;
    logic                        axil_sdram_bvalid;
    logic                        axil_sdram_bready;
    logic [SDRAM_ADDR_WIDTH-1:0] axil_sdram_araddr;
    logic                        axil_sdram_arvalid;
    logic                        axil_sdram_arready;
    logic [DATA_WIDTH-1:0]       axil_sdram_rdata;
    logic [1:0]                  axil_sdram_rresp;
    logic                        axil_sdram_rvalid;
    logic                        axil_sdram_rready;

    // -----------------------------------------------------------------------
    // AXI-Lite: debug register port  (replaces Zynq M01_AXI_0)
    // -----------------------------------------------------------------------
    logic [AXIL_ADDR_WIDTH-1:0] axil_reg_awaddr;
    logic                       axil_reg_awvalid;
    logic                       axil_reg_awready;
    logic [DATA_WIDTH-1:0]      axil_reg_wdata;
    logic [WORD_LEN-1:0]        axil_reg_wstrb;
    logic                       axil_reg_wvalid;
    logic                       axil_reg_wready;
    logic [1:0]                 axil_reg_bresp;
    logic                       axil_reg_bvalid;
    logic                       axil_reg_bready;
    logic [AXIL_ADDR_WIDTH-1:0] axil_reg_araddr;
    logic                       axil_reg_arvalid;
    logic                       axil_reg_arready;
    logic [DATA_WIDTH-1:0]      axil_reg_rdata;
    logic [1:0]                 axil_reg_rresp;
    logic                       axil_reg_rvalid;
    logic                       axil_reg_rready;

    // -----------------------------------------------------------------------
    // Debug register arrays
    // -----------------------------------------------------------------------
    logic [31:0]             debug_w[N_DEBUG_REGS];
    logic [31:0]             debug_r[N_DEBUG_REGS];
    logic [N_DEBUG_REGS-1:0] debug_wflag;

    // -----------------------------------------------------------------------
    // SDRAM portB signals (cpu_debug_sdram -> dual_master_sdram)
    // -----------------------------------------------------------------------
    logic [WORD_LEN-1:0]         cpu_sdram_wr;
    logic [SDRAM_ADDR_WIDTH-1:0] cpu_sdram_addr;
    logic [DATA_WIDTH-1:0]       cpu_sdram_write_data;
    logic [DATA_WIDTH-1:0]       cpu_sdram_read_data;
    logic                        cpu_sdram_rdy;
    logic                        cpu_cycle;

    // -----------------------------------------------------------------------
    // SDRAM controller signals (dual_master_sdram -> sdram_core)
    // -----------------------------------------------------------------------
    logic [WORD_LEN-1:0]         ctrl_wr;
    logic                        ctrl_rd;
    logic [SDRAM_ADDR_WIDTH-1:0] ctrl_addr;
    logic [DATA_WIDTH-1:0]       ctrl_write_data;
    logic                        ctrl_rdy;
    logic                        ctrl_rvalid;
    logic                        ctrl_wvalid;
    logic                        ctrl_error;
    logic [DATA_WIDTH-1:0]       ctrl_read_data;

    // -----------------------------------------------------------------------
    // SDRAM device signals (sdram_core -> model)
    // -----------------------------------------------------------------------
    logic        dev_cke;
    logic        dev_cs;
    logic [2:0]  dev_cmd;
    logic [1:0]  dev_dqm;
    logic [SDRAM_ROW_WIDTH-1:0] dev_addr_sdram;
    logic [1:0]  dev_ba;
    logic [15:0] dev_write_data;
    logic        dev_wr_en;
    logic [15:0] dev_read_data;



    // -----------------------------------------------------------------------
    // DUT: cpu_debug_sdram
    // -----------------------------------------------------------------------
    cpu_debug_sdram #(
        .N_DEBUG_REGS   (N_DEBUG_REGS),
        .SDRAM_ADDR_WIDTH(SDRAM_ADDR_WIDTH)
    ) u_cpu (
        .clk             (clk_cpu),
        .rst             (rst_cpu),
        .sdram_wr        (cpu_sdram_wr),
        .sdram_addr      (cpu_sdram_addr),
        .sdram_write_data(cpu_sdram_write_data),
        .sdram_read_data (cpu_sdram_read_data),
        .sdram_rdy       (cpu_sdram_rdy),
        .cpu_rdy         (cpu_rdy),
        .cpu_mem_rdy     (cpu_mem_rdy),
        .debug_r         (debug_r),
        .debug_w         (debug_w),
        .debug_wflag     (debug_wflag)
    );

    assign clk_cpu_rdy = clk_div_cycle & cpu_rdy;

    // -----------------------------------------------------------------------
    // DUT: dual_master_sdram
    // -----------------------------------------------------------------------
    dual_master_sdram #(
        .ADDR_WIDTH(SDRAM_ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_dual_master (
        .clk              (clk_axi),
        .rst              (rst_axi),
        .axil_awaddr      (axil_sdram_awaddr),
        .axil_awvalid     (axil_sdram_awvalid),
        .axil_awready     (axil_sdram_awready),
        .axil_wdata       (axil_sdram_wdata),
        .axil_wstrb       (axil_sdram_wstrb),
        .axil_wvalid      (axil_sdram_wvalid),
        .axil_wready      (axil_sdram_wready),
        .axil_bresp       (axil_sdram_bresp),
        .axil_bvalid      (axil_sdram_bvalid),
        .axil_bready      (axil_sdram_bready),
        .axil_araddr      (axil_sdram_araddr),
        .axil_arvalid     (axil_sdram_arvalid),
        .axil_arready     (axil_sdram_arready),
        .axil_rdata       (axil_sdram_rdata),
        .axil_rresp       (axil_sdram_rresp),
        .axil_rvalid      (axil_sdram_rvalid),
        .axil_rready      (axil_sdram_rready),
        .portB_en         (clk_cpu_rdy),
        .portB_wr         (cpu_sdram_wr),
        .portB_addr       (cpu_sdram_addr),
        .portB_write_data (cpu_sdram_write_data),
        .portB_read_data  (cpu_sdram_read_data),
        .portB_rdy        (cpu_sdram_rdy),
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
    // DUT: sdram_core
    // -----------------------------------------------------------------------
    sdram_core #(
        .FREQ_MHZ   (AXI_FREQ_MHZ),
        .DATA_WIDTH (DATA_WIDTH),
        .ADDR_WIDTH (SDRAM_ADDR_WIDTH),
        .COL_WIDTH  (SDRAM_COL_WIDTH),
        .ROW_WIDTH  (SDRAM_ROW_WIDTH),
        .BANK_WIDTH (SDRAM_BANK_WIDTH),
        .CAS_LATENCY(2)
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
        .dev_addr       (dev_addr_sdram),
        .dev_ba         (dev_ba),
        .dev_write_data (dev_write_data),
        .dev_wr_en      (dev_wr_en),
        .dev_read_data  (dev_read_data)
    );

    // -----------------------------------------------------------------------
    // SDRAM behavioural model
    // -----------------------------------------------------------------------
    MT48LC8M16A2 #(.Debug(0)) u_sdram_model (
        .clk(clk_axi),
        .dev_cke       (dev_cke),
        .dev_cs        (dev_cs),
        .dev_cmd       (dev_cmd),
        .dev_dqm       (dev_dqm),
        .dev_addr      (dev_addr_sdram),
        .dev_ba        (dev_ba),
        .dev_write_data(dev_write_data),
        .dev_wr_en     (dev_wr_en),
        .dev_read_data (dev_read_data)
    );

    // -----------------------------------------------------------------------
    // DUT: axil_regs  (debug register file)
    // -----------------------------------------------------------------------
    axil_regs #(
        .ADDR_WIDTH(AXIL_ADDR_WIDTH),
        .N_REGS    (N_DEBUG_REGS)
    ) u_debug_regs (
        .clk        (clk_axi),
        .rst        (rst_axi),
        .clk_periph (clk_cpu),
        .periph_rdy (1'b1),
        .axil_awaddr  (axil_reg_awaddr),
        .axil_awvalid (axil_reg_awvalid),
        .axil_awready (axil_reg_awready),
        .axil_wdata   (axil_reg_wdata),
        .axil_wstrb   (axil_reg_wstrb),
        .axil_wvalid  (axil_reg_wvalid),
        .axil_wready  (axil_reg_wready),
        .axil_bresp   (axil_reg_bresp),
        .axil_bvalid  (axil_reg_bvalid),
        .axil_bready  (axil_reg_bready),
        .axil_araddr  (axil_reg_araddr),
        .axil_arvalid (axil_reg_arvalid),
        .axil_arready (axil_reg_arready),
        .axil_rdata   (axil_reg_rdata),
        .axil_rresp   (axil_reg_rresp),
        .axil_rvalid  (axil_reg_rvalid),
        .axil_rready  (axil_reg_rready),
        .regs_o       (debug_w),
        .regs_i       (debug_r),
        .regs_o_flag  (debug_wflag)
    );

    // -----------------------------------------------------------------------
    // AXI-Lite tasks: SDRAM port
    // -----------------------------------------------------------------------
    task automatic axi_sdram_write(
        input [SDRAM_ADDR_WIDTH-1:0] addr,
        input [DATA_WIDTH-1:0]       data,
        input [WORD_LEN-1:0]         strb
    );
        @(posedge clk_axi);
        axil_sdram_awaddr  <= addr;
        axil_sdram_awvalid <= 1;
        axil_sdram_wdata   <= data;
        axil_sdram_wstrb   <= strb;
        axil_sdram_wvalid  <= 1;
        axil_sdram_bready  <= 1;
        wait (axil_sdram_awready && axil_sdram_wready);
        @(posedge clk_axi);
        axil_sdram_awvalid <= 0;
        axil_sdram_wvalid  <= 0;
        wait (axil_sdram_bvalid);
        @(posedge clk_axi);
        axil_sdram_bready  <= 0;
    endtask

    task automatic axi_sdram_read(
        input  [SDRAM_ADDR_WIDTH-1:0] addr,
        output [DATA_WIDTH-1:0]       data
    );
        @(posedge clk_axi);
        axil_sdram_araddr  <= addr;
        axil_sdram_arvalid <= 1;
        axil_sdram_rready  <= 1;
        wait (axil_sdram_arready);
        @(posedge clk_axi);
        axil_sdram_arvalid <= 0;
        wait (axil_sdram_rvalid);
        data = axil_sdram_rdata;
        @(posedge clk_axi);
        axil_sdram_rready  <= 0;
    endtask

    // -----------------------------------------------------------------------
    // AXI-Lite tasks: debug register port
    // -----------------------------------------------------------------------
    task automatic axi_reg_write(
        input [3:0]            reg_idx,
        input [DATA_WIDTH-1:0] data
    );
        logic [AXIL_ADDR_WIDTH-1:0] baddr;
        baddr = {26'b0, reg_idx, 2'b00};
        @(posedge clk_axi);
        axil_reg_awaddr  <= baddr;
        axil_reg_awvalid <= 1;
        axil_reg_wdata   <= data;
        axil_reg_wstrb   <= 4'hF;
        axil_reg_wvalid  <= 1;
        axil_reg_bready  <= 1;
        wait (axil_reg_awready && axil_reg_wready);
        @(posedge clk_axi);
        axil_reg_awvalid <= 0;
        axil_reg_wvalid  <= 0;
        wait (axil_reg_bvalid);
        @(posedge clk_axi);
        axil_reg_bready  <= 0;
    endtask

    task automatic axi_reg_read(
        input  [3:0]            reg_idx,
        output [DATA_WIDTH-1:0] data
    );
        logic [AXIL_ADDR_WIDTH-1:0] baddr;
        baddr = {26'b0, reg_idx, 2'b00};
        @(posedge clk_axi);
        axil_reg_araddr  <= baddr;
        axil_reg_arvalid <= 1;
        axil_reg_rready  <= 1;
        wait (axil_reg_arready);
        @(posedge clk_axi);
        axil_reg_arvalid <= 0;
        wait (axil_reg_rvalid);
        data = axil_reg_rdata;
        @(posedge clk_axi);
        axil_reg_rready  <= 0;
    endtask

    // -----------------------------------------------------------------------
    // ROM loader
    // -----------------------------------------------------------------------
    task automatic load_rom();
        logic [7:0]  rom [65536];
        logic [31:0] word;
        int          n_written;
        int          fd;

        $display("[%0t] Loading ROM: %s", $time, ROM_FILE);
        fd = $fopen(ROM_FILE, "rb");
        if (fd == 0) $fatal(1, "Cannot open ROM: %s", ROM_FILE);
        void'($fread(rom, fd));
        $fclose(fd);

        n_written = 0;
        for (int i = 0; i < 65536/4; i++) begin
            int b;
            b    = i * 4;
            word = {rom[b+3], rom[b+2], rom[b+1], rom[b+0]};
            if (word !== 32'hFFFF_FFFF) begin
                axi_sdram_write(SDRAM_ADDR_WIDTH'(b), word, 4'hF);
                n_written++;
            end
        end
        $display("[%0t] ROM loaded: %0d words written", $time, n_written);
    endtask

    // -----------------------------------------------------------------------
    // Pass/fail tracking
    // -----------------------------------------------------------------------
    int unsigned n_checks;
    int unsigned n_fail;

    task automatic check(
        input logic [31:0] expected,
        input logic [31:0] actual,
        input string       tag
    );
        n_checks++;
        if (expected !== actual) begin
            n_fail++;
            $error("[%0t] FAIL %s: expected=0x%08x  actual=0x%08x",
                   $time, tag, expected, actual);
        end else
            $display("[%0t] PASS %s: 0x%08x", $time, tag, actual);
    endtask

    // -----------------------------------------------------------------------
    // Debug register indices (cpu_debug layout)
    // -----------------------------------------------------------------------
    localparam int DBG_STATUS  = 0;  // [0]=running [1]=halted [3]=rst [4]=jam [5]=sync
    localparam int DBG_CONTROL = 1;  // write: [0]=run [1]=halt [2]=stepc [3]=stepi
    localparam int DBG_PC      = 2;
    localparam int DBG_A       = 3;
    localparam int DBG_RST     = 12; // [0]=rst [1]=irq [2]=nmi

    // -----------------------------------------------------------------------
    // Main test sequence
    // -----------------------------------------------------------------------
    logic [31:0] reg_data;
    logic [31:0] sdram_data;

    always begin
        // default idle state for all AXI buses
        axil_sdram_awvalid = 0; axil_sdram_wvalid  = 0; axil_sdram_bready  = 0;
        axil_sdram_arvalid = 0; axil_sdram_rready  = 0;
        axil_sdram_awaddr  = 0; axil_sdram_wdata   = 0; axil_sdram_wstrb   = 0;
        axil_sdram_araddr  = 0;
        axil_reg_awvalid   = 0; axil_reg_wvalid    = 0; axil_reg_bready    = 0;
        axil_reg_arvalid   = 0; axil_reg_rready    = 0;
        axil_reg_awaddr    = 0; axil_reg_wdata     = 0; axil_reg_wstrb     = 0;
        axil_reg_araddr    = 0;
        n_checks = 0;
        n_fail   = 0;

        // ------------------------------------------------------------------
        // Phase 1: Reset and SDRAM init
        // ------------------------------------------------------------------
        $display("\n==== Phase 1: Reset & SDRAM Init ====");
        wait (!rst_axi);
        repeat (6000) @(posedge clk_axi);   // ~100 us SDRAM init at 50 MHz
        $display("[%0t] SDRAM init complete", $time);

        // ------------------------------------------------------------------
        // Phase 2: Load ROM while CPU is held in reset
        // ------------------------------------------------------------------
        $display("\n==== Phase 2: Load ROM ====");
        // reg12 [0]=dbg_rst [3]=dbg_rdy; hold cpu in reset during load
        axi_reg_write(DBG_RST[3:0], 32'h0000_0001);  // dbg_rst=1, dbg_rdy=0
        load_rom();

        // ------------------------------------------------------------------
        // Phase 3: Release reset, run CPU
        // ------------------------------------------------------------------
        $display("\n==== Phase 3: Release reset & run CPU ====");
        // reg12: [0]=dbg_rst [1]=irq [2]=nmi [3]=dbg_rdy
        // Must set dbg_rdy=1 or cpu_rdy stays 0 and CPU never advances
        axi_reg_write(DBG_RST[3:0],     32'h0000_0008);  // dbg_rst=0, dbg_rdy=1
        repeat (CPU_CLK_DIV * 10) @(posedge clk_axi);
        axi_reg_write(DBG_CONTROL[3:0], 32'h0000_0001);  // dbg_run

        // ------------------------------------------------------------------
        // Phase 4: Poll PC until JMP done trap
        // ------------------------------------------------------------------
        $display("\n==== Phase 4: Poll PC (trap expected at 0x%04x) ====", DONE_PC);
        begin : poll_loop
            logic [31:0] status;
            logic [31:0] last_pc;
            int unsigned stuck_cnt;
            last_pc   = '1;
            stuck_cnt = 0;

            // forever begin
            for (int n=0;n<200;n++) begin
                repeat (CPU_CLK_DIV * 2) @(posedge clk_axi);
                axi_reg_read(DBG_STATUS[3:0], status);
                axi_reg_read(DBG_PC[3:0],     reg_data);
                $display("[%0t] STATUS=0x%08x  PC=0x%04x  (run=%b halt=%b rst=%b)",
                         $time, status, reg_data[15:0],
                         status[0], status[1], status[3]);

                if (reg_data[15:0] == DONE_PC) begin
                    $display("[%0t] Trap reached at PC=0x%04x", $time, reg_data[15:0]);
                    disable poll_loop;
                end

                if (reg_data == last_pc) begin
                    stuck_cnt++;
                    if (stuck_cnt > 100) begin
                        $display("[%0t] WARNING: PC stuck at 0x%04x for %0d polls",
                                 $time, reg_data[15:0], stuck_cnt);
                        disable poll_loop;
                    end
                end else begin
                    stuck_cnt = 0;
                end
                last_pc = reg_data;
            end
        end

        // ------------------------------------------------------------------
        // Phase 5: Verify
        // ------------------------------------------------------------------
        $display("\n==== Phase 5: Verify ====");

        axi_reg_read(DBG_PC[3:0], reg_data);
        check(32'(DONE_PC), reg_data & 32'hFFFF, "PC at done trap");

        axi_reg_read(DBG_A[3:0], reg_data);
        check(32'(EXPECTED), reg_data & 32'hFF,  "A = 0x08 (5+3)");

        // mem[0x0200] is 4-byte aligned; result is in byte lane 0
        axi_sdram_read(SDRAM_ADDR_WIDTH'(16'h0200), sdram_data);
        check(32'(EXPECTED), sdram_data & 32'hFF, "mem[0x0200] = 0x08");

        // ------------------------------------------------------------------
        // Summary
        // ------------------------------------------------------------------
        $display("\n====================================");
        $display(" CHECKS : %0d", n_checks);
        $display(" FAIL   : %0d", n_fail);
        if (n_fail == 0)
            $display(" RESULT : *** PASS ***");
        else
            $display(" RESULT : *** FAIL ***");
        $display("====================================\n");

        #100;
        if (n_fail != 0) $fatal(1, "TEST FAILED with %0d error(s)", n_fail);
        $finish;
    end

    // -----------------------------------------------------------------------
    // Waveform dump
    // -----------------------------------------------------------------------
    initial begin
        $dumpfile("tb_6502_sdram.fst");
        $dumpvars(0, tb_6502_sdram);
    end

    // -----------------------------------------------------------------------
    // Watchdog
    // -----------------------------------------------------------------------
    initial begin
        #100_000_000;
        $display("[%0t] WATCHDOG TIMEOUT", $time);
        $fatal(1, "WATCHDOG: simulation did not complete in time");
    end

endmodule
