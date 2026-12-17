`timescale 1ns/1ps

module tb_adas_pe_mac;
    reg clk = 0;
    reg rst_n = 0;
    reg en = 0;
    reg weight_load = 0;
    reg signed [7:0]  weight_in = 0;
    reg signed [7:0]  act_in = 0;
    reg signed [31:0] psum_in = 0;

    wire signed [7:0]  weight_out;
    wire signed [7:0]  act_out;
    wire signed [31:0] psum_out;

    adas_pe_mac dut (
        .clk(clk), .rst_n(rst_n), .en(en), .weight_load(weight_load),
        .weight_in(weight_in), .act_in(act_in), .psum_in(psum_in),
        .weight_out(weight_out), .act_out(act_out), .psum_out(psum_out)
    );

    always #5 clk = ~clk; // 100 MHz

    initial begin
        $dumpfile("sim/pe_mac.vcd");
        $dumpvars(0, tb_adas_pe_mac);

        // 1. Reset
        #12 rst_n = 1;

        // 2. Load Weight = -4
        @(negedge clk);
        weight_load = 1;
        weight_in   = -8'sd4;
        @(negedge clk);
        weight_load = 0;

        // 3. Compute: act = 10, psum_in = 50 -> expected psum_out = 50 + (10 * -4) = 10
        en      = 1;
        act_in  = 8'sd10;
        psum_in = 32'sd50;
        @(posedge clk);
        #1;
        if (psum_out !== 32'sd10 || act_out !== 8'sd10) begin
            $display("FAIL: psum_out=%0d (exp 10), act_out=%0d (exp 10)", psum_out, act_out);
            $fatal;
        end else begin
            $display("PASS Test 1: psum_out=%0d, act_out=%0d", psum_out, act_out);
        end

        // 4. Compute: act = -5, psum_in = 10 -> expected psum_out = 10 + (-5 * -4) = 30
        @(negedge clk);
        act_in  = -8'sd5;
        psum_in = 32'sd10;
        @(posedge clk);
        #1;
        if (psum_out !== 32'sd30) begin
            $display("FAIL: psum_out=%0d (exp 30)", psum_out);
            $fatal;
        end else begin
            $display("PASS Test 2: psum_out=%0d", psum_out);
        end

        $display("ALL PE_MAC TESTS PASSED.");
        $finish;
    end
endmodule
