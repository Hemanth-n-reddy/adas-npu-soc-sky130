`timescale 1ns/1ps

module tb_adas_safety_monitor;
    reg         clk = 0;
    reg         rst_n = 0;
    reg         wdt_en = 0;
    reg         wdt_kick = 0;
    reg  [15:0] wdt_timeout_val = 16'd10;
    reg         ecc_single_err = 0;
    reg         ecc_double_err = 0;
    reg         fault_clear = 0;

    wire        wdt_timeout_fault;
    wire [7:0]  ecc_se_count;
    wire        ecc_de_fault;
    wire        safe_state_req;

    adas_safety_monitor dut (
        .clk(clk), .rst_n(rst_n),
        .wdt_en(wdt_en), .wdt_kick(wdt_kick), .wdt_timeout_val(wdt_timeout_val),
        .ecc_single_err(ecc_single_err), .ecc_double_err(ecc_double_err),
        .fault_clear(fault_clear),
        .wdt_timeout_fault(wdt_timeout_fault), .ecc_se_count(ecc_se_count),
        .ecc_de_fault(ecc_de_fault), .safe_state_req(safe_state_req)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("sim/safety_monitor.vcd");
        $dumpvars(0, tb_adas_safety_monitor);

        #12 rst_n = 1;

        // Test 1: Enable WDT and kick before timeout -> no fault
        @(negedge clk);
        wdt_en = 1;
        repeat (5) @(posedge clk);
        @(negedge clk); wdt_kick = 1;
        @(posedge clk);
        @(negedge clk); wdt_kick = 0;
        repeat (5) @(posedge clk);
        #1;
        if (safe_state_req !== 1'b0) begin
            $display("FAIL Test 1: Unexpected fault during healthy WDT kick.");
            $fatal;
        end else begin
            $display("PASS Test 1: Healthy WDT heartbeat verified.");
        end

        // Test 2: Stop kicking WDT -> should trigger timeout fault & safe_state_req
        repeat (12) @(posedge clk);
        #1;
        if (!wdt_timeout_fault || !safe_state_req) begin
            $display("FAIL Test 2: WDT timeout did not assert safe_state_req.");
            $fatal;
        end else begin
            $display("PASS Test 2: WDT timeout fault & safe_state_req asserted.");
        end

        // Clear faults
        @(negedge clk); fault_clear = 1;
        @(posedge clk);
        @(negedge clk); fault_clear = 0; wdt_en = 0;

        // Test 3: 2 Single-bit ECC errors (count=2, no safe_state) + 1 Double-bit error (safe_state=1)
        @(negedge clk); ecc_single_err = 1;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk); ecc_single_err = 0;
        #1;
        if (ecc_se_count !== 8'd2 || safe_state_req !== 1'b0) begin
            $display("FAIL Test 3a: ecc_se_count=%0d (exp 2), safe_state=%b (exp 0)", ecc_se_count, safe_state_req);
            $fatal;
        end

        @(negedge clk); ecc_double_err = 1;
        @(posedge clk);
        @(negedge clk); ecc_double_err = 0;
        #1;
        if (!ecc_de_fault || !safe_state_req) begin
            $display("FAIL Test 3b: Double-bit ECC fault did not assert safe_state_req.");
            $fatal;
        end else begin
            $display("PASS Test 3: ECC SE counter (2) and DE safe_state_req verified.");
        end

        $display("ALL ISO 26262 SAFETY MONITOR TESTS PASSED.");
        $finish;
    end
endmodule
