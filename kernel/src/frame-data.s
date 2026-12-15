# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Готовий M4 кадр із ui/expected/m4-showcase.pbm.
# Його байти генеруються vy_frame/vy_text та replay-сценою; тут лише immutable data.
# build-uefi-image.sh перевіряє P4 header/розмір і передає raw payload через -I OUT.

.section .rodata
.balign 16
.globl wsm_kernel_frame_bits
.type wsm_kernel_frame_bits, @object
wsm_kernel_frame_bits:
.incbin "vyshnia-m4-showcase.raw"
.globl wsm_kernel_frame_bits_end
wsm_kernel_frame_bits_end:
.size wsm_kernel_frame_bits, wsm_kernel_frame_bits_end-wsm_kernel_frame_bits

.section .text
.globl wsm_kernel_frame_bits_ptr
.type wsm_kernel_frame_bits_ptr, @function
wsm_kernel_frame_bits_ptr:
    leaq wsm_kernel_frame_bits(%rip), %rax
    ret
.size wsm_kernel_frame_bits_ptr, .-wsm_kernel_frame_bits_ptr

.section .note.GNU-stack,"",@progbits
