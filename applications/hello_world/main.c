#include "board.h"

static void hello(void *arg) {
    uart("Hello from a FreeRTOS task!\n");
    finish();
}

void app_init(void) {
    spawn(hello, "hello", 1);
}
