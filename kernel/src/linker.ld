/* Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/linker.ld; адаптовано для K0. */
ENTRY(_start)
SECTIONS {
  . = 0x100000;
  .text : ALIGN(4K) { *(.text .text.*) }
  .rodata : ALIGN(4K) { *(.rodata .rodata.*) }
  .bootloader-config : ALIGN(1) { KEEP(*(.bootloader-config)) }
  .data : ALIGN(4K) { *(.data .data.*) }
  .bss : ALIGN(4K) { *(COMMON) *(.bss .bss.*) }
  /DISCARD/ : { *(.comment) *(.note.*) }
}
