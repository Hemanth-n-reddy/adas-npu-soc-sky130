RTL_NPU    = rtl/npu/adas_pe_mac.v rtl/npu/adas_systolic_array.v rtl/npu/adas_ppu.v rtl/npu/adas_npu_axi_lite.v
RTL_MEM    = rtl/mem/adas_ecc_secded.v rtl/mem/adas_pingpong_sram.v
RTL_SAFETY = rtl/safety/adas_safety_monitor.v
RTL_SOC    = rtl/soc/adas_soc_top.v
ALL_RTL    = $(RTL_NPU) $(RTL_MEM) $(RTL_SAFETY) $(RTL_SOC)

.PHONY: all test synth wave clean

all: test synth

test:
	@echo "=== Running All ADAS NPU SoC Unit & Full-Chip Tests ==="
	iverilog -g2012 -o sim/pe_sim rtl/npu/adas_pe_mac.v tb/tb_adas_pe_mac.v && vvp sim/pe_sim
	iverilog -g2012 -o sim/array_sim rtl/npu/adas_pe_mac.v rtl/npu/adas_systolic_array.v tb/tb_adas_systolic_array.v && vvp sim/array_sim
	iverilog -g2012 -o sim/ppu_sim rtl/npu/adas_ppu.v tb/tb_adas_ppu.v && vvp sim/ppu_sim
	iverilog -g2012 -o sim/axi_sim rtl/npu/adas_npu_axi_lite.v tb/tb_adas_npu_axi_lite.v && vvp sim/axi_sim
	iverilog -g2012 -o sim/ecc_sim rtl/mem/adas_ecc_secded.v tb/tb_adas_ecc_secded.v && vvp sim/ecc_sim
	iverilog -g2012 -o sim/sram_sim $(RTL_MEM) tb/tb_adas_pingpong_sram.v && vvp sim/sram_sim
	iverilog -g2012 -o sim/safety_sim $(RTL_SAFETY) tb/tb_adas_safety_monitor.v && vvp sim/safety_sim
	iverilog -g2012 -o sim/soc_sim $(ALL_RTL) tb/tb_adas_soc_top.v && vvp sim/soc_sim
	@echo "=== ALL 8 VERIFICATION SUITES PASSED ==="

synth:
	yosys synth/synth.ys | tee synth/synth_report.txt

wave:
	gtkwave sim/adas_soc_top.vcd &

clean:
	rm -f sim/*_sim sim/*.vcd synth/adas_soc_netlist.v synth/synth_report.txt
