# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Read-only x86-64 CPU register primitives.
#
# ABI: System V AMD64.
# wsm_x86_cpuid is unprivileged and may run in hosted x86-64 tests.
# wsm_x86_rdmsr64 is CPL0-only. It may raise #GP if the index is unavailable;
# callers must gate every MSR read through CPUID capability/count evidence.
# Hosted tests assemble and link this object but NEVER invoke RDMSR.
#
# CPUID:
#   bool wsm_x86_cpuid(u32 leaf, u32 subleaf,
#                      u32 *eax, u32 *ebx, u32 *ecx, u32 *edx)
#
# RDMSR:
#   bool wsm_x86_rdmsr64(u32 index, u64 *value)

.section .text

.globl wsm_x86_cpuid
.type wsm_x86_cpuid, @function
wsm_x86_cpuid:
    testq %rdx, %rdx
    jz .Lcpuid_fail
    testq %rcx, %rcx
    jz .Lcpuid_fail
    testq %r8, %r8
    jz .Lcpuid_fail
    testq %r9, %r9
    jz .Lcpuid_fail

    # RBX is callee-saved under System V AMD64.
    pushq %rbx
    subq $48, %rsp
    movq %rdx, 0(%rsp)
    movq %rcx, 8(%rsp)
    movq %r8, 16(%rsp)
    movq %r9, 24(%rsp)

    movl %edi, %eax
    movl %esi, %ecx
    cpuid

    movl %eax, 32(%rsp)
    movl %ebx, 36(%rsp)
    movl %ecx, 40(%rsp)
    movl %edx, 44(%rsp)

    movq 0(%rsp), %r10
    movl 32(%rsp), %r11d
    movl %r11d, (%r10)

    movq 8(%rsp), %r10
    movl 36(%rsp), %r11d
    movl %r11d, (%r10)

    movq 16(%rsp), %r10
    movl 40(%rsp), %r11d
    movl %r11d, (%r10)

    movq 24(%rsp), %r10
    movl 44(%rsp), %r11d
    movl %r11d, (%r10)

    addq $48, %rsp
    popq %rbx
    movl $1, %eax
    ret

.Lcpuid_fail:
    xorl %eax, %eax
    ret
.size wsm_x86_cpuid, .-wsm_x86_cpuid

.globl wsm_x86_rdmsr64
.type wsm_x86_rdmsr64, @function
wsm_x86_rdmsr64:
    testq %rsi, %rsi
    jz .Lrdmsr_fail

    movl %edi, %ecx
    rdmsr
    shlq $32, %rdx
    orq %rdx, %rax
    movq %rax, (%rsi)
    movl $1, %eax
    ret

.Lrdmsr_fail:
    xorl %eax, %eax
    ret
.size wsm_x86_rdmsr64, .-wsm_x86_rdmsr64

.globl wsm_x86_read_cr0
.type wsm_x86_read_cr0, @function
wsm_x86_read_cr0:
    movq %cr0, %rax
    ret
.size wsm_x86_read_cr0, .-wsm_x86_read_cr0

.section .note.GNU-stack,"",@progbits
