/* Linker script for rv32i_core (Harvard):
   code   at 0x0000_0000 -> instruction memory (1K words, PC[11:2])
   data   at 0x0001_0000 -> data memory        (256 words, addr[9:2]) */
OUTPUT_ARCH( "riscv" )
ENTRY(_start)
SECTIONS
{
  . = 0x00000000;
  .text.init : { *(.text.init) }
  .text      : { *(.text) }
  . = 0x00010000;
  .data      : { *(.data) }
  .tohost    : { *(.tohost) }
  .bss       : { *(.bss) }
  _end = .;
}
