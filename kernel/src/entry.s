# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/entry.s; зміни: мінімальний K0 entry без Lisp runtime.
.section .rodata
msg_ok: .ascii "WSM-K0 FRAME status=ok\n"
msg_ok_end: .set msg_ok_len,msg_ok_end-msg_ok
msg_fail: .ascii "WSM-K0 FRAME status=fail code="
msg_fail_end: .set msg_fail_len,msg_fail_end-msg_fail
.section .bss
.align 16
k0_stack_bottom:
  .skip 65536
k0_stack_top:
.align 8
.globl wsm_k0_saved_boot_info
wsm_k0_saved_boot_info: .quad 0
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
  # Звіт про залізо лише читає; друкується перед маркером, на який чекає run-qemu.sh.
  movq wsm_k0_saved_boot_info(%rip),%rdi
  call wsm_kernel_hw_report
  leaq msg_ok(%rip),%rsi
  movl $msg_ok_len,%edx
  call serial_write
  jmp .Lhalt
.Lfail:
  # EAX is the fail-closed status from wsm_kernel_draw_frame (1..6).
  # Emit the digit so QEMU logs identify the failing layer without a debugger.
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
