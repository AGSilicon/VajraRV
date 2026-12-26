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
