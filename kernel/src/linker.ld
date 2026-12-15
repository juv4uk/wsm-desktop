/* SPDX-License-Identifier: LicenseRef-VOLNOSTI */
/*
 * Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
 * src/linker.ld (blob 5d148dc10224b5045bd9f16f66fc40c71929b4d9).
 * Зміни: мінімальний script для окремого kernel/; адреса 1 MiB.
 */
ENTRY(_start)

SECTIONS {
    . = 0x100000;
    .text : ALIGN(4K) { *(.text .text.*) }
    .rodata : ALIGN(4K) { *(.rodata .rodata.*) }
    .data : ALIGN(4K) { *(.data .data.*) }
    .bss : ALIGN(4K) { *(COMMON) *(.bss .bss.*) }
    /DISCARD/ : { *(.comment) *(.note.*) }
}
