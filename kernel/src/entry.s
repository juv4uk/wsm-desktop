# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
# src/entry.s; адаптація K0/K1: власний стек, K0 frame, IRQ event loop.
.section .rodata
msg_ok: .ascii "WSM-K0 FRAME status=ok\n"
msg_ok_end: .set msg_ok_len,msg_ok_end-msg_ok
msg_fail: .ascii "WSM-K0 FRAME status=fail code="
msg_fail_end: .set msg_fail_len,msg_fail_end-msg_fail
msg_timer: .ascii "WSM-K1 TIMER=PASS\n"
msg_timer_end: .set msg_timer_len,msg_timer_end-msg_timer
msg_exceptions: .ascii "WSM-K1 EXCEPTIONS=READY\n"
msg_exceptions_end: .set msg_exceptions_len,msg_exceptions_end-msg_exceptions
msg_ready: .ascii "WSM-K1 INPUT=READY\n"
msg_ready_end: .set msg_ready_len,msg_ready_end-msg_ready
msg_key: .ascii "WSM-K1 KEY\n"
msg_key_end: .set msg_key_len,msg_key_end-msg_key
msg_mouse: .ascii "WSM-K1 MOUSE\n"
msg_mouse_end: .set msg_mouse_len,msg_mouse_end-msg_mouse
msg_button: .ascii "WSM-K1 BUTTON\n"
msg_button_end: .set msg_button_len,msg_button_end-msg_button
.section .bss
.align 16
k0_stack_bottom:
  .skip 65536
k0_stack_top:
.align 8
.globl wsm_k0_saved_boot_info
wsm_k0_saved_boot_info: .quad 0
.align 4
wsm_k1_event: .skip 20             # TEvent: Kind, X, Y, Key, Mods (five LongInt)
.section .text
.globl _start
.type _start,@function
_start:
  cli
  movq %rdi,wsm_k0_saved_boot_info(%rip)
  # Do not depend on undocumented incoming stack alignment or lifetime.
  # The private stack top is 16-byte aligned before every SysV call.
  leaq k0_stack_top(%rip),%rsp
  call serial_init
  movq wsm_k0_saved_boot_info(%rip),%rdi
  call wsm_kernel_draw_frame
  testl %eax,%eax
  jnz .Lfail
  leaq msg_ok(%rip),%rsi
  movl $msg_ok_len,%edx
  call serial_write

  # K1: establish the input/GOP adapter before unmasking real hardware IRQs.
  movq wsm_k0_saved_boot_info(%rip),%rdi
  call wsm_kernel_input_init
  testl %eax,%eax
  jnz .Linput_init_fail
  call wsm_irq_init
  testl %eax,%eax
  jnz .Lirq_init_fail
  leaq msg_exceptions(%rip),%rsi
  movl $msg_exceptions_len,%edx
  call serial_write
  call wsm_irq_timer_selftest
  testl %eax,%eax
  jz .Ltimer_test_fail
  leaq msg_timer(%rip),%rsi
  movl $msg_timer_len,%edx
  call serial_write
  call wsm_ps2_init
  testl %eax,%eax
  jz .Lps2_init_fail
  call wsm_irq_enable_ps2
  testl %eax,%eax
  jnz .Lirq_init_fail
  leaq msg_ready(%rip),%rsi
  movl $msg_ready_len,%edx
  call serial_write

  # Main context consumes the fixed raw queue and updates GOP.
  # PIT supplies a bounded periodic wake-up; this is not a scheduler.
  sti
.Linput_loop:
  leaq wsm_k1_event(%rip),%rdi
  call wsm_kernel_input_poll
  testl %eax,%eax
  jz .Linput_sleep
  movl wsm_k1_event(%rip),%eax
  cmpl $3,%eax                 # evKey
  je .Linput_key
  cmpl $0,%eax                 # evMouseMove
  je .Linput_mouse
  cmpl $1,%eax                 # evMouseDown
  je .Linput_button
  cmpl $2,%eax                 # evMouseUp
  je .Linput_button
  cmpl $5,%eax                 # evMouseMenu
  je .Linput_button
  jmp .Linput_loop
.Linput_sleep:
  hlt
  jmp .Linput_loop
.Linput_key:
  leaq msg_key(%rip),%rsi
  movl $msg_key_len,%edx
  call serial_write
  jmp .Linput_loop
.Linput_mouse:
  leaq msg_mouse(%rip),%rsi
  movl $msg_mouse_len,%edx
  call serial_write
  jmp .Linput_loop
.Linput_button:
  leaq msg_button(%rip),%rsi
  movl $msg_button_len,%edx
  call serial_write
  jmp .Linput_loop

.Linput_init_fail:
  movl $7,%eax
  jmp .Lfail
.Lirq_init_fail:
  movl $8,%eax
  jmp .Lfail
.Ltimer_test_fail:
  movl $9,%eax
  jmp .Lfail
.Lps2_init_fail:
  movl $10,%eax
.Lfail:
  # EAX is the fail-closed status. Emit one digit for QEMU diagnostics.
  movl %eax,%ebx
  leaq msg_fail(%rip),%rsi
  movl $msg_fail_len,%edx
  call serial_write
  leal 48(%rbx),%eax
  call serial_putc
  movb $10,%al
  call serial_putc
.Lhalt:
  cli
1: hlt
  jmp 1b
serial_init:
  movw $0x3F9,%dx
  xorl %eax,%eax
  outb %al,%dx
  movw $0x3FB,%dx
  movb $0x80,%al
  outb %al,%dx
  movw $0x3F8,%dx
  movb $0x01,%al
  outb %al,%dx
  movw $0x3F9,%dx
  xorl %eax,%eax
  outb %al,%dx
  movw $0x3FB,%dx
  movb $0x03,%al
  outb %al,%dx
  movw $0x3FA,%dx
  movb $0xC7,%al
  outb %al,%dx
  movw $0x3FC,%dx
  movb $0x0B,%al
  outb %al,%dx
  ret
.globl serial_putc
serial_putc:
  movb %al,%r8b
  movw $0x3FD,%dx
  movl $100000,%ecx
.Lwait:
  inb %dx,%al
  testb $0x20,%al
  jnz .Lsend
  loop .Lwait
  ret
.Lsend:
  movw $0x3F8,%dx
  movb %r8b,%al
  outb %al,%dx
  ret
.globl serial_write
serial_write:
  pushq %rbx
  pushq %r12
  subq $8,%rsp
  movq %rsi,%rbx
  movl %edx,%r12d
.Lwrite:
  testl %r12d,%r12d
  jz .Ldone
  movzbl (%rbx),%eax
  call serial_putc
  incq %rbx
  decl %r12d
  jmp .Lwrite
.Ldone:
  addq $8,%rsp
  popq %r12
  popq %rbx
  ret
.section .bootloader-config,"a",@progbits
.incbin "kernel/boot/bootloader-config.bin"
.section .note.GNU-stack,"",@progbits
