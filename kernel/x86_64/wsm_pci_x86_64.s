# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# x86-64 PCI configuration mechanism #1 primitives.
#
# ABI: System V AMD64, matching the FPC kernel UNIT contract.
# These routines are CPL0-only. They must never be called from a hosted
# userspace test. The CI witness assembles/links them but invokes no IN/OUT/CLI.
#
# Critical context layout (per CPU):
#   +0  qword SharedLock pointer (points to one shared, zero-initialized u32)
#   +8  qword SavedRflags (only IF is retained)
#
# Shared lock acquisition is an atomic XCHG; local IF is disabled before
# spinning to prevent same-CPU interrupt re-entry. Each CPU must have its own
# critical context, while all contexts point at the same shared lock.

.section .text

.globl wsm_pci_x86_read_port32
.type wsm_pci_x86_read_port32, @function
wsm_pci_x86_read_port32:
    testq %rdx, %rdx
    jz .Lread_fail
    movq %rdx, %rcx
    movw %si, %dx
    inl %dx, %eax
    movl %eax, (%rcx)
    movb $1, %al
    ret
.Lread_fail:
    xorl %eax, %eax
    ret
.size wsm_pci_x86_read_port32, .-wsm_pci_x86_read_port32

.globl wsm_pci_x86_write_port32
.type wsm_pci_x86_write_port32, @function
wsm_pci_x86_write_port32:
    movl %edx, %eax
    movw %si, %dx
    outl %eax, %dx
    movb $1, %al
    ret
.size wsm_pci_x86_write_port32, .-wsm_pci_x86_write_port32

.globl wsm_pci_x86_enter_critical
.type wsm_pci_x86_enter_critical, @function
wsm_pci_x86_enter_critical:
    testq %rdi, %rdi
    jz .Lcritical_enter_fail
    movq 0(%rdi), %rsi
    testq %rsi, %rsi
    jz .Lcritical_enter_fail

    pushfq
    cli
    popq %rax
    andq $0x200, %rax
    movq %rax, 8(%rdi)

.Lcritical_spin:
    movl $1, %eax
    lock xchgl %eax, (%rsi)
    testl %eax, %eax
    jz .Lcritical_acquired
    pause
    jmp .Lcritical_spin

.Lcritical_acquired:
    movb $1, %al
    ret

.Lcritical_enter_fail:
    xorl %eax, %eax
    ret
.size wsm_pci_x86_enter_critical, .-wsm_pci_x86_enter_critical

.globl wsm_pci_x86_leave_critical
.type wsm_pci_x86_leave_critical, @function
wsm_pci_x86_leave_critical:
    testq %rdi, %rdi
    jz .Lcritical_leave_done
    movq 0(%rdi), %rdx
    testq %rdx, %rdx
    jz .Lcritical_leave_done

    # x86 TSO makes this aligned store a release operation for the lock.
    movl $0, (%rdx)
    movq 8(%rdi), %rax
    testq $0x200, %rax
    jz .Lcritical_leave_done
    sti

.Lcritical_leave_done:
    ret
.size wsm_pci_x86_leave_critical, .-wsm_pci_x86_leave_critical

.globl wsm_pci_x86_read_cr3
.type wsm_pci_x86_read_cr3, @function
wsm_pci_x86_read_cr3:
    movq %cr3, %rax
    ret
.size wsm_pci_x86_read_cr3, .-wsm_pci_x86_read_cr3


.section .bss
.balign 4096
.globl wsm_dma_arena_x86_64
.type wsm_dma_arena_x86_64, @object
wsm_dma_arena_x86_64:
    .skip 4096
.size wsm_dma_arena_x86_64, .-wsm_dma_arena_x86_64

.text
.globl wsm_dma_arena_x86_64_address
.type wsm_dma_arena_x86_64_address, @function
wsm_dma_arena_x86_64_address:
    leaq wsm_dma_arena_x86_64(%rip), %rax
    ret
.size wsm_dma_arena_x86_64_address, .-wsm_dma_arena_x86_64_address

.section .note.GNU-stack,"",@progbits
