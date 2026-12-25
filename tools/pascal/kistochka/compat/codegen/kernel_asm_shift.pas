{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Мнемоніки `shl` і `shr` у вбудованому асемблері: зсув на число (C0/C1 /4|/5
  ib), на `cl` (D2/D3 /4|/5) і пам'ять із префіксом розміру.

  Стіна збірки ядра: `kernel/src/wsm.vmx.pas:105` має `shl rdx, 32`, а :117 -
  `shr rdx, 32` (ReadMsr/WriteMsr склеюють QWord з двох 32-бітних половин).
  Парсер ці мнемоніки вже приймав, але кодогенератор відмовляв
  `ceUnsupported`, тож `wsm.vmx` не кодогенерувався.

  Що перевіряється: 64-, 32- і 8-бітний регістр із числом; зсув на `cl`;
  зсув пам'яті `qword ptr [reg]`; старші біти 64-бітного зсуву не губляться.
  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode objfpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_shift;

function ShlImm(V: QWord): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  shl rax, 32
end;

function ShrImm(V: QWord): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  shr rax, 32
end;

function ShlByCl(V: QWord; N: LongInt): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  mov ecx, esi
  shl rax, cl
end;

function ShrByCl(V: QWord; N: LongInt): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  mov ecx, esi
  shr rax, cl
end;

function Shl32Imm(V: LongWord): LongWord; assembler; nostackframe;
asm
  mov eax, edi
  shl eax, 4
end;

function Shr8Imm(V: Byte): Byte; assembler; nostackframe;
asm
  mov al, dil
  shr al, 1
end;

procedure ShiftMem(var X: QWord); assembler; nostackframe;
asm
  shl qword ptr [rdi], 3
end;

var
  X: QWord;

begin
  WriteLn(ShlImm(1));
  WriteLn(ShrImm(QWord($1234567890)));
  WriteLn(ShlByCl(1, 40));
  WriteLn(ShrByCl(QWord($FF00000000000000), 56));
  WriteLn(Shl32Imm($12345678));
  WriteLn(Shr8Imm(200));
  X := 3;
  ShiftMem(X);
  WriteLn(X);
  Halt(0);
end.
