{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Асемблерні підпрограми з параметрами: System V (rdi, rsi, rdx, ...), результат у rax. }
{$mode objfpc}{$H-}{$asmmode intel}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program asm_abi;
var G: LongInt;
function AddOne(A: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, edi
  add eax, 1
  ret
end;
function Pick(A, B: LongInt; Sel: Byte): LongInt; assembler; nostackframe;
asm
  mov eax, esi
  test dl, dl
  jz @done
  mov eax, edi
  sub eax, -5
@done:
  ret
end;
function Low8(X: LongWord): Byte; assembler; nostackframe;
asm
  mov eax, edi
  or eax, 256
  ret
end;
function Neg(X: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, edi
  neg eax
  inc eax
  dec eax
  ret
end;
function Both(A: LongInt; B: LongInt): LongInt; assembler; nostackframe;
asm
  push rbx
  mov ebx, edi
  mov eax, esi
  and eax, 15
  cmp ebx, eax
  jae @big
  mov eax, ebx
@big:
  pop rbx
  ret
end;
begin
  if AddOne(41) <> 42 then Halt(1);
  if Pick(10, 20, 0) <> 20 then Halt(2);
  if Pick(10, 20, 1) <> 15 then Halt(3);
  if Low8(300) <> 44 then Halt(4);
  if Neg(7) <> -7 then Halt(5);
  if Both(3, 40) <> 3 then Halt(6);
  G := Both(9, 7);
  if G <> 7 then Halt(7);
  Halt(AddOne(G) + 1);
end.
