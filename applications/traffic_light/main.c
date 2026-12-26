#include "board.h"

static void phase(unsigned mask, const char *name, TickType_t duration) {
    gpio_write(mask);
    configASSERT(gpio_read() == mask);
    uart(name);
    TickType_t start = xTaskGetTickCount();
    vTaskDelay(duration);
    configASSERT(xTaskGetTickCount() - start >= duration);
}

static void controller(void *arg) {
    for (int i = 0; i < 2; i++) {
        phase(1, "Red\n", 4);
        phase(4, "Green\n", 3);
        phase(2, "Amber\n", 1);
    }
    gpio_write(1);
    finish();
}

void app_init(void) {
    spawn(controller, "lights", 1);
}
