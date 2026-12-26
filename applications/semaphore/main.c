#include "board.h"
#include "semphr.h"

static SemaphoreHandle_t ready;
static volatile unsigned sample;

static void sensor(void *arg) {
    vTaskDelay(2);
    sample = 42;
    configASSERT(xSemaphoreGive(ready) == pdTRUE);
    for (;;) vTaskDelay(10);
}

static void reader(void *arg) {
    configASSERT(xSemaphoreTake(ready, 0) == pdFALSE);
    uart("Waiting for sensor\n");
    configASSERT(xSemaphoreTake(ready, 10) == pdTRUE);
    configASSERT(sample == 42);
    configASSERT(xSemaphoreTake(ready, 0) == pdFALSE);
    uart("Sample 42 received once\n");
    finish();
}

void app_init(void) {
    ready = xSemaphoreCreateBinary();
    configASSERT(ready);
    spawn(reader, "reader", 2);
    spawn(sensor, "sensor", 1);
}
