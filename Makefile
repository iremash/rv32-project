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

.PHONY: assembler test-assembler
assembler: build/rv32as

build/rv32as: assembler/rv32as.c
	mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra -pedantic $(LDFLAGS) -o $@ $< $(LDLIBS)

build/assembler-program.hex: asm/smoke.s build/rv32as
	build/rv32as $< $@

build/assembler-reference.hex: program.hex
	mkdir -p build
	awk '/^@ff$$/ { while (address < 255) { print "00000000"; ++address } next } { print; ++address }' $< > $@

test-assembler: build/assembler-program.hex build/assembler-reference.hex
	cmp build/assembler-reference.hex build/assembler-program.hex
	build/rv32as assembler/tests/pseudo.s build/assembler-pseudo.hex
	cmp assembler/tests/pseudo.hex build/assembler-pseudo.hex
	iverilog -s tb_cpu -Ptb_cpu.PROGRAM='"build/assembler-program.hex"' -o build/assembler-cpu.vvp $(CPU_RTL) tb/tb_cpu.v
	vvp build/assembler-cpu.vvp

MMIO_RTL = $(addprefix rtl/,soc.v uart_tx.v uart_rx.v timer_ms.v pwm.v debounce_button.v)

.PHONY: test-mmio
build/mmio.hex: asm/mmio.s build/rv32as
	build/rv32as $< $@

test-mmio: build/mmio.hex $(CPU_RTL) $(MMIO_RTL) tb/tb_mmio.v
	iverilog -s tb_mmio -o build/mmio.vvp $(CPU_RTL) $(MMIO_RTL) tb/tb_mmio.v
	vvp build/mmio.vvp
