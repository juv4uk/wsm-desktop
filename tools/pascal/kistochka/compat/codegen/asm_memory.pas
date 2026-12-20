{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Асемблер із пам'яттю: [reg+зсув], [reg+reg*scale+зсув], [rip+Змінна], розміри байт/слово/подвійне/четверте. }
{$mode objfpc}{$H-}{$asmmode intel}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program asm_memory;
var
  Arr: array[0..3] of LongInt;
  Bytes: array[0..7] of Byte;
  Cnt: LongInt;
  Total: QWord;

procedure Fill(P: PLongInt; N: LongInt); assembler; nostackframe;
asm
  xor ecx, ecx
@loop:
  cmp ecx, esi
  jae @done
  mov eax, ecx
  add eax, 10
  mov dword ptr [rdi + rcx*4], eax
  inc ecx
  jmp @loop
@done:
  ret
end;

function SumAt(P: PLongInt; I: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, dword ptr [rdi + 4]
  mov esi, esi
  add eax, dword ptr [rdi + rsi*4 + 8]
  ret
end;

procedure Bump; assembler; nostackframe;
asm
  inc dword ptr [rip + Cnt]
  add qword ptr [rip + Total], 5
  ret
end;

function ViaR13(P: PLongInt): LongInt; assembler; nostackframe;
asm
  push r13
  push r12
  mov r13, rdi
  mov r12, rdi
  mov eax, dword ptr [r13]
  add eax, dword ptr [r12 + 4]
  pop r12
  pop r13
  ret
end;

procedure Smalls(P: PByte); assembler; nostackframe;
asm
  mov byte ptr [rdi + 1], 7
  mov word ptr [rdi + 2], 513
  mov dword ptr [rdi + 4], 100000
  mov al, byte ptr [rdi + 1]
  mov byte ptr [rdi], al
  sub byte ptr [rdi], 1
  ret
end;

function Wide(P: PByte): LongWord; assembler; nostackframe;
asm
  movzx eax, word ptr [rdi + 2]
  movzx ecx, byte ptr [rdi + 1]
  add eax, ecx
  ret
end;

begin
  Fill(@Arr[0], 4);
  if (Arr[0] <> 10) or (Arr[3] <> 13) then Halt(1);
  if SumAt(@Arr[0], 1) <> 24 then Halt(2);
  Bump; Bump;
  if (Cnt <> 2) or (Total <> 10) then Halt(3);
  if ViaR13(@Arr[1]) <> 23 then Halt(4);
  Smalls(@Bytes[0]);
  if (Bytes[0] <> 6) or (Bytes[1] <> 7) or (Bytes[2] <> 1) or (Bytes[3] <> 2) then Halt(5);
  if Wide(@Bytes[0]) <> 520 then Halt(6);
  Halt(40);
end.
