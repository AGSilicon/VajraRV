CROSS ?= riscv64-unknown-elf-
K = FreeRTOS-Kernel
P = $(K)/portable/GCC/RISC-V
FLAGS = -march=rv32im_zicsr -mabi=ilp32 -mno-relax -Os -ffreestanding -nostdlib -Tfw/link.ld
INC = -Ifw -I$(K)/include -I$(P) -I$(P)/chip_specific_extensions/RISCV_MTIME_CLINT_no_extensions
SRC = fw/start.S fw/main.c $(K)/tasks.c $(K)/list.c $(K)/portable/MemMang/heap_4.c $(P)/port.c $(P)/portASM.S
SIM = build/obj/Vtb
.PHONY: test boot isa trace clean
test: isa boot
boot: $(SIM) build/os.hex
	$(SIM) +image=build/os.hex +rtos
isa: $(SIM) build/isa.hex
	$(SIM) +image=build/isa.hex
trace: $(SIM) build/os.hex
	$(SIM) +image=build/os.hex +rtos +trace
build:
	mkdir -p build
$(SIM): rtl/core.sv sim/tb.sv | build
	verilator --binary --trace -j 4 --Mdir build/obj --top-module tb $^
build/os.elf: $(SRC) $(wildcard fw/*.h) fw/link.ld | build
	$(CROSS)gcc $(FLAGS) $(INC) $(SRC) -o $@
build/isa.elf: fw/isa.S fw/link.ld | build
	$(CROSS)gcc $(FLAGS) $< -o $@
build/%.hex: build/%.elf
	$(CROSS)objcopy -O verilog --verilog-data-width=4 $< $@
clean:
	rm -rf build
