# From reset to a preempted task

## Pipeline contract

```mermaid
flowchart LR
    IF[Fetch] --> ID[Decode buffer] --> EX[Execute] --> MEM[Memory] --> WB[Writeback]
    MEM -->|load or ALU result| EX
    WB -->|older result| EX
    EX -->|redirect and squash| IF
    MEM <--> Bus[RAM and MMIO]
    Timer[Timer compare] -->|MTIP| IF
```

The fetch PC starts at zero. ID holds a PC and instruction. Operand selection and decode logic sit on the EX path. Register zero always reads as zero. The youngest matching producer wins, with MEM ahead of WB. A combinational read port permits immediate load-use forwarding. Replacing it with synchronous block RAM requires a stall or a revised pipeline.

Taken branches and jumps discard two younger instructions. Timer requests stop new fetches while the buffered instructions finish. When both decode and execute are empty, the core saves the next fetch address in MEPC and redirects to MTVEC. Older memory and writeback operations complete in order. ECALL saves its own address instead. The kernel advances that saved PC before returning.

## Simulation bus

All addresses are byte addresses. RAM is little-endian with separate instruction and data reads. Stores use four byte enables. MMIO expects aligned word accesses.

| Address | Access | Behavior |
| --- | --- | --- |
| 0x00000000–0x0001FFFF | RWX | 128 KiB shared program and data RAM |
| 0x02000000 / 04 | R | MTIME low / high, one increment per simulated cycle |
| 0x02000008 / 0C | RW | MTIMECMP low / high, initially all ones |
| 0x10000000 | W | UART console, low byte goes to stdout |
| 0x10000004 | W | End test with 1 for success, anything else fails |
| 0x10000008 | RW | GPIO loopback register |

The linker may warn about an RWX segment because code and data share RAM. There is no memory protection. Unmapped data reads return zero and unmapped writes fail the simulation.

## Firmware path

1. The simulator loads the word-addressed hex image. [Startup](fw/start.S) sets SP at the top of RAM, clears BSS and installs the kernel trap handler. Link relaxation is disabled so startup needs no global pointer initialization.
2. [The application](fw/main.c) allocates two stacks from heap_4. The kernel uses its own interrupt stack. The configured 10 MHz clock and 1 kHz tick give 10,000 cycles per tick.
3. The upstream port programs the compare register and starts the highest-priority ready task. The monitor blocks through the kernel yield path. Each timer trap updates the tick count. A successful exit requires progress during every sleep.

## Boundaries

The core implements machine timer interrupts, direct trap entry, ECALL and MRET. Machine CSRs include mstatus, mie, mtvec, mscratch, mepc, mcause, timer pending and hart ID zero. CSR access permissions are incomplete. Unknown CSRs read zero and ignore writes. FENCE and WFI act as no-ops. Unsupported opcodes and misalignment can stop simulation instead of raising precise exceptions. The multiply and divide units are combinational. The simulation platform models console output without UART serial timing. Only the CPU is intended for synthesis.
