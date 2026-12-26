/* CRC-32 of 1024 bytes, bit by bit */
#include "util.h"
static uint8_t buf[1024];
int main(void) {
    for (int i = 0; i < 1024; i++) buf[i] = (uint8_t)(i * 7 + 3);
    setStats(1);
    uint32_t c = 0xFFFFFFFF;
    for (int i = 0; i < 1024; i++) { c ^= buf[i]; for (int k = 0; k < 8; k++) c = (c & 1) ? (c >> 1) ^ 0xEDB88320u : c >> 1; }
    setStats(0);
    return ~c != CRC;
}
