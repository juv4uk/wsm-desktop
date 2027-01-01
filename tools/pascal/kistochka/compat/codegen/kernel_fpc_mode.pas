{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FPC mode is the language contract, not ObjFPC. }
program kernel_fpc_mode;
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
function Add(A, B: LongInt): LongInt;
begin
  Add := A + B;
end;
begin
  if Add(19, 23) <> 42 then
    Halt(1);
  Halt(0);
end.