`timescale 1ns/1ps

module tb_adas_npu_axi_lite;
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

    reg         ecc_single_err = 0;
    reg         ecc_double_err = 0;

    wire [7:0]  weight_load_row;
    wire        array_en;
    wire        ppu_valid_in;
    wire        relu_en;
    wire [4:0]  quant_shift;
    wire signed [7:0] zero_point;
    wire        irq_out;

    adas_npu_axi_lite dut (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .ecc_single_err(ecc_single_err), .ecc_double_err(ecc_double_err),
        .weight_load_row(weight_load_row), .array_en(array_en), .ppu_valid_in(ppu_valid_in),
        .relu_en(relu_en), .quant_shift(quant_shift), .zero_point(zero_point), .irq_out(irq_out)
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

    task axi_read(input [7:0] addr, output [31:0] data_out);
        begin
            @(negedge clk);
            araddr  = addr;
            arvalid = 1;
            @(posedge clk);
            #1;
            data_out = rdata;
            @(negedge clk);
            arvalid = 0;
        end
    endtask

    reg [31:0] rd_val;

    initial begin
        $dumpfile("sim/axi_lite.vcd");
        $dumpvars(0, tb_adas_npu_axi_lite);

        #12 rst_n = 1;

        // 1. Configure NPU: DIM_M = 12 cycles, QUANT shift = 2, Enable Done IRQ
        axi_write(8'h08, 32'd12);
        axi_write(8'h0C, 32'h0000_0002);
        axi_write(8'h1C, 32'h0000_0001);

        // Verify readback of DIM_M
        axi_read(8'h08, rd_val);
        if (rd_val !== 32'd12) begin
            $display("FAIL: DIM_M readback = %0d (exp 12)", rd_val);
            $fatal;
        end

        // 2. Start NPU with Weight Load + ReLU enabled (0x00 = 0b1101 = 0xD)
        axi_write(8'h00, 32'h0000_000D);

        // Wait for IRQ (8 weight cycles + 12 compute cycles + margin)
        repeat (30) @(posedge clk);

        axi_read(8'h04, rd_val);
        if (rd_val[1] !== 1'b1 || irq_out !== 1'b1) begin
            $display("FAIL: Expected DONE=1 and IRQ=1, got STATUS=0x%0h IRQ=%b", rd_val, irq_out);
            $fatal;
        end

        $display("PASS: AXI4-Lite CSR Write/Read, FSM Execution, and IRQ Verified.");
        $display("ALL AXI4-LITE NPU CONTROLLER TESTS PASSED.");
        $finish;
    end
endmodule
