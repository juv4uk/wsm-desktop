/* Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/linker.ld; адаптовано для K0. */
ENTRY(_start)
SECTIONS {
  /*
   * Keep the kernel image above the low-memory frames used by the UEFI
   * bootloader while it builds its page tables and GDT. The former 1 MiB
   * base let the kernel's large .bss (including the 16 MiB RTL heap) extend
   * through 0x1386000, where bootloader 0.11.17 attempted to identity-map
   * its GDT frame and stopped with PageAlreadyMapped.
   *
   * 32 MiB is within the minimum memory provided by our QEMU acceptance
   * machine (128 MiB) and leaves the bootloader's low allocations disjoint
   * from the complete ELF PT_LOAD ranges.
   */
  . = 0x02000000;
  .text : ALIGN(4K) { *(.text .text.*) }
  .rodata : ALIGN(4K) { *(.rodata .rodata.*) }
  .bootloader-config : ALIGN(1) { KEEP(*(.bootloader-config)) }
  .data : ALIGN(4K) { *(.data .data.*) }
  .bss : ALIGN(4K) { *(COMMON) *(.bss .bss.*) }
  /DISCARD/ : { *(.comment) *(.note.*) }
}
