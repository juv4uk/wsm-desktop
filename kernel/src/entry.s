# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Походження ABI: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
# docs/TARGET-BOOT-HANDOFF-ABI.md та src/entry.s. Новий мінімальний вхід;
# не копія повного Lisp runtime.

.section .bss
.balign 16
kernel_stack_bottom:
    .skip 65536
kernel_stack_top:

.section .text
.globl _start
.type _start, @function
_start:
    cli
    leaq kernel_stack_top(%rip), %rsp
    andq $-16, %rsp
    xorq %rbp, %rbp
    # bootloader 0.11.17 hands &BootInfo in RDI.
    call wsm_kernel_entry

.Lhalt:
    cli
    hlt
    jmp .Lhalt
.size _start, . - _start
