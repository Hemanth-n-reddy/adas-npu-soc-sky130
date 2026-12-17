`timescale 1ns/1ps

module adas_soc_top #(
    parameter ROWS   = 8,
    parameter COLS   = 8,
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                        clk,
    input  wire                        rst_n,

    // AXI4-Lite Slave Interface (Host RISC-V CPU -> NPU CSRs)
    input  wire [7:0]                  s_axi_awaddr,
    input  wire                        s_axi_awvalid,
    output wire                        s_axi_awready,
    input  wire [31:0]                 s_axi_wdata,
    input  wire [3:0]                  s_axi_wstrb,
    input  wire                        s_axi_wvalid,
    output wire                        s_axi_wready,
    output wire [1:0]                  s_axi_bresp,
    output wire                        s_axi_bvalid,
    input  wire                        s_axi_bready,
    input  wire [7:0]                  s_axi_araddr,
    input  wire                        s_axi_arvalid,
    output wire                        s_axi_arready,
    output wire [31:0]                 s_axi_rdata,
    output wire [1:0]                  s_axi_rresp,
    output wire                        s_axi_rvalid,
    input  wire                        s_axi_rready,

    // DMA Scratchpad Ingress & Bank Control
    input  wire                        sram_bank_sel,
    input  wire                        dma_we,
    input  wire [7:0]                  dma_waddr,
    input  wire [31:0]                 dma_wdata,
    input  wire                        npu_sram_re,
    input  wire [7:0]                  npu_sram_raddr,
    output wire                        npu_sram_rvalid,
    output wire [31:0]                 npu_sram_rdata,

    // Direct NPU Weight & Activation Stream Inputs
    input  wire [COLS*DATA_W-1:0]      weight_in_flat,
    input  wire [ROWS*DATA_W-1:0]      act_in_flat,

    // Post-Processed INT8 Inference Output
    output wire                        ofm_valid_out,
    output wire [COLS*DATA_W-1:0]      ofm_data_flat,

    // ISO 26262 Safety Island Controls & Outputs
    input  wire                        wdt_en,
    input  wire                        wdt_kick,
    input  wire [15:0]                 wdt_timeout_val,
    input  wire                        fault_clear,
    output wire                        npu_irq_out,
    output wire                        wdt_timeout_fault,
    output wire [7:0]                  ecc_se_count,
    output wire                        ecc_de_fault,
    output wire                        safe_state_req
);

    // Internal Interconnect Wires
    wire [ROWS-1:0]        weight_load_row;
    wire                   array_en;
    wire                   ppu_valid_in;
    wire                   relu_en;
    wire [4:0]             quant_shift;
    wire signed [7:0]      zero_point;
    wire [COLS*ACC_W-1:0]  psum_out_flat;
    wire                   ecc_single_err;
    wire                   ecc_double_err;

    // 1. AXI4-Lite CSR & NPU Execution Sequencer
    adas_npu_axi_lite #(
        .ADDR_W(8), .DATA_W(32), .ROWS(ROWS)
    ) u_npu_ctrl (
        .clk             (clk),
        .rst_n           (rst_n),
        .s_axi_awaddr    (s_axi_awaddr),
        .s_axi_awvalid   (s_axi_awvalid),
        .s_axi_awready   (s_axi_awready),
        .s_axi_wdata     (s_axi_wdata),
        .s_axi_wstrb     (s_axi_wstrb),
        .s_axi_wvalid    (s_axi_wvalid),
        .s_axi_wready    (s_axi_wready),
        .s_axi_bresp     (s_axi_bresp),
        .s_axi_bvalid    (s_axi_bvalid),
        .s_axi_bready    (s_axi_bready),
        .s_axi_araddr    (s_axi_araddr),
        .s_axi_arvalid   (s_axi_arvalid),
        .s_axi_arready   (s_axi_arready),
        .s_axi_rdata     (s_axi_rdata),
        .s_axi_rresp     (s_axi_rresp),
        .s_axi_rvalid    (s_axi_rvalid),
        .s_axi_rready    (s_axi_rready),
        .ecc_single_err  (ecc_single_err),
        .ecc_double_err  (ecc_double_err),
        .weight_load_row (weight_load_row),
        .array_en        (array_en),
        .ppu_valid_in    (ppu_valid_in),
        .relu_en         (relu_en),
        .quant_shift     (quant_shift),
        .zero_point      (zero_point),
        .irq_out         (npu_irq_out)
    );

    // 2. 8x8 Weight-Stationary INT8 Systolic Array (64 MACs)
    adas_systolic_array #(
        .ROWS(ROWS), .COLS(COLS), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) u_systolic_array (
        .clk             (clk),
        .rst_n           (rst_n),
        .en              (array_en),
        .weight_load_row (weight_load_row),
        .weight_in_flat  (weight_in_flat),
        .act_in_flat     (act_in_flat),
        .psum_out_flat   (psum_out_flat)
    );

    // 3. Post-Processing Unit (ReLU + Requantization + INT8 Clamping)
    adas_ppu #(
        .COLS(COLS), .ACC_W(ACC_W), .DATA_W(DATA_W)
    ) u_ppu (
        .clk           (clk),
        .rst_n         (rst_n),
        .valid_in      (ppu_valid_in),
        .relu_en       (relu_en),
        .quant_shift   (quant_shift),
        .zero_point    (zero_point),
        .psum_in_flat  (psum_out_flat),
        .valid_out     (ofm_valid_out),
        .out_data_flat (ofm_data_flat)
    );

    // 4. Double-Buffered SECDED ECC Scratchpad SRAM
    adas_pingpong_sram #(
        .DEPTH(256), .ADDR_W(8)
    ) u_scratchpad (
        .clk            (clk),
        .rst_n          (rst_n),
        .bank_sel       (sram_bank_sel),
        .dma_we         (dma_we),
        .dma_waddr      (dma_waddr),
        .dma_wdata      (dma_wdata),
        .npu_re         (npu_sram_re),
        .npu_raddr      (npu_sram_raddr),
        .npu_rvalid     (npu_sram_rvalid),
        .npu_rdata      (npu_sram_rdata),
        .ecc_single_err (ecc_single_err),
        .ecc_double_err (ecc_double_err)
    );

    // 5. ISO 26262 ASIL-B Safety Monitor
    adas_safety_monitor u_safety_monitor (
        .clk               (clk),
        .rst_n             (rst_n),
        .wdt_en            (wdt_en),
        .wdt_kick          (wdt_kick),
        .wdt_timeout_val   (wdt_timeout_val),
        .ecc_single_err    (ecc_single_err),
        .ecc_double_err    (ecc_double_err),
        .fault_clear       (fault_clear),
        .wdt_timeout_fault (wdt_timeout_fault),
        .ecc_se_count      (ecc_se_count),
        .ecc_de_fault      (ecc_de_fault),
        .safe_state_req    (safe_state_req)
    );

endmodule
