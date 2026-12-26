# VajraRV

**A five-stage RISC-V processor that boots FreeRTOS in RTL simulation.**

[Core](rtl/core.sv) · [Simulation platform](sim/tb.sv) · [Firmware](fw/main.c) · [Hardware guide](HARDWARE.md) · [CI](.github/workflows/rtl.yml)

VajraRV runs a compiled RV32 firmware image on a SystemVerilog pipeline. The demo asks a concrete question. Can the kernel regain control from a task that never yields?

Task A sleeps for two ticks. Task B counts continuously without calling the kernel. A machine timer interrupt brings the scheduler back, and A checks that B made progress. The test repeats three times before reporting success.

## Run it

Tested on Debian 13 with Verilator 5.032, GCC 14.2 and GNU binutils 2.44. The riscv64 toolchain also targets RV32 with the ILP32 ABI.

```sh
sudo apt-get update
sudo apt-get install -y git make g++ python3 verilator gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
git clone --recurse-submodules https://github.com/AGSilicon/VajraRV.git
cd VajraRV
make test
```

For an existing checkout, run `git submodule update --init` first. The standalone source archive already includes the kernel. Use `make clean` after changing toolchains or kernel versions.

## What to expect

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
| `make test` | Both directed tests and kernel boot |

## Follow a task switch

```mermaid
sequenceDiagram
    participant A as Monitor (priority 2)
    participant K as FreeRTOS
    participant B as Worker (priority 1)
    A->>K: vTaskDelay(2)
    K->>B: Restore worker registers
    B->>B: Increment work
    B-->>K: Timer trap on each tick
    K->>A: Restore monitor when due
    A->>A: Check work advanced
```

Open the trace with GTKWave and search for the first rising edge of `irq_taken`. Compare `epc` with the interrupted fetch PC, follow the redirect to `vector`, then inspect the return through MRET. Match addresses to symbols with `riscv64-unknown-elf-objdump -d build/os.elf`.

## Scope and license

This educational M-mode design targets RV32IM with selected machine CSRs. It has directed tests, without full ISA certification or FPGA timing results. Linux support would require further work including privilege modes and address translation.

Original code uses [Apache-2.0](LICENSE). [FreeRTOS-Kernel](https://github.com/FreeRTOS/FreeRTOS-Kernel/tree/dbf70559b27d39c1fdb68dfb9a32140b6a6777a0) is pinned as a separate MIT-licensed submodule.
