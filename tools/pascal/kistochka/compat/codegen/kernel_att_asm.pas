{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_att_asm;
{ Асемблер AT&T з ядра: операнди у зворотному порядку, суфікс задає розмір,
  локальні мітки .L, замок lock xchg. }
{$asmmode att}

function Lock(Cell: PLongWord; Flags: PQWord): LongWord;
  cdecl; assembler; nostackframe;
asm
  testq %rdi, %rdi
  jz .Lfail
  pushfq
  popq %rax
  andq $0x200, %rax
  movq %rax, 8(%rsi)
.Lspin:
  movl $1, %eax
  lock
  xchgl %eax, (%rdi)
  testl %eax, %eax
  jz .Lacquired
  pause
  jmp .Lspin   { замок вільний з другого разу не буває в одному потоці }
.Lacquired:
  movl (%rdi), %eax
  ret
.Lfail:
  xorl %eax, %eax
end;

procedure Unlock(Cell: PLongWord; Flags: PQWord); cdecl; assembler; nostackframe;
asm
  testq %rdi, %rdi
  jz .Ldone
  movl $0, (%rdi)
  movq 8(%rsi), %rax
  testq $0x200, %rax   // біт IF
  jz .Ldone
.Ldone:
end;

function Byte8(Address: Pointer): LongWord; cdecl; assembler; nostackframe;
asm
  movzbl (%rdi), %eax
end;

function Word16(Address: Pointer): LongWord; cdecl; assembler; nostackframe;
asm
  movzwl 2(%rdi), %eax
end;

procedure Put(Address: Pointer; Value: LongWord); cdecl; assembler; nostackframe;
asm
  movb %sil, (%rdi); movw %si, 2(%rdi)
  movl %esi, %edx
  movl %edx, 4(%rdi)
  movb $7, %dl
  movb %dl, 1(%rdi)
end;

{ out - вказівник у регістрі: так ядро читає порт і CR3. }
function Fetch(Address: Pointer; out Value: LongWord): Boolean;
  cdecl; assembler; nostackframe;
asm
  testq %rsi, %rsi
  jz .Lfail
  movl (%rdi), %eax
  movl %eax, (%rsi)
  movb $1, %al
  ret
.Lfail:
  xorl %eax, %eax
end;

{ Привілейоване: тут лише кодується, не викликається. }
procedure Privileged; cdecl; assembler; nostackframe;
asm
  inb %dx, %al
  inw %dx, %ax
  inl %dx, %eax
  outb %al, %dx
  outw %ax, %dx
  outl %eax, %dx
  movq %cr3, %rax
  cli
  sti
  mfence
end;

var
  Cell: LongWord;
  Saved: array[0..1] of QWord;
  Buffer: array[0..1] of LongWord;
  Got: LongWord;
begin
  WriteLn(Lock(@Cell, @Saved[0]));
  WriteLn(Cell);
  Unlock(@Cell, @Saved[0]);
  WriteLn(Cell, ' ', Lock(nil, @Saved[0]));
  WriteLn(Saved[1]);
  Put(@Buffer[0], $11223344);
  WriteLn(Buffer[0], ' ', Buffer[1]);
  WriteLn(Byte8(@Buffer[0]), ' ', Word16(@Buffer[0]));
  Got := 0;
  if Fetch(@Buffer[1], Got) then
    WriteLn(Got);
end.
