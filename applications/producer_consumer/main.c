#include "board.h"
#include "queue.h"

static QueueHandle_t samples;

static void producer(void *arg) {
    for (unsigned n = 1; n <= 6; ++n) {
        unsigned sample = n * n;
        configASSERT(xQueueSend(samples, &sample, 10) == pdPASS);
    }
    // The consumer finishes the simulation after validating all six samples.
    for (;;) vTaskDelay(10);
}

static void consumer(void *arg) {
    for (unsigned n = 1; n <= 6; ++n) {
        unsigned value;
        configASSERT(xQueueReceive(samples, &value, 10) == pdPASS);
        configASSERT(value == n * n);
        uart("Sample verified\n");
    }
    configASSERT(uxQueueMessagesWaiting(samples) == 0);
    finish();
}

void app_init(void) {
    samples = xQueueCreate(2, sizeof(unsigned));
    configASSERT(samples);
    spawn(producer, "send", 2);
    spawn(consumer, "recv", 1);
}
