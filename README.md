![VajraRV · Five-stage RISC-V processor · SystemVerilog, FreeRTOS and Verilator](docs/vajrarv.svg)

[![RTL simulation](https://github.com/AGSilicon/VajraRV/actions/workflows/rtl.yml/badge.svg?branch=main)](https://github.com/AGSilicon/VajraRV/actions/workflows/rtl.yml)
[![ISA target](https://img.shields.io/badge/Target-RV32IM-087f77)](rtl/core.sv)
[![Kernel](https://img.shields.io/badge/FreeRTOS-V11.1.0-17668b)](applications/README.md)
[![License](https://img.shields.io/badge/License-Apache_2.0-475569)](LICENSE)

**VajraRV boots FreeRTOS on a five-stage SystemVerilog CPU.** Run seven C applications in Verilator, then follow a single instruction from a RAM read to register writeback.

[Quick start](#run-it) · [Applications](#choose-an-application) · [CPU design](HARDWARE.md) · [RTL](rtl/core.sv) · [Testbench](sim/tb.sv) · [Waveform walkthrough](#evidence-from-the-waveform)

## Can a task take over the CPU forever?

The [worker](applications/multitasking/main.c) increments a counter in an infinite loop. It never yields. Every two timer ticks, a higher-priority monitor wakes up and checks that the counter advanced. Follow the [return address in the waveform](#evidence-from-the-waveform) to see exactly when FreeRTOS switches tasks.

| Reference boot | Clock cycles | Instructions retired | Timer interrupts |
| :--- | ---: | ---: | ---: |
| `make boot` | **108,893** | **70,132** | **6** |

## Run it

Tested on Debian 13 with Verilator 5.032, GCC 14.2 and GNU binutils 2.44. The riscv64 toolchain also targets RV32 with the ILP32 ABI.

```sh
sudo apt-get update
sudo apt-get install -y git make g++ python3 verilator gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
git clone --recurse-submodules https://github.com/AGSilicon/VajraRV.git
cd VajraRV
make test
```

For an existing checkout, run `git submodule update --init` first. Use a recursive Git clone to include the kernel submodule. Use `make clean` after changing toolchains or kernel versions.

## Choose an application

```sh
make list
make run APP=producer_consumer
make run APP=custom_app TRACE=1
```

| Example | What you can observe |
| --- | --- |
| [`hello_world`](applications/hello_world/main.c) | Print from your first task |
| [`multitasking`](applications/multitasking/main.c) | Preempt a worker that never yields |
| [`producer_consumer`](applications/producer_consumer/main.c) | Pass six samples through two queue slots |
| [`semaphore`](applications/semaphore/main.c) | Wake a reader with a sensor event |
| [`mutex`](applications/mutex/main.c) | Watch two tasks contend for one lock |
| [`traffic_light`](applications/traffic_light/main.c) | Drive simulated GPIO on a schedule |
| [`custom_app`](applications/custom_app/main.c) | Write your own task and capture a waveform |

[Explore all seven examples and write your own](applications/README.md). Each run builds a separate firmware image for the same simulated CPU. The waveform walkthrough below uses the default `multitasking` image.

## Boot log

Run `make boot` to watch the monitor wake up three times.

```text
VajraRV | FreeRTOS V11.1.0
A: sleep
B: busy loop
A: resumed
A: sleep
A: resumed
A: sleep
A: resumed
PASS cycles=108893 retired=70132 timer_irqs=6
```

These counters describe the full boot through the exit store, including startup and scheduling. Different compiler versions can change the counts. The simulator checks the exit code and interrupt count, with a two-million-cycle watchdog.

| Command | What it exercises |
| --- | --- |
| `make isa` | Directed assembly checks for division, high products, forwarding, byte lanes, GPIO, ECALL and trap return |
| `make boot` | FreeRTOS V11.1.0 with the upstream GCC RISC-V port |
| `make trace` | Same boot with waveform capture in `build/core.vcd` |
| `make test` | Directed ISA test and all seven bundled applications |

## What runs where?

Start at the left with the C program. Follow the arrows to see how a character printed by a task reaches your terminal.

```mermaid
flowchart LR
    F["C tasks + startup assembly<br/>FreeRTOS kernel and port"] -->|GCC| E["os.elf"]
    E -->|objcopy| H["os.hex"]
    subgraph SIM["Verilator simulation · sim/tb.sv"]
        R["128 KiB RAM"] -->|insn| C["VajraRV<br/>rtl/core.sv"]
        C -->|pc| R
        C <-->|loads and stores| R
        T["64-bit timer"] -->|timer_irq| C
        C -->|compare writes| T
        C -->|store to 0x10000000| U["UART console"]
    end
    H -->|readmemh| R
    U --> STD["Terminal"]
```

For example, [the UART function](drivers/board.h#L5-L7) writes one character per store. [The testbench](sim/tb.sv#L43-L58) recognizes the address and prints the low byte. The same CPU executes both the task and the kernel.

## Follow a task switch

Why does the console print **B: busy loop** only once? [Worker B](applications/multitasking/main.c) prints before entering its loop. When it gets the CPU back, it continues inside that loop. The monitor checks the shared counter to confirm that B ran during each sleep.

```mermaid
sequenceDiagram
    participant A as Monitor A
    participant K as FreeRTOS trap handler
    participant B as Worker B
    participant T as Hardware timer
    A->>K: Block for two ticks and yield via ECALL
    K->>B: MRET starts B at 0x58
    B->>B: Load, increment and store work
    T->>K: Tick 1 interrupts B
    K->>B: A is still asleep, resume at 0x74
    B->>B: Keep counting
    T->>K: Tick 2 interrupts B
    K->>A: A is ready and has higher priority, resume at 0xB18
    A->>A: Check that work changed
```

### Evidence from the waveform

These samples come from the first sleep in the GCC 14.2 reference build. The left column is the testbench cycle counter, which advances every clock. One FreeRTOS tick spans 10,000 clocks. Addresses can move when the compiler changes.

| `tb.ticks` | Signal at the clock boundary | What happened |
| ---: | --- | --- |
| 48,883 | `xv && ecall`, `xp = 0xB14` | A yields inside the kernel delay path. |
| 49,033 | `xv && mret`, `epc = 0x58` | The port has loaded B’s initial context. |
| 58,508 | `irq_taken`, `pc = 0x74` | The CPU accepts the first timer interrupt. |
| 58,666 | `xv && mret`, `epc = 0x74` | B resumes at the load in its loop. |
| 68,507 | `irq_taken`, `pc = 0x74` | The second interrupt also catches B at the load. |
| 68,764 | `xv && mret`, `epc = 0xB18` | The return address now belongs to A, four bytes past its ECALL. |

**The key observation is the last row.** Hardware saved B’s PC on entry. The [FreeRTOS port](https://github.com/FreeRTOS/FreeRTOS-Kernel/blob/dbf70559b27d39c1fdb68dfb9a32140b6a6777a0/portable/GCC/RISC-V/portASM.S) restored A’s saved PC before returning. That change is how you can see the scheduler’s decision on the CPU pins and internal signals.

### Reproduce the observation

```sh
make trace
riscv64-unknown-elf-objdump -d build/os.elf > build/os.dis
gtkwave build/core.vcd
```

GTKWave is an optional viewer. Add `tb.ticks` in decimal and `tb.cpu.pc`, `xp`, `epc`, `cause` and `vector` in hexadecimal. Add `irq_taken`, `xv`, `ecall` and `mret` as bits. Find the second pulse of `irq_taken`. Step over the next rising clock edge to see `cause = 0x80000007` and the fetch PC at the trap vector. Move to the next valid MRET and look up its `epc` in `build/os.dis`.

## Scope and license

This educational M-mode design targets RV32IM with selected machine CSRs. It has directed tests, without full ISA certification or FPGA timing results. Linux support would require further work including privilege modes and address translation.

Original code uses [Apache-2.0](LICENSE). [FreeRTOS-Kernel](https://github.com/FreeRTOS/FreeRTOS-Kernel/tree/dbf70559b27d39c1fdb68dfb9a32140b6a6777a0) is pinned as a separate MIT-licensed submodule.
