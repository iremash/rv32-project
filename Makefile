MODULES = inverter

all: $(MODULES:%=run-%)

run-%: rtl/%.v tb/tb_%.v
	iverilog -o build/$*.vvp rtl/$*.v tb/tb_$*.v
	vvp build/$*.vvp

wave-%:
	gtkwave build/$*.vcd
