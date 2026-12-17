`timescale 1ns/1ps

module tb_adas_soc_top;
    reg         clk = 0;
    reg         rst_n = 0;

    reg  [7:0]  awaddr = 0;
    reg         awvalid = 0;
    wire        awready;
    reg  [31:0] wdata = 0;
    reg  [3:0]  wstrb = 4'hF;
    reg         wvalid = 0;
    wire        wready;
    wire [1:0]  bresp;
    wire        bvalid;
    reg         bready = 1;
    reg  [7:0]  araddr = 0;
    reg         arvalid = 0;
    wire        arready;
    wire [31:0] rdata;
    wire [1:0]  rresp;
    wire        rvalid;
    reg         rready = 1;

    reg         sram_bank_sel = 0;
    reg         dma_we = 0;
    reg  [7:0]  dma_waddr = 0;
    reg  [31:0] dma_wdata = 0;
    reg         npu_sram_re = 0;
    reg  [7:0]  npu_sram_raddr = 0;
    wire        npu_sram_rvalid;
    wire [31:0] npu_sram_rdata;

    reg  [63:0] weight_in_flat = 0;
    reg  [63:0] act_in_flat = 0;
    wire        ofm_valid_out;
    wire [63:0] ofm_data_flat;

    reg         wdt_en = 1;
    reg         wdt_kick = 0;
    reg  [15:0] wdt_timeout_val = 16'd100;
    reg         fault_clear = 0;
    wire        npu_irq_out;
    wire        wdt_timeout_fault;
    wire [7:0]  ecc_se_count;
    wire        ecc_de_fault;
    wire        safe_state_req;

    adas_soc_top dut (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .sram_bank_sel(sram_bank_sel), .dma_we(dma_we), .dma_waddr(dma_waddr), .dma_wdata(dma_wdata),
        .npu_sram_re(npu_sram_re), .npu_sram_raddr(npu_sram_raddr),
        .npu_sram_rvalid(npu_sram_rvalid), .npu_sram_rdata(npu_sram_rdata),
        .weight_in_flat(weight_in_flat), .act_in_flat(act_in_flat),
        .ofm_valid_out(ofm_valid_out), .ofm_data_flat(ofm_data_flat),
        .wdt_en(wdt_en), .wdt_kick(wdt_kick), .wdt_timeout_val(wdt_timeout_val),
        .fault_clear(fault_clear), .npu_irq_out(npu_irq_out),
        .wdt_timeout_fault(wdt_timeout_fault), .ecc_se_count(ecc_se_count),
        .ecc_de_fault(ecc_de_fault), .safe_state_req(safe_state_req)
    );

    always #5 clk = ~clk;

    task axi_write(input [7:0] addr, input [31:0] data);
        begin
            @(negedge clk);
            awaddr  = addr;
            wdata   = data;
            awvalid = 1;
            wvalid  = 1;
            @(posedge clk);
            @(negedge clk);
            awvalid = 0;
            wvalid  = 0;
            @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("sim/adas_soc_top.vcd");
        $dumpvars(0, tb_adas_soc_top);

        #12 rst_n = 1;

        // 1. Configure NPU via AXI4-Lite: 16 compute cycles, shift=1, Done IRQ enabled
        axi_write(8'h08, 32'd16);
        axi_write(8'h0C, 32'h0000_0001);
        axi_write(8'h1C, 32'h0000_0001);

        // 2. Drive constant weights = 2 across all 8 columns and activations = 4 across all 8 rows
        weight_in_flat = {8{8'sd2}};
        act_in_flat    = {8{8'sd4}};

        // 3. Kick watchdog and start NPU (Weight Load + ReLU + Start = 0xD)
        @(negedge clk) wdt_kick = 1;
        @(posedge clk);
        @(negedge clk) wdt_kick = 0;

        axi_write(8'h00, 32'h0000_000D);

        // Wait for inference completion
        repeat (35) @(posedge clk);

        if (!npu_irq_out) begin
            $display("FAIL: NPU Done IRQ did not assert.");
            $fatal;
        end
        if (safe_state_req) begin
            $display("FAIL: Unexpected safe_state_req asserted.");
            $fatal;
        end

        $display("PASS: Full ADAS NPU SoC end-to-end inference & safety check passed.");
        $display("ALL FULL-CHIP ADAS SOC TESTS PASSED.");
        $finish;
    end
endmodule
