{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Зсуви `shl`/`shr` у вбудованому асемблері: регістр або пам'ять із числом
  або `cl`.

  Стіна збірки ядра: `kernel/src/wsm.vmx.pas:105` має `shl rdx, 32` у
  `ReadMsr` (і `shr rdx, 32` у `WriteMsr`). Кісточка відмовляла
  `ceUnsupported` на мнемоніці, тож `wsm.vmx` не кодогенерувався.

  Що перевіряється:

  - `shl`/`shr` r64 з числом (C1 /4 і /5, imm8) — обидві інструкції ReadMsr;
  - `shl`/`shr` r64 з `cl` (D3 /4 і /5);
  - `shl`/`shr` пам'яті з `qword ptr` і числом (C1 /4 і /5 з ModRM);
  - `shl` r32 і r8 (C1 /4 з imm8, без REX і з ним).

  Межа: лічильник — число 0..255 або `cl`; зсув пам'яті вимагає явного
  розміру (`qword ptr`), як і решта операцій із пам'яттю.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode objfpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_shift;

var
  X: QWord;

function Shl32(X: QWord): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  shl rax, 32
end;

function Shr32(X: QWord): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  shr rax, 32
end;

function ShlCl(X: QWord; N: LongInt): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  mov ecx, esi
  shl rax, cl
end;

function ShrCl(X: QWord; N: LongInt): QWord; assembler; nostackframe;
asm
  mov rax, rdi
  mov ecx, esi
  shr rax, cl
end;

function ShlMem(var X: QWord): QWord; assembler; nostackframe;
asm
  shl qword ptr [rdi], 3
  mov rax, [rdi]
end;

function ShrMem(var X: QWord): QWord; assembler; nostackframe;
asm
  shr qword ptr [rdi], 2
  mov rax, [rdi]
end;

function Shl32Bit(X: LongWord): LongWord; assembler; nostackframe;
asm
  mov eax, edi
  shl eax, 3
end;

function Shl8Bit(X: Byte): Byte; assembler; nostackframe;
asm
  mov eax, edi
  shl al, 1
end;

begin
  WriteLn(Shl32(QWord(1)));
  WriteLn(Shr32(QWord($1234567890000000)));
  WriteLn(ShlCl(QWord(1), 5));
  WriteLn(ShrCl(QWord(1024), 3));
  X := 3;
  WriteLn(ShlMem(X));
  WriteLn(X);
  X := 40;
  WriteLn(ShrMem(X));
  WriteLn(Shl32Bit(7));
  WriteLn(Shl8Bit(5));
end.
