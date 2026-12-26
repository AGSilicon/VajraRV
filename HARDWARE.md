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

## One load, five stages

Read [the assembly test](fw/isa.S) alongside [the datapath](rtl/core.sv#L23-L44). The test sets `s1 = 0x18000` and `a0 = -17`. Four instructions prepare and read a single word.

| PC | Instruction | Bytes at increasing addresses from 0x18000 | Effect |
| --- | --- | --- | --- |
| 0x5C | `sw zero, 0(s1)` | 00 00 00 00 | Clear all four lanes. |
| 0x60 | `sb a0, 1(s1)` | 00 EF 00 00 | Write the low byte with mask 0010. |
| 0x64 | `sh a0, 2(s1)` | 00 EF EF FF | Write the low halfword with mask 1100. |
| 0x68 | `lh t0, 2(s1)` | 00 EF EF FF | Read 0xFFEF and sign-extend it to 0xFFFFFFEF. |

Follow the last instruction across five consecutive cycles. Each row describes the signal values during that stage.

| Stage | Signals | What to look for |
| --- | --- | --- |
| Fetch | `pc`, `insn` | RAM returns instruction 0x00249283 at 0x68. |
| Decode buffer | `dv`, `dpc`, `di` | The core holds the instruction and its address together. |
| Execute | `xv`, `xp`, `i`, `value` | Adding 2 to s1 gives 0x18002. |
| Memory | `mv`, `ma`, `mf`, `result` | The core shifts 0xFFEFEF00 right by 16 bits and extends the sign. |
| Writeback | `wv`, `wr`, `wd` | The next rising edge writes 0xFFFFFFEF to x5 (t0). |

### Why the next branch works

At 0x6C, `bne t0, a0, fail` needs t0 **one cycle before writeback**. During its execute stage, the load is in memory. The [operand function](rtl/core.sv#L36-L41) selects the load result directly. Both operands equal −17, so execution continues at 0x70.

```mermaid
flowchart TD
    R{"Source is x0?"} -->|Yes| Z["Return zero"]
    R -->|No| M{"Valid MEM destination matches?"}
    M -->|Yes| L["Use result · load at 0x68"]
    M -->|No| W{"Valid WB destination matches?"}
    W -->|Yes| D["Use wd"]
    W -->|No| F["Read register file"]
```

To see this example in GTKWave, run the following from the repository root. The simulator writes the same trace filename for both demos, so keep the assembly trace separately.

```sh
make isa
(cd build && mkdir -p build && obj/Vtb +image=isa.hex +trace && mv build/core.vcd isa.vcd)
gtkwave build/isa.vcd
```

Find `xv = 1` with `xp = 0x6C`. At that point `mr = 5`, `result = a = b = 0xFFFFFFEF` and `jump = 0`. If the branch takes the failure path, check the byte enables on the two preceding stores before debugging the comparator.

## How a timer interrupt reaches the kernel

```mermaid
flowchart TD
    T["MTIME reaches MTIMECMP"] --> E{"Global MIE and timer MTIE enabled?"}
    E -->|No| N["Continue execution while masked"]
    E -->|Yes| P["Stop admitting new instructions"]
    P --> D{"Decode and execute empty?"}
    D -->|No| A["Advance in-flight work and honor redirects"]
    A --> D
    D -->|Yes| I["irq_taken · save next PC in MEPC"]
    I --> V["Set MCAUSE to 0x80000007 and fetch from MTVEC"]
    V --> K["Port saves registers and advances timer compare"]
    K --> S["Kernel updates tick and selects a ready task"]
    S --> B["Restore context and MEPC, then execute MRET"]
```

[Interrupt gating](rtl/core.sv#L16-L17) checks the timer level each cycle. If the request disappears during the drain, normal fetch can resume. [Trap entry](rtl/core.sv#L185-L211) copies the previous interrupt enable into MPIE and clears MIE. MRET restores it. The [recorded task switch](README.md#evidence-from-the-waveform) shows how the return PC changes.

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
2. [The application](applications/multitasking/main.c) allocates two stacks from heap_4. The kernel uses its own interrupt stack. The configured 10 MHz clock and 1 kHz tick give 10,000 cycles per tick.
3. The upstream port programs the compare register and starts the highest-priority ready task. The monitor blocks through the kernel yield path. Each timer trap updates the tick count. A successful exit requires progress during every sleep.

## Boundaries

The core implements machine timer interrupts, direct trap entry, ECALL and MRET. Machine CSRs include mstatus, mie, mtvec, mscratch, mepc, mcause, timer pending and hart ID zero. CSR access permissions are incomplete. Unknown CSRs read zero and ignore writes. FENCE and WFI act as no-ops. Unsupported opcodes and misalignment can stop simulation instead of raising precise exceptions. The multiply and divide units are combinational. The simulation platform models console output without UART serial timing. Only the CPU is intended for synthesis.
