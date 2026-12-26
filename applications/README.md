# Run your first FreeRTOS application

Follow the [toolchain setup](../README.md#run-it) once. Run commands from the repository root. Start with `make run APP=hello_world`. Seeing **Hello from a FreeRTOS task!** means the scheduler started a task and that task wrote to the simulated console.

| APP | What to watch for |
| --- | --- |
| [hello_world](hello_world/main.c) | One task prints and finishes before the first timer tick. |
| [multitasking](multitasking/main.c) | A busy worker gets interrupted. The monitor wakes three times. |
| [producer_consumer](producer_consumer/main.c) | Six squares pass through a two-slot FIFO. The receiver checks their order and values. |
| [semaphore](semaphore/main.c) | A simulated sensor signals once. The reader checks the value and verifies that the token was consumed. |
| [mutex](mutex/main.c) | The waiter fails an immediate lock attempt, then gets the lock after the owner releases it. |
| [traffic_light](traffic_light/main.c) | Two red, green and amber sequences check GPIO readback and elapsed ticks. |
| [custom_app](custom_app/main.c) | A simulated LED changes state four times. Use this file as a starting point. |

## Why does a queue need only two slots?

Run `make run APP=producer_consumer`. The sender has higher priority. It can start filling the queue before the receiver gets any CPU time.

```mermaid
sequenceDiagram
    participant P as Producer
    participant Q as Queue of two
    participant C as Consumer
    P->>Q: Send 1 and 4
    P->>Q: Try to send 9
    Note over P: Blocked while full
    Q->>C: Receive 1 and free a slot
    Note over P: Ready again
    P->>Q: Send 9
    Q->>C: Receive 4, then 9 in order
```

The diagram focuses on the first three values. Each receive frees space for a later send. A wrong value or a ten-tick timeout fails the test. Try changing the capacity to one and running again. The six checks should still pass.

## Write a new application

```sh
cp -r applications/custom_app applications/my_blink
make list
make run APP=my_blink TRACE=1
```

Edit `applications/my_blink/main.c` and rerun the last command. For a first experiment change the delay from 2 to 5 milliseconds. Four delays should now span about 20 scheduler ticks. Look for writes to address `0x10000008` in `build/core.vcd`. Each traced run replaces that file.

```mermaid
flowchart TD
    R["Reset and clear BSS"] --> M["fw/main.c calls app_init"]
    M --> S["spawn creates tasks"]
    S --> K["Start FreeRTOS scheduler"]
    K --> T["Run highest priority ready task"]
    T -->|delay or wait| K2["Choose next ready task"]
    K2 --> T
    T -->|finish| OK["Simulator reports PASS"]
    T -->|failed assertion| ERR["Simulator exits with error"]
```

- Define `void app_init(void)` in the single application source file. Use [spawn](../drivers/board.h) to register tasks at priorities 1–3. Larger numbers run first. Each gets 256 stack words. The kernel heap is 16 KiB.
- Let `app_init` return. [Shared startup](../fw/main.c) starts the scheduler. The original multitasking benchmark keeps its own entry point and minimal kernel configuration to preserve the [reference trace](../README.md#evidence-from-the-waveform).
- Use `uart("text\n")` for strings and `gpio_write` / `gpio_read` for a simulated 32-bit register. Include `queue.h` or `semphr.h` for synchronization. The build is freestanding and has no hosted printf or physical devices.
- Check results with `configASSERT`. Call `finish()` once all checks succeed. A task must never return. A program that runs forever hits the two-million-cycle watchdog, roughly 200 ms including boot.
- Inspect `build/app-my_blink.elf` with `riscv64-unknown-elf-objdump -d`. The default benchmark uses `build/os.elf`. Add a new example to `EXAMPLES` in the [Makefile](../Makefile) to include it in `make test` and CI.
