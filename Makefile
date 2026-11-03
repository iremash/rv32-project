MODULES = inverter alu regfile immgen control

all: $(MODULES:%=run-%) run-cpu run-dmem test-cpu

run-%: rtl/%.v tb/tb_%.v
	mkdir -p build
	iverilog -o build/$*.vvp rtl/$*.v tb/tb_$*.v
	vvp build/$*.vvp

wave-%:
	gtkwave build/$*.vcd

CPU_RTL = $(addprefix rtl/,cpu.v imem.v dmem.v branch_compare.v control.v immgen.v regfile.v alu.v)

.PHONY: all run-cpu
run-cpu: $(CPU_RTL) tb/tb_cpu.v program.hex
	mkdir -p build
	iverilog -s tb_cpu -o build/cpu.vvp $(CPU_RTL) tb/tb_cpu.v
	vvp build/cpu.vvp

.PHONY: test-cpu
test-cpu: $(CPU_RTL) tb/tb_rv32i.v programs/rv32i.hex
	mkdir -p build
	iverilog -s tb_rv32i -o build/rv32i.vvp $(CPU_RTL) tb/tb_rv32i.v
	vvp build/rv32i.vvp
