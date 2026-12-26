/* code and data in one 128 KB memory, only for simulation */
OUTPUT_ARCH("riscv")
ENTRY(_start)
SECTIONS
{
  . = 0;
  .text : { *(.text.start) *(.text*) }
  .data : { *(.rodata*) *(.srodata*) *(.data*) *(.sdata*) }
  .bss  : { *(.bss*) *(.sbss*) *(COMMON) }
  __stack = 0x20000;
}
