{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Реальний результат виконання: stdout ╕ result.bin. Використову╓ лише
  п╕дтриманий обмежений asm/syscall, без нового RTL або Pascal intrinsic.
  Harness запуска╓ кожен комп╕лятор у власн╕й тимчасов╕й тец╕.
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{$asmmode intel}
program kernel_runtime_output;

const
  StdoutText: array[0..10] of Char = ('k','i','s','t','o','c','h','k','a',#10,#0);
  FileName: array[0..10] of Char = ('r','e','s','u','l','t','.','b','i','n',#0);
  FileText: array[0..9] of Char = ('f','p','c','-','m','a','t','c','h',#10);

procedure EmitStdout; assembler; nostackframe;
asm
  mov rax, 1           { write }
  mov rdi, 1           { stdout }
  lea rsi, [StdoutText]
  mov rdx, 10
  syscall
  ret
end;

procedure EmitFile; assembler; nostackframe;
asm
  mov rax, 257         { openat }
  mov rdi, -100        { AT_FDCWD: current temporary working directory }
  lea rsi, [FileName]
  mov rdx, 577         { O_WRONLY | O_CREAT | O_TRUNC }
  mov r10, 384         { mode 0600 }
  syscall
  mov rdi, rax         { returned file descriptor }
  mov rax, 1           { write }
  lea rsi, [FileText]
  mov rdx, 10
  syscall
  mov rax, 3           { close }
  syscall
  ret
end;

begin
  EmitStdout;
  EmitFile;
  Halt(0);
end.
