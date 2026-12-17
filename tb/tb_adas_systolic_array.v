`timescale 1ns/1ps

module tb_adas_systolic_array;
    localparam ROWS   = 8;
    localparam COLS   = 8;
    localparam DATA_W = 8;
    localparam ACC_W  = 32;

    reg                        clk = 0;
    reg                        rst_n = 0;
    reg                        en = 0;
    reg  [ROWS-1:0]            weight_load_row = 0;
    reg  [COLS*DATA_W-1:0]     weight_in_flat  = 0;
    reg  [ROWS*DATA_W-1:0]     act_in_flat     = 0;
    wire [COLS*ACC_W-1:0]      psum_out_flat;

    adas_systolic_array #(
        .ROWS(ROWS), .COLS(COLS), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) dut (
        .clk(clk), .rst_n(rst_n), .en(en),
        .weight_load_row(weight_load_row),
        .weight_in_flat(weight_in_flat),
        .act_in_flat(act_in_flat),
        .psum_out_flat(psum_out_flat)
    );

    always #5 clk = ~clk; // 100 MHz

    // Test matrices and golden expected outputs
    reg signed [DATA_W-1:0] W [0:ROWS-1][0:COLS-1];
    reg signed [DATA_W-1:0] A [0:ROWS-1];
    reg signed [ACC_W-1:0]  expected [0:COLS-1];
    reg signed [ACC_W-1:0]  actual;

    integer r, c, t, errors;

    initial begin
        $dumpfile("sim/systolic_array.vcd");
        $dumpvars(0, tb_adas_systolic_array);
        errors = 0;

        // Initialize test weights W[r][c] and input vector A[r]
        for (r = 0; r < ROWS; r = r + 1) begin
            A[r] = r + 1; // A = [1, 2, 3, 4, 5, 6, 7, 8]
            for (c = 0; c < COLS; c = c + 1) begin
                W[r][c] = (r == c) ? 8'sd2 : (c - r);
            end
        end

        // Compute golden expected dot products: expected[c] = sum(A[r] * W[r][c])
        for (c = 0; c < COLS; c = c + 1) begin
            expected[c] = 0;
            for (r = 0; r < ROWS; r = r + 1) begin
                expected[c] = expected[c] + (A[r] * W[r][c]);
            end
        end

        // 1. Reset
        #12 rst_n = 1;

        // 2. Load 8x8 Weights (1 row per clock cycle)
        for (r = 0; r < ROWS; r = r + 1) begin
            @(negedge clk);
            weight_load_row = (1 << r);
            for (c = 0; c < COLS; c = c + 1) begin
                weight_in_flat[c*DATA_W +: DATA_W] = W[r][c];
            end
        end
        @(negedge clk);
        weight_load_row = 0;

        // 3. Stream skewed activations and check bottom-row outputs
        en = 1;
        for (t = 0; t < ROWS + COLS; t = t + 1) begin
            @(negedge clk);
            act_in_flat = 0;
            if (t < ROWS) begin
                // Feed A[t] into row t at cycle t (systolic skew)
                act_in_flat[t*DATA_W +: DATA_W] = A[t];
            end

            @(posedge clk);
            #1;
            // Column c finishes its dot product at cycle t = (ROWS - 1) + c
            if (t >= ROWS - 1 && t < ROWS + COLS - 1) begin
                c = t - (ROWS - 1);
                actual = psum_out_flat[c*ACC_W +: ACC_W];
                if (actual !== expected[c]) begin
                    $display("FAIL Col %0d: got %0d, expected %0d", c, actual, expected[c]);
                    errors = errors + 1;
                end else begin
                    $display("PASS Col %0d: %0d (expected %0d)", c, actual, expected[c]);
                end
            end
        end

        en = 0;
        if (errors == 0) begin
            $display("ALL 8x8 SYSTOLIC ARRAY TESTS PASSED.");
        end else begin
            $display("FAILED with %0d errors.", errors);
            $fatal;
        end
        $finish;
    end
endmodule
