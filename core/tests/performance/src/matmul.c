/* 16 x 16 matrix multiply, 32-bit integers */
#include "util.h"
#define N 16
static int a[N][N], b[N][N], c[N][N];
int main(void) {
    for (int i = 0; i < N; i++) for (int j = 0; j < N; j++) { a[i][j] = i * 3 - j; b[i][j] = i + j * 5 - 9; }
    setStats(1);
    for (int i = 0; i < N; i++) for (int j = 0; j < N; j++) { int s = 0; for (int k = 0; k < N; k++) s += a[i][k] * b[k][j]; c[i][j] = s; }
    setStats(0);
    uint32_t h = 0; for (int i = 0; i < N; i++) for (int j = 0; j < N; j++) h = h * 31 + (uint32_t)c[i][j];
    return h != HASH;
}
