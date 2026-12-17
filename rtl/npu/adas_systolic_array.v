`timescale 1ns/1ps

module adas_systolic_array #(
    parameter ROWS   = 8,
    parameter COLS   = 8,
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        en,
    input  wire [ROWS-1:0]             weight_load_row, // One-hot row select for loading weights
    input  wire [COLS*DATA_W-1:0]      weight_in_flat,  // 8 weights (1 per column)
    input  wire [ROWS*DATA_W-1:0]      act_in_flat,     // 8 activations (1 per row)
    output wire [COLS*ACC_W-1:0]       psum_out_flat    // 8 accumulated INT32 outputs (bottom row)
);

    // Internal interconnect wires between PEs
    wire signed [DATA_W-1:0] act_wire  [0:ROWS-1][0:COLS];
    wire signed [ACC_W-1:0]  psum_wire [0:ROWS][0:COLS-1];
    wire signed [DATA_W-1:0] wgt_col   [0:COLS-1];

    genvar r, c;

    // Unpack column weights and initialize top-row partial sums to 0
    generate
        for (c = 0; c < COLS; c = c + 1) begin : gen_col_init
            assign wgt_col[c]      = weight_in_flat[c*DATA_W +: DATA_W];
            assign psum_wire[0][c] = {ACC_W{1'b0}};
            assign psum_out_flat[c*ACC_W +: ACC_W] = psum_wire[ROWS][c];
        end
    endgenerate

    // Unpack row activations
    generate
        for (r = 0; r < ROWS; r = r + 1) begin : gen_row_init
            assign act_wire[r][0] = act_in_flat[r*DATA_W +: DATA_W];
        end
    endgenerate

    // Instantiate 8x8 Grid of Weight-Stationary MAC PEs
    generate
        for (r = 0; r < ROWS; r = r + 1) begin : gen_rows
            for (c = 0; c < COLS; c = c + 1) begin : gen_cols
                adas_pe_mac #(
                    .DATA_W(DATA_W),
                    .ACC_W(ACC_W)
                ) u_pe (
                    .clk        (clk),
                    .rst_n      (rst_n),
                    .en         (en),
                    .weight_load(weight_load_row[r]),
                    .weight_in  (wgt_col[c]),
                    .act_in     (act_wire[r][c]),
                    .psum_in    (psum_wire[r][c]),
                    .weight_out (), // Unused in row-select broadcast load
                    .act_out    (act_wire[r][c+1]),
                    .psum_out   (psum_wire[r+1][c])
                );
            end
        end
    endgenerate

endmodule
