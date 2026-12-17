`timescale 1ns/1ps

module tb_adas_pingpong_sram;
    reg         clk = 0;
    reg         rst_n = 0;
    reg         bank_sel = 0;
    reg         dma_we = 0;
    reg  [7:0]  dma_waddr = 0;
    reg  [31:0] dma_wdata = 0;
    reg         npu_re = 0;
    reg  [7:0]  npu_raddr = 0;

    wire        npu_rvalid;
    wire [31:0] npu_rdata;
    wire        ecc_single_err;
    wire        ecc_double_err;

    adas_pingpong_sram dut (
        .clk(clk), .rst_n(rst_n), .bank_sel(bank_sel),
        .dma_we(dma_we), .dma_waddr(dma_waddr), .dma_wdata(dma_wdata),
        .npu_re(npu_re), .npu_raddr(npu_raddr),
        .npu_rvalid(npu_rvalid), .npu_rdata(npu_rdata),
        .ecc_single_err(ecc_single_err), .ecc_double_err(ecc_double_err)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("sim/pingpong_sram.vcd");
        $dumpvars(0, tb_adas_pingpong_sram);

        #12 rst_n = 1;

        // 1. bank_sel=0: DMA writes 0x11223344 into Bank 1 addr 0x05
        @(negedge clk);
        bank_sel  = 0;
        dma_we    = 1;
        dma_waddr = 8'h05;
        dma_wdata = 32'h1122_3344;
        @(posedge clk);

        // 2. Flip to bank_sel=1: NPU reads Bank 1 addr 0x05 while DMA writes Bank 0 addr 0x0A
        @(negedge clk);
        bank_sel  = 1;
        npu_re    = 1;
        npu_raddr = 8'h05;
        dma_we    = 1;
        dma_waddr = 8'h0A;
        dma_wdata = 32'hCAFE_BABE;
        @(posedge clk);
        #1;
        if (!npu_rvalid || npu_rdata !== 32'h1122_3344 || ecc_single_err || ecc_double_err) begin
            $display("FAIL Test 1: rdata=0x%0h SE=%b DE=%b", npu_rdata, ecc_single_err, ecc_double_err);
            $fatal;
        end else begin
            $display("PASS Test 1: Ping-pong swap & simultaneous DMA write / NPU read verified.");
        end

        // 3. Inject 1-bit soft error directly into Bank 0 addr 0x0A (flip bit 12)
        @(negedge clk);
        dma_we = 0;
        dut.bank0[8'h0A] = dut.bank0[8'h0A] ^ (39'd1 << 12);

        // Flip to bank_sel=0 and read corrupted Bank 0 addr 0x0A
        bank_sel  = 0;
        npu_re    = 1;
        npu_raddr = 8'h0A;
        @(posedge clk);
        #1;
        if (npu_rdata !== 32'hCAFE_BABE || !ecc_single_err || ecc_double_err) begin
            $display("FAIL Test 2 (ECC): rdata=0x%0h SE=%b DE=%b", npu_rdata, ecc_single_err, ecc_double_err);
            $fatal;
        end else begin
            $display("PASS Test 2: Live SRAM 1-bit soft error corrected on-the-fly (0x%0h, SE=1).", npu_rdata);
        end

        $display("ALL PING-PONG ECC SRAM TESTS PASSED.");
        $finish;
    end
endmodule
