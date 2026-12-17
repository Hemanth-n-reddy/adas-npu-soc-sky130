`timescale 1ns/1ps

module adas_pe_mac #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     en,          // Global compute enable
    input  wire                     weight_load, // 1 = latch new weight, 0 = hold weight
    input  wire signed [DATA_W-1:0] weight_in,
    input  wire signed [DATA_W-1:0] act_in,
    input  wire signed [ACC_W-1:0]  psum_in,
    output reg  signed [DATA_W-1:0] weight_out,  // Daisy-chain weights downward
    output reg  signed [DATA_W-1:0] act_out,     // Stream activations rightward
    output reg  signed [ACC_W-1:0]  psum_out     // Stream partial sums downward
);

    reg  signed [DATA_W-1:0]     weight_reg;
    wire signed [2*DATA_W-1:0]   prod;

    // Signed INT8 x INT8 multiplication
    assign prod = act_in * weight_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            weight_reg <= {DATA_W{1'b0}};
            weight_out <= {DATA_W{1'b0}};
            act_out    <= {DATA_W{1'b0}};
            psum_out   <= {ACC_W{1'b0}};
        end else if (weight_load) begin
            // Shift weight into this PE and forward previous weight down the column
            weight_reg <= weight_in;
            weight_out <= weight_reg;
        end else if (en) begin
            // Weight-stationary MAC operation
            act_out  <= act_in;
            psum_out <= psum_in + {{(ACC_W-2*DATA_W){prod[2*DATA_W-1]}}, prod};
        end
    end

endmodule
