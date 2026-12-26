#pragma once
#define configUSE_PREEMPTION 1
#define configUSE_IDLE_HOOK 0
#define configUSE_TICK_HOOK 0
#define configCPU_CLOCK_HZ 10000000
#define configTICK_RATE_HZ 1000
#define configMAX_PRIORITIES 4
#define configMINIMAL_STACK_SIZE 256
#define configTOTAL_HEAP_SIZE 16384
#define configUSE_16_BIT_TICKS 0
#define configISR_STACK_SIZE_WORDS 512
#define configMTIME_BASE_ADDRESS 0x02000000
#define configMTIMECMP_BASE_ADDRESS 0x02000008
#define INCLUDE_vTaskDelay 1
#define configASSERT(x) do { if (!(x)) *(volatile unsigned *)0x10000004 = 2; } while (0)
#define configUSE_PORT_OPTIMISED_TASK_SELECTION 0
#ifdef VAJRA_SYNC
#define configUSE_MUTEXES 1
#endif
