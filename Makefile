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

YOSYS ?= yosys
NEXTPNR ?= nextpnr-himbaechel
GOWIN_PACK ?= gowin_pack
OPENFPGALOADER ?= openFPGALoader

FPGA_RTL = $(CPU_RTL) $(MMIO_RTL) rtl/top.v
FPGA_DEVICE = GW1NR-LV9QN88PC6/I5
FPGA_FAMILY = GW1N-9C

.DELETE_ON_ERROR:
.PHONY: fpga program-fpga
fpga: build/top.fs

build/board.hex: asm/board.s build/rv32as
	build/rv32as $< $@

build/top.json: $(FPGA_RTL) build/board.hex
	$(YOSYS) -Q -q -l build/synth.log -p 'read_verilog $(FPGA_RTL); synth_gowin -top top -json $@'

build/pnr.json: build/top.json tangnano9k.cst
	$(NEXTPNR) --json $< --write $@ --device $(FPGA_DEVICE) --vopt family=$(FPGA_FAMILY) --vopt cst=tangnano9k.cst --freq 27 --log build/pnr.log

build/top.fs: build/pnr.json
	$(GOWIN_PACK) -d $(FPGA_FAMILY) -o $@ $<

program-fpga: build/top.fs
	$(OPENFPGALOADER) -b tangnano9k $<

.PHONY: test-board
test-board: $(FPGA_RTL) build/board.hex tb/tb_top.v tb/tb_rv32i.v programs/rv32i.hex
	iverilog -s tb_top -o build/board-test.vvp $(FPGA_RTL) tb/tb_top.v
	vvp build/board-test.vvp
	iverilog -s tb_rv32i -Ptb_rv32i.SYNC_DMEM=1 -o build/board-rv32i.vvp $(CPU_RTL) tb/tb_rv32i.v
	vvp build/board-rv32i.vvp
