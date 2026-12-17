`timescale 1ns/1ps

module adas_safety_monitor (
    input  wire        clk,
    input  wire        rst_n,

    // Watchdog Timer Controls
    input  wire        wdt_en,
    input  wire        wdt_kick,
    input  wire [15:0] wdt_timeout_val,

    // ECC Inputs from Scratchpad SRAM
    input  wire        ecc_single_err,
    input  wire        ecc_double_err,

    // Fault Clear (from Safety Software)
    input  wire        fault_clear,

    // Safety Status & Safe-State Outputs
    output reg         wdt_timeout_fault,
    output reg  [7:0]  ecc_se_count,
    output reg         ecc_de_fault,
    output wire        safe_state_req
);

    reg [15:0] wdt_cnt;

    // Master ASIL-B Safe State Request
    assign safe_state_req = wdt_timeout_fault | ecc_de_fault;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wdt_cnt           <= 16'd0;
            wdt_timeout_fault <= 1'b0;
            ecc_se_count      <= 8'd0;
            ecc_de_fault      <= 1'b0;
        end else begin
            // -------------------------------------------------
            // 1. Hardware Watchdog Timer
            // -------------------------------------------------
            if (fault_clear) begin
                wdt_timeout_fault <= 1'b0;
                wdt_cnt           <= 16'd0;
            end else if (!wdt_en || wdt_kick) begin
                wdt_cnt <= 16'd0;
            end else if (wdt_cnt >= wdt_timeout_val) begin
                wdt_timeout_fault <= 1'b1;
            end else begin
                wdt_cnt <= wdt_cnt + 16'd1;
            end

            // -------------------------------------------------
            // 2. ECC Single-Bit Error Diagnostic Counter
            // -------------------------------------------------
            if (fault_clear) begin
                ecc_se_count <= 8'd0;
            end else if (ecc_single_err && (ecc_se_count != 8'hFF)) begin
                ecc_se_count <= ecc_se_count + 8'd1;
            end

            // -------------------------------------------------
            // 3. ECC Double-Bit Uncorrectable Fault Latch
            // -------------------------------------------------
            if (fault_clear) begin
                ecc_de_fault <= 1'b0;
            end else if (ecc_double_err) begin
                ecc_de_fault <= 1'b1;
            end
        end
    end

endmodule
