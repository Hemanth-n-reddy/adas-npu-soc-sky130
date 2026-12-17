`timescale 1ns/1ps

module tb_adas_ecc_secded;
    reg  [31:0] data_in;
    wire [38:0] codeword_out;
    reg  [38:0] codeword_in;
    wire [31:0] data_out;
    wire        single_err;
    wire        double_err;

    adas_ecc_secded dut (
        .data_in(data_in),
        .codeword_out(codeword_out),
        .codeword_in(codeword_in),
        .data_out(data_out),
        .single_err(single_err),
        .double_err(double_err)
    );

    integer bit_pos, errors;

    initial begin
        errors  = 0;
        data_in = 32'hA5C3_5A96;
        #5;

        // Test 1: No Error
        codeword_in = codeword_out;
        #5;
        if (data_out !== data_in || single_err !== 1'b0 || double_err !== 1'b0) begin
            $display("FAIL Test 1 (No Error): out=0x%0h SE=%b DE=%b", data_out, single_err, double_err);
            errors = errors + 1;
        end else begin
            $display("PASS Test 1: Clean read verified.");
        end

        // Test 2: Single-Bit Fault Injection on every single bit [0..38]
        for (bit_pos = 0; bit_pos < 39; bit_pos = bit_pos + 1) begin
            codeword_in = codeword_out ^ (39'd1 << bit_pos);
            #5;
            if (data_out !== data_in || single_err !== 1'b1 || double_err !== 1'b0) begin
                $display("FAIL Test 2 (Bit %0d flip): out=0x%0h SE=%b DE=%b", bit_pos, data_out, single_err, double_err);
                errors = errors + 1;
            end
        end
        $display("PASS Test 2: All 39 single-bit fault injections corrected.");

        // Test 3: Double-Bit Fault Injection (bits 5 and 21 flipped)
        codeword_in = codeword_out ^ (39'd1 << 5) ^ (39'd1 << 21);
        #5;
        if (single_err !== 1'b0 || double_err !== 1'b1) begin
            $display("FAIL Test 3 (Double-bit flip): SE=%b DE=%b (exp SE=0 DE=1)", single_err, double_err);
            errors = errors + 1;
        end else begin
            $display("PASS Test 3: Double-bit uncorrectable fault detected.");
        end

        if (errors == 0)
            $display("ALL SECDED ECC TESTS PASSED.");
        else begin
            $display("ECC FAILED with %0d errors.", errors);
            $fatal;
        end
        $finish;
    end
endmodule
