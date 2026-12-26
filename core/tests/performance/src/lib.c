#include <stddef.h>
#include <stdint.h>
void *memcpy(void *d, const void *s, size_t n) {
    char *a = d; const char *b = s;
    if ((((uintptr_t)a | (uintptr_t)b) & 3) == 0) for (; n >= 4; n -= 4, a += 4, b += 4) *(uint32_t *)a = *(const uint32_t *)b;
    while (n--) *a++ = *b++;
    return d;
}
void *memset(void *d, int c, size_t n) { char *a = d; while (n--) *a++ = (char)c; return d; }
int strcmp(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *(const unsigned char *)a - *(const unsigned char *)b; }
char *strcpy(char *d, const char *s) { char *r = d; while ((*d++ = *s++)); return r; }
size_t strlen(const char *s) { size_t n = 0; while (s[n]) n++; return n; }
