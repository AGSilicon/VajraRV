CROSS ?= riscv64-unknown-elf-
K = FreeRTOS-Kernel
P = $(K)/portable/GCC/RISC-V
FLAGS = -march=rv32im_zicsr -mabi=ilp32 -mno-relax -Os -ffreestanding -nostdlib -Tfw/link.ld
INC = -Ifw -Idrivers -I$(K)/include -I$(P) -I$(P)/chip_specific_extensions/RISCV_MTIME_CLINT_no_extensions
START = fw/start.S fw/runtime.c
SRC = $(K)/tasks.c $(K)/list.c $(K)/portable/MemMang/heap_4.c $(P)/port.c $(P)/portASM.S
SIM = build/obj/Vtb
.PHONY: test boot isa trace clean
test: isa boot check-apps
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
build/os.elf: $(START) applications/multitasking/main.c drivers/board.h Makefile $(SRC) $(wildcard fw/*.h) fw/link.ld | build
	$(CROSS)gcc $(FLAGS) $(INC) fw/start.S applications/multitasking/main.c fw/runtime.c $(SRC) -o $@
build/isa.elf: fw/isa.S fw/link.ld | build
	$(CROSS)gcc $(FLAGS) $< -o $@
build/%.hex: build/%.elf
	$(CROSS)objcopy -O verilog --verilog-data-width=4 $< $@
clean:
	rm -rf build

APP ?= multitasking
APPS := $(sort $(patsubst applications/%/main.c,%,$(wildcard applications/*/main.c)))
EXAMPLES := hello_world producer_consumer semaphore mutex traffic_light custom_app
.PHONY: run list check-apps
list:
	@printf '%s\n' $(APPS)

ifneq ($(filter run,$(MAKECMDGOALS)),)
ifneq ($(words $(APP)),1)
$(error Choose one APP from $(APPS))
endif
ifeq ($(filter $(APPS),$(APP)),)
$(error Unknown APP. Choose from $(APPS))
endif
endif

ifeq ($(APP),multitasking)
IMAGE = build/os.hex
else
IMAGE = build/app-$(APP).hex
endif
run: $(SIM) $(IMAGE)
	$(SIM) +image=$(IMAGE) $(if $(filter multitasking,$(APP)),+rtos) $(if $(filter 1,$(TRACE)),+trace)

.PRECIOUS: build/app-%.elf
build/app-%.elf: applications/%/main.c fw/main.c $(START) $(SRC) $(K)/queue.c $(wildcard fw/*.h drivers/*.h) Makefile fw/link.ld | build
	$(CROSS)gcc $(FLAGS) $(INC) -DVAJRA_SYNC $(START) $(SRC) $(K)/queue.c fw/main.c $< -o $@

check-apps: $(SIM)
	@set -e; for app in $(EXAMPLES); do $(MAKE) run APP=$$app; done
