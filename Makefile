MODULES = inverter alu regfile immgen control

all: $(MODULES:%=run-%) run-dmem

run-%: rtl/%.v tb/tb_%.v
	mkdir -p build
	iverilog -o build/$*.vvp rtl/$*.v tb/tb_$*.v
	vvp build/$*.vvp

wave-%:
	gtkwave build/$*.vcd

