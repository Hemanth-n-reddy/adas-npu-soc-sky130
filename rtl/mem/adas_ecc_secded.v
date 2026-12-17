`timescale 1ns/1ps

module adas_ecc_secded (
    // Encoder (Write to SRAM)
    input  wire [31:0] data_in,
    output reg  [38:0] codeword_out,

    // Decoder (Read from SRAM)
    input  wire [38:0] codeword_in,
    output reg  [31:0] data_out,
    output reg         single_err,
    output reg         double_err
);

    // ---------------------------------------------------------
    // SECDED Hamming(39, 32) Encoder
    // ---------------------------------------------------------
    reg [38:1] enc_cw;
    reg p1, p2, p4, p8, p16, p32;
    integer k, d_idx;

    always @(*) begin
        d_idx = 0;
        for (k = 1; k <= 38; k = k + 1) begin
            if (k == 1 || k == 2 || k == 4 || k == 8 || k == 16 || k == 32)
                enc_cw[k] = 1'b0;
            else begin
                enc_cw[k] = data_in[d_idx];
                d_idx = d_idx + 1;
            end
        end

        p1 = 0; p2 = 0; p4 = 0; p8 = 0; p16 = 0; p32 = 0;
        for (k = 1; k <= 38; k = k + 1) begin
            if ((k & 1)  != 0) p1  = p1  ^ enc_cw[k];
            if ((k & 2)  != 0) p2  = p2  ^ enc_cw[k];
            if ((k & 4)  != 0) p4  = p4  ^ enc_cw[k];
            if ((k & 8)  != 0) p8  = p8  ^ enc_cw[k];
            if ((k & 16) != 0) p16 = p16 ^ enc_cw[k];
            if ((k & 32) != 0) p32 = p32 ^ enc_cw[k];
        end

        enc_cw[1]  = p1;
        enc_cw[2]  = p2;
        enc_cw[4]  = p4;
        enc_cw[8]  = p8;
        enc_cw[16] = p16;
        enc_cw[32] = p32;

        // Bit 38 = overall parity over bits [38:1]
        codeword_out = {^enc_cw[38:1], enc_cw[38:1]};
    end

    // ---------------------------------------------------------
    // SECDED Hamming(39, 32) Decoder & Corrector
    // ---------------------------------------------------------
    reg [38:1] rx_cw;
    reg [38:1] corr_cw;
    reg s1, s2, s4, s8, s16, s32;
    reg [5:0]  syndrome;
    reg        overall_err;
    integer m, out_idx;

    always @(*) begin
        rx_cw       = codeword_in[37:0];
        overall_err = (^rx_cw[38:1]) ^ codeword_in[38];

        s1 = 0; s2 = 0; s4 = 0; s8 = 0; s16 = 0; s32 = 0;
        for (m = 1; m <= 38; m = m + 1) begin
            if ((m & 1)  != 0) s1  = s1  ^ rx_cw[m];
            if ((m & 2)  != 0) s2  = s2  ^ rx_cw[m];
            if ((m & 4)  != 0) s4  = s4  ^ rx_cw[m];
            if ((m & 8)  != 0) s8  = s8  ^ rx_cw[m];
            if ((m & 16) != 0) s16 = s16 ^ rx_cw[m];
            if ((m & 32) != 0) s32 = s32 ^ rx_cw[m];
        end

        syndrome = {s32, s16, s8, s4, s2, s1};
        corr_cw  = rx_cw;

        // Correct single-bit error if syndrome points to a valid bit [1..38]
        if (overall_err && (syndrome != 6'd0) && (syndrome <= 6'd38)) begin
            corr_cw[syndrome] = ~corr_cw[syndrome];
        end

        // Extract corrected 32-bit data
        out_idx = 0;
        for (m = 1; m <= 38; m = m + 1) begin
            if (!(m == 1 || m == 2 || m == 4 || m == 8 || m == 16 || m == 32)) begin
                data_out[out_idx] = corr_cw[m];
                out_idx = out_idx + 1;
            end
        end

        // ISO 26262 Error Flags
        single_err = overall_err;
        double_err = (!overall_err) && (syndrome != 6'd0);
    end

endmodule
