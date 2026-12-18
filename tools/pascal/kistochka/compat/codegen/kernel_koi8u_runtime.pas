{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$codepage koi8-u}
program kernel_koi8u_runtime;

const
  Phrase: PChar = 'Прив╕т ╜анок';
  Greeting: array[0..12] of Char = (
    'П', 'р', 'и', 'в', '╕', 'т', ' ', '╜', 'а', 'н', 'о', 'к', #10
  );

procedure EmitGreeting; assembler; nostackframe;
asm
  mov rax, 1           { write }
  mov rdi, 1           { stdout }
  lea rsi, [Greeting]
  mov rdx, 13
  syscall
  ret
end;

begin
  { Execute KOI8-U text semantics, not a source-file byte comparison. }
  if Phrase[0] <> 'П' then Halt(1);
  if Phrase[4] <> '╕' then Halt(2);
  if Phrase[7] <> '╜' then Halt(3);
  if Phrase[12] <> #0 then Halt(4);
  EmitGreeting;
  Halt(0);
end.
