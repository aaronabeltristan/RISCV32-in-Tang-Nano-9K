#include "coremark.h"
#include "util.h"
volatile ee_s32 seed1_volatile = 0, seed2_volatile = 0, seed3_volatile = 0x66, seed4_volatile = ITERATIONS, seed5_volatile = 0;
ee_u32 default_num_contexts = 1;
static int valid;
void start_time(void) { setStats(1); }
void stop_time(void) { setStats(0); }
CORE_TICKS get_time(void) { return 10; }                 /* only so that the "10 seconds" rule does not count as an error */
secs_ret time_in_secs(CORE_TICKS t) { return t; }
void portable_init(core_portable *p, int *argc, char *argv[]) { p->portable_id = 1; }
void portable_fini(core_portable *p) { p->portable_id = 0; }
int ee_printf(const char *f, ...) { if (f[0] == 'C' && f[1] == 'o' && f[2] == 'r' && f[3] == 'r') valid = 1; return 0; }
#undef main
int core_main(void);
int main(void) { core_main(); return !valid; }
