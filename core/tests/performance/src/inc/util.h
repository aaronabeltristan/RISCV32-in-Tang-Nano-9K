#ifndef UTIL_H
#define UTIL_H
#include <stdint.h>
/* markers for the testbench: they write x0, so they do nothing */
static inline void setStats(int on) { if (on) __asm__ volatile("ori x0, x0, 1" ::: "memory"); else __asm__ volatile("ori x0, x0, 2" ::: "memory"); }
static int verify(int n, const volatile int *t, const int *v) { for (int i = 0; i < n; i++) if (t[i] != v[i]) return i + 1; return 0; }
#define static_assert(c) _Static_assert(c, "")
#define printArray(a, b, c)
#endif
