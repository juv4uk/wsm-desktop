# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
# src/runtime.s (M3 IDT/PIC/PIT) та src/drivers.s (8042 protocol).
# Зміни: FPC kernel ABI, IRQ0/1/12, bounded SPSC raw-byte queue, bounded PS/2 init.

.section .bss
.p2align 4
.globl wsm_irq_ticks
wsm_irq_ticks:
    .quad 0
.globl wsm_irq_raw_dropped
wsm_irq_raw_dropped:
    .quad 0
.p2align 2
wsm_irq_raw_head:
    .long 0
wsm_irq_raw_tail:
    .long 0
wsm_irq_raw_items:
    .skip 1024                 # 256 x uint32: bit 8 = mouse, bits 7..0 = byte
.p2align 12
wsm_irq_idt:
    .skip 4096

.section .data
.p2align 3
wsm_irq_idtr:
    .word 4095
    .quad wsm_irq_idt

.section .text

# CPU exception entries 0..31. Error-code vectors use the architectural
# stack slot; all paths are fatal and never attempt IRETQ.
.macro WSM_EXCEPTION_NOERR vector
.p2align 4
wsm_exception_\vector:
    cli
    movl $\vector, %edi
    xorl %esi, %esi
    jmp wsm_exception_fatal
.endm

.macro WSM_EXCEPTION_ERROR vector
.p2align 4
wsm_exception_\vector:
    cli
    movl $\vector, %edi
    movq (%rsp), %rsi
    addq $8, %rsp               # remove CPU-pushed error code before common path
    jmp wsm_exception_fatal
.endm

WSM_EXCEPTION_NOERR 0
WSM_EXCEPTION_NOERR 1
WSM_EXCEPTION_NOERR 2
WSM_EXCEPTION_NOERR 3
WSM_EXCEPTION_NOERR 4
WSM_EXCEPTION_NOERR 5
WSM_EXCEPTION_NOERR 6
WSM_EXCEPTION_NOERR 7
WSM_EXCEPTION_ERROR 8
WSM_EXCEPTION_NOERR 9
WSM_EXCEPTION_ERROR 10
WSM_EXCEPTION_ERROR 11
WSM_EXCEPTION_ERROR 12
WSM_EXCEPTION_ERROR 13
WSM_EXCEPTION_ERROR 14
WSM_EXCEPTION_NOERR 15
WSM_EXCEPTION_NOERR 16
WSM_EXCEPTION_ERROR 17
WSM_EXCEPTION_NOERR 18
WSM_EXCEPTION_NOERR 19
WSM_EXCEPTION_NOERR 20
WSM_EXCEPTION_ERROR 21
WSM_EXCEPTION_NOERR 22
WSM_EXCEPTION_NOERR 23
WSM_EXCEPTION_NOERR 24
WSM_EXCEPTION_NOERR 25
WSM_EXCEPTION_NOERR 26
WSM_EXCEPTION_NOERR 27
WSM_EXCEPTION_NOERR 28
WSM_EXCEPTION_ERROR 29
WSM_EXCEPTION_ERROR 30
WSM_EXCEPTION_NOERR 31

.section .rodata
.Lwsm_exception_prefix:
    .ascii "WSM-EXCEPTION vector=0x"
.Lwsm_exception_prefix_end:
.set .Lwsm_exception_prefix_len, .Lwsm_exception_prefix_end-.Lwsm_exception_prefix
.Lwsm_exception_error:
    .ascii " error=0x"
.Lwsm_exception_error_end:
.set .Lwsm_exception_error_len, .Lwsm_exception_error_end-.Lwsm_exception_error
.Lwsm_exception_newline:
    .byte 10

.section .text
.globl wsm_exception_fatal
.type wsm_exception_fatal, @function
wsm_exception_fatal:
    cli
    # Exceptions can interrupt arbitrary instruction-level stack depth.
    # This path never returns, so align the private stack before calling UART.
    andq $-16, %rsp
    movl %edi, %ebx
    movq %rsi, %r12
    leaq .Lwsm_exception_prefix(%rip), %rsi
    movl $.Lwsm_exception_prefix_len, %edx
    call serial_write
    movl %ebx, %eax
    call .Lwsm_exception_write_hex32
    leaq .Lwsm_exception_error(%rip), %rsi
    movl $.Lwsm_exception_error_len, %edx
    call serial_write
    movq %r12, %rax
    call .Lwsm_exception_write_hex64
    leaq .Lwsm_exception_newline(%rip), %rsi
    movl $1, %edx
    call serial_write
.Lwsm_exception_halt:
    cli
    hlt
    jmp .Lwsm_exception_halt

# These helpers preserve RBX/R12, the diagnostic values owned by the caller.
.Lwsm_exception_write_hex32:
    pushq %rbx
    pushq %r12
    subq $8, %rsp               # preserve SysV call-site alignment
    movl %eax, %ebx
    movl $8, %r12d
.Lwsm_exception_hex32_loop:
    movl %ebx, %eax
    shrl $28, %eax
    andl $0x0F, %eax
    call .Lwsm_exception_hex_digit
    shll $4, %ebx
    decl %r12d
    jnz .Lwsm_exception_hex32_loop
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

.Lwsm_exception_write_hex64:
    pushq %rbx
    pushq %r12
    subq $8, %rsp               # preserve SysV call-site alignment
    movq %rax, %rbx
    movl $16, %r12d
.Lwsm_exception_hex64_loop:
    movq %rbx, %rax
    shrq $60, %rax
    andl $0x0F, %eax
    call .Lwsm_exception_hex_digit
    shlq $4, %rbx
    decl %r12d
    jnz .Lwsm_exception_hex64_loop
    addq $8, %rsp
    popq %r12
    popq %rbx
    ret

.Lwsm_exception_hex_digit:
    cmpb $9, %al
    jbe .Lwsm_exception_hex_decimal
    addb $55, %al
    jmp .Lwsm_exception_hex_emit
.Lwsm_exception_hex_decimal:
    addb $48, %al
.Lwsm_exception_hex_emit:
    jmp serial_putc

# IRQ0: PIT clock. Preserve every register touched by the asynchronous path.
.p2align 4
wsm_irq0_handler:
    pushq %rax
    pushq %rdx
    incq wsm_irq_ticks(%rip)
    movw $0x20, %dx
    movb $0x20, %al
    outb %al, %dx
    popq %rdx
    popq %rax
    iretq

# IRQ1: keyboard byte from the i8042 output buffer.
.p2align 4
wsm_irq1_handler:
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    movw $0x64, %dx
    inb %dx, %al
    testb $0x01, %al           # output buffer full
    jz .Lirq1_eoi
    movb %al, %cl              # preserve status across the data-port read
    movw $0x60, %dx
    inb %dx, %al               # drain OBF before classifying the source
    testb $0xC0, %cl           # reject parity/timeout errors after draining
    jnz .Lirq1_eoi
    movzbl %al, %eax
    testb $0x20, %cl           # route by the controller's source bit, not IRQ line
    jz .Lirq1_enqueue
    orl $0x100, %eax           # auxiliary mouse byte

.Lirq1_enqueue:
    movl wsm_irq_raw_head(%rip), %ecx
    movl wsm_irq_raw_tail(%rip), %edx
    movl %ecx, %ebx
    subl %edx, %ebx
    cmpl $256, %ebx
    jae .Lirq1_overflow
    movl %ecx, %ebx
    andl $255, %ebx
    leaq wsm_irq_raw_items(%rip), %rdx
    movl %eax, (%rdx,%rbx,4)
    incl %ecx
    movl %ecx, wsm_irq_raw_head(%rip)
    jmp .Lirq1_eoi
.Lirq1_overflow:
    incq wsm_irq_raw_dropped(%rip)
.Lirq1_eoi:
    movw $0x20, %dx
    movb $0x20, %al
    outb %al, %dx
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    iretq

# IRQ12: auxiliary PS/2 mouse byte. EOI slave first, then master cascade.
.p2align 4
wsm_irq12_handler:
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    movw $0x64, %dx
    inb %dx, %al
    testb $0x01, %al
    jz .Lirq12_eoi
    movb %al, %cl
    movw $0x60, %dx
    inb %dx, %al               # drain OBF before classifying the source
    testb $0xC0, %cl           # reject parity/timeout errors after draining
    jnz .Lirq12_eoi
    movzbl %al, %eax
    testb $0x20, %cl           # route by the controller's source bit
    jz .Lirq12_enqueue
    orl $0x100, %eax           # auxiliary mouse byte

.Lirq12_enqueue:
    movl wsm_irq_raw_head(%rip), %ecx
    movl wsm_irq_raw_tail(%rip), %edx
    movl %ecx, %ebx
    subl %edx, %ebx
    cmpl $256, %ebx
    jae .Lirq12_overflow
    movl %ecx, %ebx
    andl $255, %ebx
    leaq wsm_irq_raw_items(%rip), %rdx
    movl %eax, (%rdx,%rbx,4)
    incl %ecx
    movl %ecx, wsm_irq_raw_head(%rip)
    jmp .Lirq12_eoi
.Lirq12_overflow:
    incq wsm_irq_raw_dropped(%rip)
.Lirq12_eoi:
    movw $0xA0, %dx
    movb $0x20, %al
    outb %al, %dx
    movw $0x20, %dx
    outb %al, %dx
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    iretq

.macro WSM_INSTALL_GATE offset, target
    leaq wsm_irq_idt+\offset(%rip), %rbx
    leaq \target(%rip), %rax
    movw %ax, 0(%rbx)
    movw %cs, %dx
    movw %dx, 2(%rbx)
    movb $0, 4(%rbx)
    movb $0x8E, 5(%rbx)        # present, DPL0, interrupt gate
    movq %rax, %rdx
    shrq $16, %rdx
    movw %dx, 6(%rbx)
    shrq $16, %rdx
    movl %edx, 8(%rbx)
    movl $0, 12(%rbx)
.endm

# Initialise IDT gates 32/33/44, remap the 8259 PIC, and start PIT at ~1 kHz.
# Entry is expected to have IF=0; this function returns with IF=0.
.globl wsm_irq_init
.type wsm_irq_init, @function
wsm_irq_init:
    pushq %rbx
    cli
    leaq wsm_irq_idt(%rip), %rdi
    xorl %eax, %eax
    movl $512, %ecx
    cld
    rep stosq

    WSM_INSTALL_GATE 0, wsm_exception_0
    WSM_INSTALL_GATE 16, wsm_exception_1
    WSM_INSTALL_GATE 32, wsm_exception_2
    WSM_INSTALL_GATE 48, wsm_exception_3
    WSM_INSTALL_GATE 64, wsm_exception_4
    WSM_INSTALL_GATE 80, wsm_exception_5
    WSM_INSTALL_GATE 96, wsm_exception_6
    WSM_INSTALL_GATE 112, wsm_exception_7
    WSM_INSTALL_GATE 128, wsm_exception_8
    WSM_INSTALL_GATE 144, wsm_exception_9
    WSM_INSTALL_GATE 160, wsm_exception_10
    WSM_INSTALL_GATE 176, wsm_exception_11
    WSM_INSTALL_GATE 192, wsm_exception_12
    WSM_INSTALL_GATE 208, wsm_exception_13
    WSM_INSTALL_GATE 224, wsm_exception_14
    WSM_INSTALL_GATE 240, wsm_exception_15
    WSM_INSTALL_GATE 256, wsm_exception_16
    WSM_INSTALL_GATE 272, wsm_exception_17
    WSM_INSTALL_GATE 288, wsm_exception_18
    WSM_INSTALL_GATE 304, wsm_exception_19
    WSM_INSTALL_GATE 320, wsm_exception_20
    WSM_INSTALL_GATE 336, wsm_exception_21
    WSM_INSTALL_GATE 352, wsm_exception_22
    WSM_INSTALL_GATE 368, wsm_exception_23
    WSM_INSTALL_GATE 384, wsm_exception_24
    WSM_INSTALL_GATE 400, wsm_exception_25
    WSM_INSTALL_GATE 416, wsm_exception_26
    WSM_INSTALL_GATE 432, wsm_exception_27
    WSM_INSTALL_GATE 448, wsm_exception_28
    WSM_INSTALL_GATE 464, wsm_exception_29
    WSM_INSTALL_GATE 480, wsm_exception_30
    WSM_INSTALL_GATE 496, wsm_exception_31
    WSM_INSTALL_GATE 512, wsm_irq0_handler
    WSM_INSTALL_GATE 528, wsm_irq1_handler
    WSM_INSTALL_GATE 704, wsm_irq12_handler
    lidt wsm_irq_idtr(%rip)

    # Remap legacy 8259 PIC: master 0x20..0x27, slave 0x28..0x2F.
    movw $0x20, %dx
    movb $0x11, %al
    outb %al, %dx
    movw $0xA0, %dx
    outb %al, %dx

    movw $0x21, %dx
    movb $0x20, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0x28, %al
    outb %al, %dx

    movw $0x21, %dx
    movb $0x04, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0x02, %al
    outb %al, %dx

    movw $0x21, %dx
    movb $0x01, %al
    outb %al, %dx
    movw $0xA1, %dx
    outb %al, %dx

    # K1 starts with only IRQ0 unmasked. PS/2 IRQs stay masked until the
    # controller and both devices have completed their bounded ACK handshake.
    movw $0x21, %dx
    movb $0xFE, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0xFF, %al
    outb %al, %dx

    # PIT channel 0, mode 3, divisor 1193 ~= 1000 Hz.
    movw $0x43, %dx
    movb $0x36, %al
    outb %al, %dx
    movw $0x40, %dx
    movb $0xA9, %al
    outb %al, %dx
    movb $0x04, %al
    outb %al, %dx

    movq $0, wsm_irq_ticks(%rip)
    movq $0, wsm_irq_raw_dropped(%rip)
    movl $0, wsm_irq_raw_head(%rip)
    movl $0, wsm_irq_raw_tail(%rip)
    xorl %eax, %eax
    popq %rbx
    ret

# Enable PS/2 lines only after the i8042 and devices returned ACK. Entry/return
# have IF=0 so no interrupt can observe a half-written pair of PIC masks.
.globl wsm_irq_enable_ps2
.type wsm_irq_enable_ps2, @function
wsm_irq_enable_ps2:
    pushq %rbx
    cli
    movw $0x21, %dx
    movb $0xF8, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0xEF, %al
    outb %al, %dx
    xorl %eax, %eax
    popq %rbx
    ret

# Bounded positive and negative IRQ0 witness. It proves real PIT delivery and
# that masking IRQ0 prevents progress. Returns 1 on both expected observations.
# Entry and return have IF=0.
.globl wsm_irq_timer_selftest
.type wsm_irq_timer_selftest, @function
wsm_irq_timer_selftest:
    pushq %rbx
    cli
    movq $0, wsm_irq_ticks(%rip)
    sti
    movl $100000000, %ebx
.Lirq_tick_wait:
    cmpq $8, wsm_irq_ticks(%rip)
    jae .Lirq_tick_seen
    pause
    decl %ebx
    jnz .Lirq_tick_wait
    cli
    xorl %eax, %eax
    popq %rbx
    ret
.Lirq_tick_seen:
    cli
    # Mask IRQ0 while it is the only unmasked master IRQ.
    movw $0x21, %dx
    inb %dx, %al
    orb $0x01, %al
    outb %al, %dx
    movq $0, wsm_irq_ticks(%rip)
    sti
    movl $100000000, %ebx
.Lirq_masked_wait:
    cmpq $1, wsm_irq_ticks(%rip)
    jae .Lirq_masked_failed
    pause
    decl %ebx
    jnz .Lirq_masked_wait
    cli
    movw $0x21, %dx
    movb $0xFE, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0xFF, %al
    outb %al, %dx
    cmpq $0, wsm_irq_ticks(%rip)
    jne .Lirq_masked_failed_cli
    movl $1, %eax
    popq %rbx
    ret
.Lirq_masked_failed:
    cli
.Lirq_masked_failed_cli:
    movw $0x21, %dx
    movb $0xFE, %al
    outb %al, %dx
    movw $0xA1, %dx
    movb $0xFF, %al
    outb %al, %dx
    xorl %eax, %eax
    popq %rbx
    ret

# Return one packed raw PS/2 event in [RDI], or zero when empty. The caller's
# interrupt-enable state is restored exactly; one producer/one consumer only.
.globl wsm_irq_pop_raw
.type wsm_irq_pop_raw, @function
wsm_irq_pop_raw:
    pushq %rbx
    pushfq
    cli
    movl wsm_irq_raw_head(%rip), %eax
    movl wsm_irq_raw_tail(%rip), %ecx
    cmpl %ecx, %eax
    je .Lirq_pop_empty
    movl %ecx, %edx
    andl $255, %edx
    leaq wsm_irq_raw_items(%rip), %rbx
    movl (%rbx,%rdx,4), %eax
    movl %eax, (%rdi)
    incl %ecx
    movl %ecx, wsm_irq_raw_tail(%rip)
    movl $1, %eax
    popfq
    popq %rbx
    ret
.Lirq_pop_empty:
    xorl %eax, %eax
    popfq
    popq %rbx
    ret

.globl wsm_irq_ticks_read
.type wsm_irq_ticks_read, @function
wsm_irq_ticks_read:
    pushfq
    cli
    movq wsm_irq_ticks(%rip), %rax
    popfq
    ret

.globl wsm_irq_raw_dropped_read
.type wsm_irq_raw_dropped_read, @function
wsm_irq_raw_dropped_read:
    pushfq
    cli
    movq wsm_irq_raw_dropped(%rip), %rax
    popfq
    ret

# Finite i8042 input-buffer wait: EAX=1 on success, 0 on timeout.
.Li8042_wait_input_empty:
    pushq %rcx
    movw $0x64, %dx
    movl $100000, %ecx
.Li8042_wait_input_loop:
    inb %dx, %al
    testb $0x02, %al
    jz .Li8042_wait_input_ok
    pause
    decl %ecx
    jnz .Li8042_wait_input_loop
    xorl %eax, %eax
    popq %rcx
    ret
.Li8042_wait_input_ok:
    movl $1, %eax
    popq %rcx
    ret

# Finite i8042 output-buffer wait: EAX=1 on success, 0 on timeout.
.Li8042_wait_output_full:
    pushq %rcx
    movw $0x64, %dx
    movl $100000, %ecx
.Li8042_wait_output_loop:
    inb %dx, %al
    testb $0x01, %al
    jnz .Li8042_wait_output_ok
    pause
    decl %ecx
    jnz .Li8042_wait_output_loop
    xorl %eax, %eax
    popq %rcx
    ret
.Li8042_wait_output_ok:
    movl $1, %eax
    popq %rcx
    ret

# Send a keyboard command in AL and require ACK 0xFA. Private; bounded waits.
.Li8042_send_keyboard:
    pushq %rbx
    movb %al, %bl
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lkeyboard_send_failed
    movw $0x60, %dx
    movb %bl, %al
    outb %al, %dx
    call .Li8042_wait_output_full
    testl %eax, %eax
    jz .Lkeyboard_send_failed
    movw $0x60, %dx
    inb %dx, %al
    cmpb $0xFA, %al
    jne .Lkeyboard_send_failed
    movl $1, %eax
    popq %rbx
    ret
.Lkeyboard_send_failed:
    xorl %eax, %eax
    popq %rbx
    ret

# Send AL to auxiliary mouse through 0xD4 and require ACK 0xFA.
.Li8042_send_mouse:
    pushq %rbx
    movb %al, %bl
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lmouse_send_failed
    movw $0x64, %dx
    movb $0xD4, %al
    outb %al, %dx
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lmouse_send_failed
    movw $0x60, %dx
    movb %bl, %al
    outb %al, %dx
    call .Li8042_wait_output_full
    testl %eax, %eax
    jz .Lmouse_send_failed
    movw $0x60, %dx
    inb %dx, %al
    cmpb $0xFA, %al
    jne .Lmouse_send_failed
    movl $1, %eax
    popq %rbx
    ret
.Lmouse_send_failed:
    xorl %eax, %eax
    popq %rbx
    ret

# Enable keyboard and auxiliary ports, their IRQs, and mouse data reporting.
# All waits/draining are finite; entry/return have IF=0.
.globl wsm_ps2_init
.type wsm_ps2_init, @function
wsm_ps2_init:
    pushq %rbx
    pushq %r12
    cli
    # Bounded drain of stale controller output (at most 64 bytes).
    movl $64, %ecx
.Lps2_drain:
    movw $0x64, %dx
    inb %dx, %al
    testb $0x01, %al
    jz .Lps2_drain_done
    movw $0x60, %dx
    inb %dx, %al
    decl %ecx
    jnz .Lps2_drain
    movw $0x64, %dx
    inb %dx, %al
    testb $0x01, %al
    jnz .Lps2_init_failed
.Lps2_drain_done:
    # Enable first (keyboard) and auxiliary (mouse) ports.
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x64, %dx
    movb $0xAE, %al
    outb %al, %dx
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x64, %dx
    movb $0xA8, %al
    outb %al, %dx

    # Read and update controller config: enable both IRQs and both clocks.
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x64, %dx
    movb $0x20, %al
    outb %al, %dx
    call .Li8042_wait_output_full
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x60, %dx
    inb %dx, %al
    movb %al, %r12b
    andb $0xCF, %r12b          # clear keyboard/mouse clock-disable bits
    orb $0x43, %r12b           # translation to Set-1 plus IRQ1 and IRQ12

    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x64, %dx
    movb $0x60, %al
    outb %al, %dx
    call .Li8042_wait_input_empty
    testl %eax, %eax
    jz .Lps2_init_failed
    movw $0x60, %dx
    movb %r12b, %al
    outb %al, %dx

    # Ensure keyboard scanning is enabled.
    movb $0xF4, %al
    call .Li8042_send_keyboard
    testl %eax, %eax
    jz .Lps2_init_failed

    # Reset mouse defaults and enable streaming reports.
    movb $0xF6, %al
    call .Li8042_send_mouse
    testl %eax, %eax
    jz .Lps2_init_failed
    movb $0xF4, %al
    call .Li8042_send_mouse
    testl %eax, %eax
    jz .Lps2_init_failed

    movl $1, %eax
    popq %r12
    popq %rbx
    ret
.Lps2_init_failed:
    xorl %eax, %eax
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
