# SAE Level 2 ADAS Perception NPU ASIC SoC (Verilog / SKY130)

![Process](https://img.shields.io/badge/PDK-SkyWater%20130nm%20(SKY130)-blue)
![Flow](https://img.shields.io/badge/EDA-Icarus%20Verilog%20%7C%20Yosys%20%7C%20OpenLane%202-green)
![Safety](https://img.shields.io/badge/Safety-ISO%2026262%20ASIL--B-orange)
![DRC](https://img.shields.io/badge/OpenLane%20DRC-Passed-brightgreen)

An end-to-end, synthesizable **SAE Level 2 ADAS Front-Camera Perception Neural Processing Unit (NPU) SoC** implemented in Verilog HDL. Designed for automotive edge inference workloads (Lane-Keeping Assist, Multi-Object Detection, and Autonomous Emergency Braking), the SoC integrates an **8×8 Weight-Stationary INT8 Systolic Array**, an **8-Lane Hardware Post-Processing Unit (PPU)**, an **AXI4-Lite CSR Control Interface**, **Double-Buffered SECDED ECC Scratchpad SRAM**, and an **ISO 26262 ASIL-B Safety Monitor**.

---

## 1. Application-Level Context

Modern SAE Level 2 ADAS front-camera pipelines run quantized **INT8 Convolutional Neural Networks (CNNs)** for real-time bounding-box detection and semantic segmentation under strict latency and functional safety budgets.

![SAE Level 2 ADAS Front-Camera Perception Pipeline](docs/images/adas_pipeline.png)

- **Deterministic Latency:** Weight-stationary systolic dataflow eliminates off-chip weight thrashing during 2D convolution/GEMM tiles.
- **Zero-Bubble Memory Streaming:** Double-buffered (Ping-Pong) scratchpad SRAM overlaps host DMA transfers with NPU compute.
- **Automotive Functional Safety (ISO 26262 ASIL-B):** Every 32-bit SRAM word is protected by Hamming(39,32) Single-Error Correction / Double-Error Detection (SECDED) ECC, supervised by a hardware watchdog timer that asserts `safe_state_req` on uncorrectable faults or compute hangs.

---

## 2. System Architecture

![SAE Level 2 ADAS Perception NPU SoC Architecture](docs/images/soc_architecture.png)

### RTL Module Breakdown

| Subsystem | Module File | Key Specifications |
| :--- | :--- | :--- |
| **Processing Element** | `rtl/npu/adas_pe_mac.v` | Signed INT8×INT8 multiplier with INT32 accumulation and weight-stationary register |
| **Compute Core** | `rtl/npu/adas_systolic_array.v` | 8×8 (64 MAC) systolic array with pipelined activation/partial-sum propagation |
| **Post-Processing** | `rtl/npu/adas_ppu.v` | 8-lane hardware ReLU, arithmetic right-shift requantization, zero-point offset, INT8 clamping |
| **Host Interface** | `rtl/npu/adas_npu_axi_lite.v` | 32-bit AXI4-Lite CSR slave, hardware inference sequencer FSM, Done/Fault IRQ |
| **ECC Codec** | `rtl/mem/adas_ecc_secded.v` | Combinational Hamming(39,32) encoder/decoder with SE correction & DE detection |
| **Scratchpad Memory** | `rtl/mem/adas_pingpong_sram.v` | Dual-bank (256×39-bit) Ping-Pong SRAM with integrated SECDED ECC protection |
| **Safety Monitor** | `rtl/safety/adas_safety_monitor.v` | ISO 26262 ASIL-B hardware watchdog timer, ECC SE counter, DE fault latch, `safe_state_req` |
| **Top-Level SoC** | `rtl/soc/adas_soc_top.v` | Full-chip integration wrapper |

---

## 3. AXI4-Lite CSR Register Map (Base: `0x4000_0000`)

| Offset | Register | Access | Bit Fields / Description |
| :--- | :--- | :--- | :--- |
| `0x00` | `NPU_CTRL` | RW | `[0]` Start, `[1]` Soft Reset, `[2]` Weight Load Mode, `[3]` ReLU Enable |
| `0x04` | `NPU_STATUS` | RO | `[0]` Busy, `[1]` Done, `[2]` ECC Single-Bit Corrected, `[3]` ECC Double-Bit Fault |
| `0x08` | `NPU_DIM_M` | RW | Compute tile cycle count |
| `0x0C` | `NPU_QUANT` | RW | `[4:0]` Arithmetic right-shift amount, `[15:8]` Zero-point offset |
| `0x10` | `NPU_WGT_ADDR` | RW | Weight scratchpad base address |
| `0x14` | `NPU_IFM_ADDR` | RW | Input Feature Map base address |
| `0x18` | `NPU_OFM_ADDR` | RW | Output Feature Map base address |
| `0x1C` | `NPU_IRQ_EN` | RW | `[0]` Inference Done IRQ enable, `[1]` Safety Fault IRQ enable |

---

## 4. Functional Verification (Icarus Verilog + GTKWave)

All 8 subsystems and the full-chip SoC are verified via self-checking testbenches automated through `make test`:
- **Unit Suites (7):** MAC PE, 8×8 Systolic Array, PPU (ReLU/clamping), AXI4-Lite CSRs, SECDED ECC (all 39 single-bit fault injections corrected & double-bit fault detection), Ping-Pong SRAM, and ISO 26262 Watchdog/Fault Monitor.
- **Full-Chip Integration (`tb_adas_soc_top.v`):** Configures CSRs over AXI4-Lite (`0x0000000D`), streams INT8 weights/activations, verifies exact requantized output (`0x2020202020202020` across all 8 columns), confirms `npu_irq_out` assertion, and verifies `safe_state_req == 0`.

### Automated Regression Results
![All 8 Verification Suites Passed](docs/images/regression_pass.png)

### Full-Chip GTKWave Simulation
![Full-Chip GTKWave Simulation](docs/images/gtkwave_soc.png)

---

## 5. ASIC Logic Synthesis (Yosys)

Full-chip synthesis (`synth/synth.ys`) completed cleanly in **Yosys 0.33** with zero errors:
- **Runtime / Peak RAM:** `25.35 s` CPU time, `250.61 MB` peak memory.
- **Architectural Note:** Behavioral 256×39-bit SRAM arrays synthesize to ~42,395 logic gates/flip-flops in generic tech-mapping; for full-chip tape-out, these arrays are designed to be replaced with compiled **OpenRAM** hard macros.

---

## 6. Physical Design & Signoff (OpenLane 2 / SKY130)

The **Post-Processing Unit (`adas_ppu`)** was hardened end-to-end from RTL to GDSII using **OpenLane 2 (`2.3.10`)** targeting the **SkyWater 130nm (`sky130A`)** PDK across all 78 classic flow stages (`6m 43s` runtime).

### Physical Metrics (`adas_ppu.gds`)

| Metric | Value | Notes |
| :--- | :--- | :--- |
| **Target PDK** | `sky130A` (130nm) | High-density standard cell library (`sky130_fd_sc_hd`) |
| **Die Dimensions (Chip Size)** | **302.85 µm × 313.57 µm** | ~0.30 mm × 0.31 mm |
| **Total Die Area** | **94,961.6 µm²** | `0.0950 mm²` |
| **Core Area** | **84,878.9 µm²** | `0.0849 mm²` |
| **Standard Cells** | **4,967 cells** | Logic, flip-flops, buffers, decap/tap cells |
| **Total Transistors** | **41,467 MOSFETs** | `20,730` NMOS + `20,737` PMOS (extracted SPICE) |
| **Core Utilization** | **41.34%** | Matched 40% target |
| **Total Wirelength** | **124,662 µm** | `12.47 cm` of multi-layer metal interconnect |
| **DRC Signoff** | **Passed (0 violations)** | Clean Magic/KLayout DRC |

> **Timing Signoff Note:** At 50 MHz (`CLOCK_PERIOD = 20.0 ns`), worst-case slow-corner STA (`ss_100C_1v60`) reported minor setup and max-slew violations across the single-cycle 8-lane 32-bit shift/clamp combinational path. Full multi-corner timing closure can be achieved by relaxing the clock period to `30.0 ns` or inserting a 1-stage pipeline register inside `adas_ppu.v`.

| Full Die Layout (`adas_ppu.gds`) | Standard Cell & Metal Routing Detail |
| :---: | :---: |
| ![KLayout Full Die](docs/images/klayout_ppu_full.png) | ![KLayout Zoom](docs/images/klayout_ppu_zoom.png) |

---

## 7. Quick Start (Ubuntu)

```bash
# 1. Run all 8 unit and full-chip self-checking testbenches
make test

# 2. Run Yosys ASIC logic synthesis
make synth

# 3. Inspect full-chip waveforms in GTKWave
make wave

# 4. Run OpenLane 2 RTL-to-GDSII flow on adas_ppu (requires Docker + SKY130 PDK)
docker run --rm -it \
  -v $(pwd):/work \
  -v ~/.volare:/volare \
  -e PDK_ROOT=/volare \
  -w /work \
  ghcr.io/efabless/openlane2:2.3.10 \
  openlane --pdk sky130A openlane/config_ppu.json
```

---

## 8. Future Roadmap
- Replace behavioral `adas_pingpong_sram.v` with compiled **OpenRAM** SKY130 hard macros for full-chip (`adas_soc_top`) GDSII tape-out (~1.2–1.8 mm² estimated die area).
- Add a 1-stage pipeline register in `adas_ppu.v` for zero-violation `ss_100C_1v60` timing signoff at 50 MHz+.
- Integrate DFT (scan-chain insertion & MBIST) and mixed-signal IP macros (PLL, POR, PVT sensors).

## License
This project is licensed under the MIT License.
