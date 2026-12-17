# SAE Level 2 ADAS Perception NPU ASIC SoC (Verilog / SKY130)

![Process](https://img.shields.io/badge/PDK-SkyWater%20130nm%20(SKY130)-blue)
![Flow](https://img.shields.io/badge/EDA-Icarus%20Verilog%20%7C%20Yosys%20%7C%20OpenLane%202-green)
![Safety](https://img.shields.io/badge/Safety-ISO%2026262%20ASIL--B-orange)
![DRC](https://img.shields.io/badge/OpenLane%20DRC-Passed-brightgreen)

An end-to-end, synthesizable **SAE Level 2 ADAS Front-Camera Perception Neural Processing Unit (NPU) SoC** implemented in Verilog HDL. Designed for automotive edge inference workloads (lane-keeping assist, object detection, and AEB perception pipelines), the SoC integrates an **8×8 Weight-Stationary INT8 Systolic Array**, a **Hardware Post-Processing Unit (PPU)**, an **AXI4-Lite CSR Control Interface**, **Double-Buffered SECDED ECC Scratchpad SRAM**, and an **ISO 26262 ASIL-B Safety Monitor**.

---

## 1. Application-Level Context

Modern SAE Level 2 ADAS front-camera pipelines run quantized **INT8 Convolutional Neural Networks (CNNs)** for real-time bounding-box detection and semantic segmentation under strict latency and functional safety budgets. This SoC addresses those requirements through:
- **Deterministic Latency:** Weight-stationary systolic dataflow eliminates off-chip weight thrashing during 2D convolution/GEMM tiles.
- **Zero-Bubble Memory Streaming:** Double-buffered (Ping-Pong) scratchpad SRAM overlaps host DMA transfers with NPU compute.
- **Automotive Functional Safety (ISO 26262 ASIL-B):** Every 32-bit SRAM word is protected by Hamming(39,32) Single-Error Correction / Double-Error Detection (SECDED) ECC, supervised by a hardware watchdog timer that asserts `safe_state_req` on uncorrectable faults or compute hangs.

---

## 2. System Architecture

```text
                    +-------------------------------------------------------+
                    |                    adas_soc_top                       |
                    |                                                       |
  Host CPU          |  +-------------------+        +--------------------+  |
 (AXI4-Lite) ------>|  | adas_npu_axi_lite |------->| adas_safety_monitor|-----> safe_state_req
  IRQ <-------------|  | (CSRs, FSM, IRQ)  |        | (WDT + ECC Faults) |  |
                    |  +---------+---------+        +---------^----------+  |
                    |            | Control                    | ECC Status  |
                    |            v                            |             |
  DMA Bus --------->|  +-------------------+        +---------+----------+  |
                    |  | adas_pingpong_sram|        |  adas_ecc_secded   |  |
                    |  | (2x 256x39b Banks)|<------>|  Hamming (39,32)   |  |
                    |  +---------+---------+        +--------------------+  |
                    |            | Activations                              |
                    |            v                                          |
                    |  +-------------------+        +--------------------+  |
  Weights --------->|  |adas_systolic_array|------->|      adas_ppu      |-----> ofm_data_flat[63:0]
                    |  | 8x8 INT8 MACs     | INT32  | ReLU, Shift, Clamp |-----> ofm_valid_out
                    |  +-------------------+        +--------------------+  |
                    +-------------------------------------------------------+
