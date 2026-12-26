/* prime numbers below 2000 by trial division */
#include "util.h"
int main(void) {
    int n = 0; setStats(1);
    for (unsigned i = 2; i < 2000; i++) { int p = 1; for (unsigned d = 2; d * d <= i; d++) if (i % d == 0) { p = 0; break; } n += p; }
    setStats(0);
    return n != 303;
}
