{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Мнемоніка `syscall` в asm-підмножині: getpid (39) на x86-64 вертає
  додатний ідентифікатор процесу, і він не змінюється між викликами.
  Той самий код виходу, що у FPC. }
{$mode objfpc}{$H-}{$asmmode intel}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_asm_syscall;

function GetPid: Int64; assembler; nostackframe;
asm
  mov rax, 39
  syscall
  ret
end;

var
  First, Second: Int64;

begin
  First := GetPid;
  if First <= 0 then Halt(1);
  Second := GetPid;
  if Second <> First then Halt(2);
end.
