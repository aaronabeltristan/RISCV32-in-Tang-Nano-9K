#!/bin/bash
# Builds the programs. Needs clang, lld, llvm-objcopy and python3 (used: clang 18), and:
#   git clone https://github.com/riscv-software-src/riscv-tests   (commit 61d7d48)
#   git clone https://github.com/eembc/coremark                   (commit 96a71e4)
# Usage, from this folder:
#   ./build.sh <riscv-tests> <coremark> <output folder> [more compiler flags]
#   ./build.sh ~/riscv-tests ~/coremark ../hex
#   ./build.sh ~/riscv-tests ~/coremark /tmp/tuned -mtune=sifive-7-series
set -e
RB=$1/benchmarks; CM=$2; OUT=$3; shift 3
TMP=$(mktemp -d); mkdir -p "$OUT" "$TMP/dhrystone"
CF="--target=riscv32 -march=rv32im -mabi=ilp32 -O2 $* -ffreestanding -fno-pic -nostdlib -fuse-ld=lld -Wno-everything -I inc"

# Dhrystone reads the cycle counter; this core has none
cp "$RB"/dhrystone/dhrystone.c "$RB"/dhrystone/dhrystone_main.c "$TMP/dhrystone"
sed -e 's/Begin_Time = read_csr(mcycle)/Begin_Time = 0/' -e 's/End_Time = read_csr(mcycle)/End_Time = 100000000/' \
    "$RB"/dhrystone/dhrystone.h > "$TMP/dhrystone/dhrystone.h"

clang $CF -fno-builtin -c lib.c -o "$TMP/lib.o"
make_hex() {
    name=$1; shift
    clang $CF -T link.ld start.S "$@" "$TMP/lib.o" -o "$TMP/$name.elf"
    llvm-objcopy -O binary "$TMP/$name.elf" "$TMP/$name.bin"
    python3 -c '
import sys
b = open(sys.argv[1], "rb").read(); b += b"\0" * (-len(b) % 4)
open(sys.argv[2], "w", newline="\n").write("".join("%08x\n" % int.from_bytes(b[i:i+4], "little") for i in range(0, len(b), 4)))' \
        "$TMP/$name.bin" "$OUT/$name.hex"
}
make_hex crc32  crc32.c  -DCRC=0x5d3de8edu
make_hex matmul matmul.c -DHASH=0xf0729800u
make_hex primes primes.c
for b in median multiply vvadd; do make_hex $b -I "$RB/$b" "$RB/$b"/$b*.c; done
make_hex qsort  "$RB/qsort/qsort_main.c"
make_hex rsort  "$RB/rsort/rsort.c"
make_hex towers "$RB/towers/towers_main.c"
make_hex dhrystone -DNUMBER_OF_RUNS=300 -Dbool=int -I "$TMP/dhrystone" "$TMP/dhrystone/dhrystone.c" "$TMP/dhrystone/dhrystone_main.c"
make_hex coremark -DITERATIONS=2 -DPERFORMANCE_RUN=1 '-DFLAGS_STR=""' -Dmain=core_main -I coremark -I "$CM" \
    "$CM"/core_list_join.c "$CM"/core_main.c "$CM"/core_matrix.c "$CM"/core_state.c "$CM"/core_util.c coremark/core_portme.c
