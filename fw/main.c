#include "board.h"

extern void app_init(void);

int main(void) {
    uart("VajraRV | FreeRTOS " tskKERNEL_VERSION_NUMBER "\n");
    app_init();
    vTaskStartScheduler();
    configASSERT(0);
    return 1;
}
