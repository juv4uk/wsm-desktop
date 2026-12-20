{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Мнемон╕ка `syscall` в asm-п╕дмножин╕: getpid (39) на x86-64 верта╓
  додатний ╕дентиф╕катор процесу, ╕ в╕н не зм╕ню╓ться м╕ж викликами.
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
