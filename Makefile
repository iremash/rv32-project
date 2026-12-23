MODULES = inverter alu regfile immgen control

all: $(MODULES:%=run-%) run-cpu run-dmem test-cpu

run-%: src/rtl/%.v src/tb/tb_%.v
	mkdir -p build
	iverilog -o build/$*.vvp src/rtl/$*.v src/tb/tb_$*.v
	vvp build/$*.vvp

wave-%:
	gtkwave build/$*.vcd

CPU_RTL = $(addprefix src/rtl/,cpu.v imem.v dmem.v branch_compare.v control.v immgen.v regfile.v alu.v machine_csr.v)

.PHONY: all run-cpu
run-cpu: $(CPU_RTL) src/tb/tb_cpu.v src/program.hex
	mkdir -p build
	iverilog -s tb_cpu -o build/cpu.vvp $(CPU_RTL) src/tb/tb_cpu.v
	vvp build/cpu.vvp

.PHONY: test-cpu
test-cpu: $(CPU_RTL) src/tb/tb_rv32i.v src/programs/rv32i.hex
	mkdir -p build
	iverilog -s tb_rv32i -o build/rv32i.vvp $(CPU_RTL) src/tb/tb_rv32i.v
	vvp build/rv32i.vvp

.PHONY: assembler test-assembler
assembler: build/rv32as

build/rv32as: src/assembler/rv32as.c
	mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra -pedantic $(LDFLAGS) -o $@ $< $(LDLIBS)

build/assembler-program.hex: src/asm/smoke.s build/rv32as
	build/rv32as $< $@

build/assembler-reference.hex: src/program.hex
	mkdir -p build
	awk '/^@ff$$/ { while (address < 255) { print "00000000"; ++address } next } { print; ++address }' $< > $@

test-assembler: build/assembler-program.hex build/assembler-reference.hex
	cmp build/assembler-reference.hex build/assembler-program.hex
	build/rv32as src/assembler/tests/pseudo.s build/assembler-pseudo.hex
	cmp src/assembler/tests/pseudo.hex build/assembler-pseudo.hex
	iverilog -s tb_cpu -Ptb_cpu.PROGRAM='"build/assembler-program.hex"' -o build/assembler-cpu.vvp $(CPU_RTL) src/tb/tb_cpu.v
	vvp build/assembler-cpu.vvp

MMIO_RTL = $(addprefix src/rtl/,soc.v uart_tx.v uart_rx.v timer_ms.v pwm.v debounce_button.v pdm_cic.v)

.PHONY: test-mmio
build/mmio.hex: src/asm/mmio.s build/rv32as
	build/rv32as $< $@

test-mmio: build/mmio.hex $(CPU_RTL) $(MMIO_RTL) src/tb/tb_mmio.v
	iverilog -s tb_mmio -o build/mmio.vvp $(CPU_RTL) $(MMIO_RTL) src/tb/tb_mmio.v
	vvp build/mmio.vvp

YOSYS ?= yosys
NEXTPNR ?= nextpnr-himbaechel
GOWIN_PACK ?= gowin_pack
OPENFPGALOADER ?= openFPGALoader

FPGA_RTL = $(CPU_RTL) $(MMIO_RTL) src/rtl/top.v
FPGA_DEVICE = GW1NR-LV9QN88PC6/I5
FPGA_FAMILY = GW1N-9C

.DELETE_ON_ERROR:
.PHONY: fpga program-fpga
fpga: build/top.fs

build/board.hex: src/asm/board.s build/rv32as
	build/rv32as $< $@

build/top.json: $(FPGA_RTL) build/board.hex
	$(YOSYS) -Q -q -l build/synth.log -p 'read_verilog $(FPGA_RTL); synth_gowin -top top -json $@'

build/pnr.json: build/top.json src/tangnano9k.cst
	$(NEXTPNR) --json $< --write $@ --device $(FPGA_DEVICE) --vopt family=$(FPGA_FAMILY) --vopt cst=src/tangnano9k.cst --freq 27 --log build/pnr.log

build/top.fs: build/pnr.json
	$(GOWIN_PACK) -d $(FPGA_FAMILY) -o $@ $<

program-fpga: build/top.fs
	$(OPENFPGALOADER) -b tangnano9k $<

.PHONY: test-board
test-board: $(FPGA_RTL) build/board.hex src/tb/tb_top.v src/tb/tb_rv32i.v src/programs/rv32i.hex
	iverilog -s tb_top -o build/board-test.vvp $(FPGA_RTL) src/tb/tb_top.v
	vvp build/board-test.vvp
	iverilog -s tb_rv32i -Ptb_rv32i.SYNC_DMEM=1 -o build/board-rv32i.vvp $(CPU_RTL) src/tb/tb_rv32i.v
	vvp build/board-rv32i.vvp

.PHONY: programs fpga-alarm test-mic
programs: $(addprefix build/,blink.hex hello.hex sunrise.hex alarm.hex)

build/blink.hex build/hello.hex: build/%.hex: src/asm/%.s build/rv32as
	build/rv32as $< $@

build/sunrise.hex: src/asm/sunrise.s src/asm/gamma.s build/rv32as
	cat src/asm/sunrise.s src/asm/gamma.s > build/sunrise.s
	printf '\n.org 0x3fc\nnop\n' >> build/sunrise.s
	build/rv32as build/sunrise.s $@

build/alarm.hex: src/asm/alarm.s src/asm/gamma.s build/rv32as
	cat src/asm/alarm.s src/asm/gamma.s > build/alarm.s
	printf '\n.org 0x7fc\nnop\n' >> build/alarm.s
	build/rv32as build/alarm.s $@

fpga-alarm: build/alarm.fs

build/alarm-top.json: $(FPGA_RTL) build/alarm.hex
	$(YOSYS) -Q -q -l build/alarm-synth.log -p 'read_verilog $(FPGA_RTL); chparam -set PROGRAM "build/alarm.hex" -set PROGRAM_ADDR_BITS 9 -set MIC_ENABLE 1 top; synth_gowin -top top -json $@'

build/alarm-pnr.json: build/alarm-top.json src/tangnano9k.cst
	$(NEXTPNR) --json $< --write $@ --device $(FPGA_DEVICE) --vopt family=$(FPGA_FAMILY) --vopt cst=src/tangnano9k.cst --freq 27 --log build/alarm-pnr.log

build/alarm.fs: build/alarm-pnr.json
	$(GOWIN_PACK) -d $(FPGA_FAMILY) -o $@ $<

build/pdm-stimulus.bin:
	mkdir -p build
	awk 'BEGIN { for (i = 0; i < 1024; ++i) print (i < 384 ? i % 2 : i < 640) + 0 }' > $@

test-mic: build/pdm-stimulus.bin src/rtl/pdm_cic.v src/tb/tb_pdm_cic.v
	iverilog -s tb_pdm_cic -o build/pdm-test.vvp src/rtl/pdm_cic.v src/tb/tb_pdm_cic.v
	vvp build/pdm-test.vvp

.PHONY: test-alarm
test-alarm: $(CPU_RTL) $(MMIO_RTL) build/alarm.hex src/tb/tb_alarm.v
	iverilog -s tb_alarm -o build/alarm-test.vvp $(CPU_RTL) $(MMIO_RTL) src/tb/tb_alarm.v
	vvp build/alarm-test.vvp

.PHONY: host-tool
host-tool: build/sunrise-log

build/sunrise-log: src/host/sunrise_log.c
	mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra -pedantic $(LDFLAGS) -o $@ $< $(LDLIBS)

.PHONY: test-irq
build/irq.hex: src/asm/irq.s build/rv32as
	build/rv32as $< $@

test-irq: $(CPU_RTL) build/irq.hex src/tb/tb_irq.v
	iverilog -s tb_irq -o build/irq-test.vvp $(CPU_RTL) src/tb/tb_irq.v
	vvp build/irq-test.vvp

.PHONY: test-programs
test-programs: programs $(CPU_RTL) $(MMIO_RTL) src/tb/tb_programs.v
	iverilog -s tb_programs -o build/programs-test.vvp $(CPU_RTL) $(MMIO_RTL) src/tb/tb_programs.v
	vvp build/programs-test.vvp
