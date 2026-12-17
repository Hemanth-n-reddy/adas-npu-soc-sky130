`timescale 1ns/1ps

module adas_pingpong_sram #(
    parameter DEPTH  = 256,
    parameter ADDR_W = 8
)(
    input  wire              clk,
    input  wire              rst_n,
    input  wire              bank_sel,       // 0: NPU=Bank0, DMA=Bank1 | 1: NPU=Bank1, DMA=Bank0

    // DMA Write Port (32-bit raw data)
    input  wire              dma_we,
    input  wire [ADDR_W-1:0] dma_waddr,
    input  wire [31:0]       dma_wdata,

    // NPU Read Port (32-bit ECC-corrected data)
    input  wire              npu_re,
    input  wire [ADDR_W-1:0] npu_raddr,
    output reg               npu_rvalid,
    output wire [31:0]       npu_rdata,

    // ISO 26262 ECC Safety Flags
    output wire              ecc_single_err,
    output wire              ecc_double_err
);

    // Two 39-bit SRAM banks (32-bit data + 7-bit SECDED ECC)
    reg [38:0] bank0 [0:DEPTH-1];
    reg [38:0] bank1 [0:DEPTH-1];

    wire [38:0] dma_cw_enc;
    reg  [38:0] npu_cw_raw;
    wire        se_raw;
    wire        de_raw;

    // Instantiate SECDED ECC Encoder (DMA side) & Decoder (NPU side)
    adas_ecc_secded u_ecc (
        .data_in      (dma_wdata),
        .codeword_out (dma_cw_enc),
        .codeword_in  (npu_cw_raw),
        .data_out     (npu_rdata),
        .single_err   (se_raw),
        .double_err   (de_raw)
    );

    // Gate ECC flags with valid read cycle
    assign ecc_single_err = npu_rvalid & se_raw;
    assign ecc_double_err = npu_rvalid & de_raw;

    // Ping-Pong Write & Synchronous Read Logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            npu_rvalid <= 1'b0;
            npu_cw_raw <= 39'd0;
        end else begin
            // DMA writes to the inactive bank
            if (dma_we) begin
                if (bank_sel == 1'b0)
                    bank1[dma_waddr] <= dma_cw_enc;
                else
                    bank0[dma_waddr] <= dma_cw_enc;
            end

            // NPU reads from the active bank
            npu_rvalid <= npu_re;
            if (npu_re) begin
                if (bank_sel == 1'b0)
                    npu_cw_raw <= bank0[npu_raddr];
                else
                    npu_cw_raw <= bank1[npu_raddr];
            end
        end
    end

endmodule
