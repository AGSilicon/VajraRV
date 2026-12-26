#include "board.h"

static void blink(void *arg) {
    // Replace this loop with your own finite test.
    for (unsigned i = 0; i < 4; ++i) {
        unsigned bit = i & 1;
        gpio_write(bit);
        vTaskDelay(pdMS_TO_TICKS(2));
        configASSERT(gpio_read() == bit);
        uart(bit ? "LED on\n" : "LED off\n");
    }
    finish();
}

void app_init(void) {
    spawn(blink, "blink", 1);
}
