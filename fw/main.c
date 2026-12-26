#include "FreeRTOS.h"
#include "task.h"
#include "string.h"

void *memset(void *dst, int c, size_t n) {
    unsigned char *p = dst;
    while (n--) *p++ = c;
    return dst;
}
void *memcpy(void *dst, const void *src, size_t n) {
    unsigned char *p = dst;
    const unsigned char *s = src;
    while (n--) *p++ = *s++;
    return dst;
}

static void uart(const char *s) {
    while (*s) *(volatile unsigned *)0x10000000 = *s++;
}

static volatile unsigned work;
static void worker(void *arg) {
    uart("B: busy loop\n");
    for (;;) work++;
}

static void monitor(void *arg) {
    for (int k = 0; k < 3; k++) {
        unsigned before = work;
        uart("A: sleep\n");
        vTaskDelay(2);
        configASSERT(work != before);
        uart("A: resumed\n");
    }
    *(volatile unsigned *)0x10000004 = 1;
    for (;;) {}
}

int main(void) {
    uart("VajraRV | FreeRTOS " tskKERNEL_VERSION_NUMBER "\n");
    BaseType_t a = xTaskCreate(monitor,"A",256,NULL,2,NULL);
    BaseType_t b = xTaskCreate(worker,"B",256,NULL,1,NULL);
    configASSERT(a == pdPASS && b == pdPASS);
    vTaskStartScheduler();
    configASSERT(0);
    return 1;
}
