`timescale 1ns/1ps

module adas_npu_axi_lite #(
    parameter ADDR_W = 8,
    parameter DATA_W = 32,
    parameter ROWS   = 8
)(
    input  wire                  clk,
    input  wire                  rst_n,

    // AXI4-Lite Write Address Channel
    input  wire [ADDR_W-1:0]     s_axi_awaddr,
    input  wire                  s_axi_awvalid,
    output reg                   s_axi_awready,

    // AXI4-Lite Write Data Channel
    input  wire [DATA_W-1:0]     s_axi_wdata,
    input  wire [3:0]            s_axi_wstrb,
    input  wire                  s_axi_wvalid,
    output reg                   s_axi_wready,

    // AXI4-Lite Write Response Channel
    output reg  [1:0]            s_axi_bresp,
    output reg                   s_axi_bvalid,
    input  wire                  s_axi_bready,

    // AXI4-Lite Read Address Channel
    input  wire [ADDR_W-1:0]     s_axi_araddr,
    input  wire                  s_axi_arvalid,
    output reg                   s_axi_arready,

    // AXI4-Lite Read Data Channel
    output reg  [DATA_W-1:0]     s_axi_rdata,
    output reg  [1:0]            s_axi_rresp,
    output reg                   s_axi_rvalid,
    input  wire                  s_axi_rready,

    // ECC Safety Status Inputs (from Memory Subsystem)
    input  wire                  ecc_single_err,
    input  wire                  ecc_double_err,

    // NPU Datapath Control Outputs
    output reg  [ROWS-1:0]       weight_load_row,
    output reg                   array_en,
    output reg                   ppu_valid_in,
    output wire                  relu_en,
    output wire [4:0]            quant_shift,
    output wire signed [7:0]     zero_point,
    output wire                  irq_out
);

    // CSR Registers
    reg [31:0] reg_ctrl;     // 0x00: [0]Start, [1]SoftRst, [2]WgtLoad, [3]ReLU
    reg [31:0] reg_dim_m;    // 0x08: Compute cycle count
    reg [31:0] reg_quant;    // 0x0C: [4:0]Shift, [15:8]ZeroPoint
    reg [31:0] reg_wgt_addr; // 0x10
    reg [31:0] reg_ifm_addr; // 0x14
    reg [31:0] reg_ofm_addr; // 0x18
    reg [31:0] reg_irq_en;   // 0x1C: [0]Done IRQ En, [1]Fault IRQ En

    // FSM States
    localparam ST_IDLE     = 2'd0;
    localparam ST_LOAD_WGT = 2'd1;
    localparam ST_COMPUTE  = 2'd2;
    localparam ST_DONE     = 2'd3;

    reg [1:0]  state;
    reg [15:0] cycle_cnt;
    reg        status_busy;
    reg        status_done;

    assign relu_en     = reg_ctrl[3];
    assign quant_shift = reg_quant[4:0];
    assign zero_point  = reg_quant[15:8];
    assign irq_out     = (status_done & reg_irq_en[0]) | (ecc_double_err & reg_irq_en[1]);

    // ---------------------------------------------------------
    // AXI4-Lite Write Logic
    // ---------------------------------------------------------
    wire write_fire = s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bresp   <= 2'b00;
            reg_ctrl      <= 32'd0;
            reg_dim_m     <= 32'd16;
            reg_quant     <= 32'd0;
            reg_wgt_addr  <= 32'd0;
            reg_ifm_addr  <= 32'd0;
            reg_ofm_addr  <= 32'd0;
            reg_irq_en    <= 32'd0;
        end else begin
            // Auto-clear Start [0] and Soft Reset [1] bits after 1 cycle
            reg_ctrl[0] <= 1'b0;
            reg_ctrl[1] <= 1'b0;

            if (write_fire) begin
                s_axi_awready <= 1'b1;
                s_axi_wready  <= 1'b1;
                s_axi_bvalid  <= 1'b1;
                s_axi_bresp   <= 2'b00; // OKAY

                case (s_axi_awaddr[7:0])
                    8'h00: reg_ctrl     <= s_axi_wdata;
                    8'h08: reg_dim_m    <= s_axi_wdata;
                    8'h0C: reg_quant    <= s_axi_wdata;
                    8'h10: reg_wgt_addr <= s_axi_wdata;
                    8'h14: reg_ifm_addr <= s_axi_wdata;
                    8'h18: reg_ofm_addr <= s_axi_wdata;
                    8'h1C: reg_irq_en   <= s_axi_wdata;
                    default: ;
                endcase
            end else begin
                s_axi_awready <= 1'b0;
                s_axi_wready  <= 1'b0;
                if (s_axi_bvalid && s_axi_bready)
                    s_axi_bvalid <= 1'b0;
            end
        end
    end

    // ---------------------------------------------------------
    // AXI4-Lite Read Logic
    // ---------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rresp   <= 2'b00;
            s_axi_rdata   <= 32'd0;
        end else begin
            if (s_axi_arvalid && !s_axi_rvalid) begin
                s_axi_arready <= 1'b1;
                s_axi_rvalid  <= 1'b1;
                s_axi_rresp   <= 2'b00; // OKAY

                case (s_axi_araddr[7:0])
                    8'h00: s_axi_rdata <= reg_ctrl;
                    8'h04: s_axi_rdata <= {28'd0, ecc_double_err, ecc_single_err, status_done, status_busy};
                    8'h08: s_axi_rdata <= reg_dim_m;
                    8'h0C: s_axi_rdata <= reg_quant;
                    8'h10: s_axi_rdata <= reg_wgt_addr;
                    8'h14: s_axi_rdata <= reg_ifm_addr;
                    8'h18: s_axi_rdata <= reg_ofm_addr;
                    8'h1C: s_axi_rdata <= reg_irq_en;
                    default: s_axi_rdata <= 32'hDEAD_BEEF;
                endcase
            end else begin
                s_axi_arready <= 1'b0;
                if (s_axi_rvalid && s_axi_rready)
                    s_axi_rvalid <= 1'b0;
            end
        end
    end

    // ---------------------------------------------------------
    // NPU Execution Sequencer FSM
    // ---------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= ST_IDLE;
            cycle_cnt       <= 16'd0;
            status_busy     <= 1'b0;
            status_done     <= 1'b0;
            weight_load_row <= {ROWS{1'b0}};
            array_en        <= 1'b0;
            ppu_valid_in    <= 1'b0;
        end else if (reg_ctrl[1]) begin
            // Soft Reset
            state           <= ST_IDLE;
            cycle_cnt       <= 16'd0;
            status_busy     <= 1'b0;
            status_done     <= 1'b0;
            weight_load_row <= {ROWS{1'b0}};
            array_en        <= 1'b0;
            ppu_valid_in    <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    weight_load_row <= {ROWS{1'b0}};
                    array_en        <= 1'b0;
                    ppu_valid_in    <= 1'b0;
                    if (reg_ctrl[0]) begin
                        status_busy <= 1'b1;
                        status_done <= 1'b0;
                        cycle_cnt   <= 16'd0;
                        if (reg_ctrl[2])
                            state <= ST_LOAD_WGT;
                        else
                            state <= ST_COMPUTE;
                    end
                end

                ST_LOAD_WGT: begin
                    weight_load_row <= (8'd1 << cycle_cnt[2:0]);
                    if (cycle_cnt == ROWS - 1) begin
                        cycle_cnt <= 16'd0;
                        state     <= ST_COMPUTE;
                    end else begin
                        cycle_cnt <= cycle_cnt + 16'd1;
                    end
                end

                ST_COMPUTE: begin
                    weight_load_row <= {ROWS{1'b0}};
                    array_en        <= 1'b1;
                    ppu_valid_in    <= (cycle_cnt >= (ROWS - 1));
                    if (cycle_cnt == reg_dim_m[15:0] - 16'd1) begin
                        state <= ST_DONE;
                    end else begin
                        cycle_cnt <= cycle_cnt + 16'd1;
                    end
                end

                ST_DONE: begin
                    array_en     <= 1'b0;
                    ppu_valid_in <= 1'b0;
                    status_busy  <= 1'b0;
                    status_done  <= 1'b1;
                    state        <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
