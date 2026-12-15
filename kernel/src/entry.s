# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Мінімальний UEFI kernel entry для wsm-desktop K0.
#
# Походження ABI: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
# docs/TARGET-BOOT-HANDOFF-ABI.md:
# bootloader 0.11.17 передає &BootInfo у RDI та встановлює kernel stack.
# Зміни: новий мінімальний entry; Lisp runtime та його служби не переносяться.

.section .text
.globl _start
.type _start, @function
.extern wsm_kernel_main

_start:
    cli
    # Entry не є звичайним викликом: вирівнюємо stack перед SysV call.
    andq $-16, %rsp
    # RDI вже містить &BootInfo згідно з виміряним bootloader ABI.
    call wsm_kernel_main

.Lkernel_halt:
    cli
    hlt
    jmp .Lkernel_halt

.size _start, .-_start
.section .note.GNU-stack,"",@progbits
