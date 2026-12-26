#pragma once
#include "FreeRTOS.h"
#include "task.h"

static inline void uart(const char *s) {
    while (*s) *(volatile unsigned *)0x10000000 = *s++;
}

static inline void gpio_write(unsigned value) {
    *(volatile unsigned *)0x10000008 = value;
}

static inline unsigned gpio_read(void) {
    return *(volatile unsigned *)0x10000008;
}

static inline _Noreturn void finish(void) {
    *(volatile unsigned *)0x10000004 = 1;
    for (;;) {}
}

static inline void spawn(TaskFunction_t body, const char *name, unsigned priority) {
    BaseType_t ok = xTaskCreate(body, name, 256, NULL, priority, NULL);
    configASSERT(ok == pdPASS);
}
