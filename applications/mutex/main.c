#include "board.h"
#include "semphr.h"

static SemaphoreHandle_t lock;
static volatile unsigned count;

static void owner(void *arg) {
    configASSERT(xSemaphoreTake(lock, 0) == pdTRUE);
    count = 1;
    uart("Owner holds lock\n");
    // Deliberately sleep inside the critical resource to force contention.
    vTaskDelay(4);
    configASSERT(count == 1);
    count++;
    configASSERT(xSemaphoreGive(lock) == pdTRUE);
    for (;;) vTaskDelay(10);
}

static void waiter(void *arg) {
    vTaskDelay(2);
    configASSERT(xSemaphoreTake(lock, 0) == pdFALSE);
    uart("Waiter blocked\n");
    configASSERT(xSemaphoreTake(lock, 10) == pdTRUE);
    configASSERT(count == 2);
    count++;
    configASSERT(xSemaphoreGive(lock) == pdTRUE);
    uart("Waiter updated count to 3\n");
    finish();
}

void app_init(void) {
    lock = xSemaphoreCreateMutex();
    configASSERT(lock);
    spawn(waiter, "waiter", 2);
    spawn(owner, "owner", 1);
}
