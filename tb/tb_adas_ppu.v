`timescale 1ns/1ps

module tb_adas_ppu;
    localparam COLS   = 8;
    localparam ACC_W  = 32;
    localparam DATA_W = 8;

    reg                    clk = 0;
    reg                    rst_n = 0;
    reg                    valid_in = 0;
    reg                    relu_en = 0;
    reg  [4:0]             quant_shift = 0;
    reg  signed [7:0]      zero_point = 0;
    reg  [COLS*ACC_W-1:0]  psum_in_flat = 0;
    wire                   valid_out;
    wire [COLS*DATA_W-1:0] out_data_flat;

    adas_ppu #(
        .COLS(COLS), .ACC_W(ACC_W), .DATA_W(DATA_W)
    ) dut (
        .clk(clk), .rst_n(rst_n), .valid_in(valid_in),
        .relu_en(relu_en), .quant_shift(quant_shift), .zero_point(zero_point),
        .psum_in_flat(psum_in_flat), .valid_out(valid_out), .out_data_flat(out_data_flat)
    );

    always #5 clk = ~clk;

    reg signed [7:0] expected [0:COLS-1];
    reg signed [7:0] actual;
    integer i, errors;

    initial begin
        $dumpfile("sim/ppu.vcd");
        $dumpvars(0, tb_adas_ppu);
        errors = 0;

        #12 rst_n = 1;

        // Test 1: ReLU ON, shift by 2 (divide by 4), zero_point = 0
        @(negedge clk);
        valid_in    = 1;
        relu_en     = 1;
        quant_shift = 5'd2;
        zero_point  = 8'sd0;

        // Feed 8 test cases: negative, zero, normal, overflow (+127 clamp)
        psum_in_flat[0*32 +: 32] = -32'sd200; // ReLU -> 0
        psum_in_flat[1*32 +: 32] =  32'sd0;   // 0
        psum_in_flat[2*32 +: 32] =  32'sd40;  // 40 >> 2 = 10
        psum_in_flat[3*32 +: 32] =  32'sd400; // 400 >> 2 = 100
        psum_in_flat[4*32 +: 32] =  32'sd600; // 600 >> 2 = 150 -> clamp +127
        psum_in_flat[5*32 +: 32] = -32'sd12;  // ReLU -> 0
        psum_in_flat[6*32 +: 32] =  32'sd508; // 508 >> 2 = 127
        psum_in_flat[7*32 +: 32] =  32'sd9999;// clamp +127

        expected[0] = 8'sd0;
        expected[1] = 8'sd0;
        expected[2] = 8'sd10;
        expected[3] = 8'sd100;
        expected[4] = 8'sd127;
        expected[5] = 8'sd0;
        expected[6] = 8'sd127;
        expected[7] = 8'sd127;

        @(posedge clk);
        #1;
        for (i = 0; i < COLS; i = i + 1) begin
            actual = out_data_flat[i*8 +: 8];
            if (actual !== expected[i]) begin
                $display("FAIL Test1 Col %0d: got %0d, exp %0d", i, actual, expected[i]);
                errors = errors + 1;
            end
        end

        // Test 2: ReLU OFF, shift by 1 (divide by 2), zero_point = 0 (test negative clamp -128)
        @(negedge clk);
        relu_en     = 0;
        quant_shift = 5'd1;
        psum_in_flat[0*32 +: 32] = -32'sd400; // -200 -> clamp -128
        psum_in_flat[1*32 +: 32] = -32'sd20;  // -10
        expected[0] = -8'sd128;
        expected[1] = -8'sd10;

        @(posedge clk);
        #1;
        for (i = 0; i < 2; i = i + 1) begin
            actual = out_data_flat[i*8 +: 8];
            if (actual !== expected[i]) begin
                $display("FAIL Test2 Col %0d: got %0d, exp %0d", i, actual, expected[i]);
                errors = errors + 1;
            end
        end

        if (errors == 0)
            $display("ALL PPU TESTS PASSED.");
        else begin
            $display("PPU FAILED with %0d errors.", errors);
            $fatal;
        end
        $finish;
    end
endmodule
