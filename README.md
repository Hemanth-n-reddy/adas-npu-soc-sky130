# SAE L2 ADAS NPU ASIC SoC (Verilog / OpenLane SKY130)

Synthesizable SAE Level 2 ADAS Perception NPU SoC in Verilog HDL.

## Subsystems
- Compute Core: 8x8 Weight-Stationary INT8 Systolic Array, INT32 accumulation (adas_pe_mac.v, adas_systolic_array.v)
- Post-Processing Unit: Hardware ReLU, shift requantization, INT8 clamping (adas_ppu.v)
- Host Interface: AXI4-Lite 32-bit CSR slave, FSM sequencer, IRQ (adas_npu_axi_lite.v)
- Memory & ECC: Double-buffered Scratchpad SRAM with Hamming(39,32) SECDED ECC (adas_ecc_secded.v, adas_pingpong_sram.v)
- Functional Safety: ISO 26262 ASIL-B Watchdog Timer & ECC fault aggregator (adas_safety_monitor.v)
- Top-Level SoC: adas_soc_top.v

## Commands
- Run all 8 testbenches: make test
- Run Yosys synthesis:   make synth
- View waveforms:        make wave
