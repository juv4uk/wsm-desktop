/* Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/linker.ld; адаптовано для K0. */
ENTRY(_start)
SECTIONS {
  /*
   * Keep the kernel in the canonical higher half. The bootloader maps the
   * kernel ELF segments at their linked virtual addresses, but allocates
   * their backing frames from usable physical memory. Its GDT is separately
   * identity-mapped at the physical address of a newly allocated frame.
   *
   * With a low linked VMA, the growing .bss virtual range can cover that
   * low identity address. The GDT mapping then fails with PageAlreadyMapped,
   * even though its physical frame was freshly allocated. Moving only the
   * image to another low address merely moves the collision (as confirmed
   * by the 32 MiB QEMU run).
   *
   * The higher-half VMA keeps kernel mappings disjoint from low identity
   * mappings while preserving the loader's required executable ELF format.
   */
  . = 0xffffffff80000000;
  .text : ALIGN(4K) { *(.text .text.*) }
  .rodata : ALIGN(4K) { *(.rodata .rodata.*) }
  .bootloader-config : ALIGN(1) { KEEP(*(.bootloader-config)) }
  .data : ALIGN(4K) { *(.data .data.*) }
  .bss : ALIGN(4K) { *(COMMON) *(.bss .bss.*) }
  /DISCARD/ : { *(.comment) *(.note.*) }
}
