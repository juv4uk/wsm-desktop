/* SPDX-License-Identifier: LicenseRef-VOLNOSTI */
/*
 * Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
 * src/linker.ld.
 * Зміни: мінімальний linker script для K0; лишено ELF64 entry та базові
 * сегменти, збережено окрему секцію .bootloader-config.
 */
ENTRY(_start)

SECTIONS {
    . = 0x100000;

    .text : ALIGN(4K) {
        *(.text .text.*)
    }

    .rodata : ALIGN(4K) {
        *(.rodata .rodata.*)
    }

    .bootloader-config : ALIGN(1) {
        KEEP(*(.bootloader-config))
    }

    .data : ALIGN(4K) {
        *(.data .data.*)
    }

    .bss : ALIGN(4K) {
        *(COMMON)
        *(.bss .bss.*)
    }

    /DISCARD/ : {
        *(.comment)
        *(.note.*)
    }
}
