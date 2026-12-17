`timescale 1ns/1ps

module adas_ppu #(
    parameter COLS   = 8,
    parameter ACC_W  = 32,
    parameter DATA_W = 8
)(
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        valid_in,
    input  wire                        relu_en,
    input  wire [4:0]                  quant_shift,
    input  wire signed [DATA_W-1:0]    zero_point,
    input  wire [COLS*ACC_W-1:0]       psum_in_flat,
    output reg                         valid_out,
    output reg  [COLS*DATA_W-1:0]      out_data_flat
);

    integer i;
    reg signed [ACC_W-1:0]  val_in;
    reg signed [ACC_W-1:0]  val_relu;
    reg signed [ACC_W-1:0]  val_shifted;
    reg signed [DATA_W-1:0] val_clamped;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_out     <= 1'b0;
            out_data_flat <= {COLS*DATA_W{1'b0}};
        end else begin
            valid_out <= valid_in;
            if (valid_in) begin
                for (i = 0; i < COLS; i = i + 1) begin
                    val_in = $signed(psum_in_flat[i*ACC_W +: ACC_W]);

                    if (relu_en && (val_in < 32'sd0))
                        val_relu = 32'sd0;
                    else
                        val_relu = val_in;

                    val_shifted = val_relu >>> quant_shift;
                    val_shifted = val_shifted + $signed({{(ACC_W-DATA_W){zero_point[DATA_W-1]}}, zero_point});

                    if (val_shifted > 32'sd127)
                        val_clamped = 8'sd127;
                    else if (val_shifted < -32'sd128)
                        val_clamped = -8'sd128;
                    else
                        val_clamped = val_shifted[DATA_W-1:0];

                    out_data_flat[i*DATA_W +: DATA_W] <= val_clamped;
                end
            end
        end
    end

endmodule
