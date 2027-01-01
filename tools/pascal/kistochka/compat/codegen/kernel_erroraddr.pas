{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ErrorAddr - системна змінна FPC (Pointer): адреса помилки часу виконання.
  На старті nil; запис і читання працюють, як у звичайної змінної. }
program kernel_erroraddr;

{$mode fpc}{$CODEPAGE UTF8}

var
  P: Pointer;

begin
  if ErrorAddr <> nil then Halt(1);
  P := Pointer(12345);
  ErrorAddr := P;
  if ErrorAddr <> P then Halt(2);
  if ErrorAddr = nil then Halt(3);
  ErrorAddr := nil;
  if ErrorAddr <> nil then Halt(4);
  WriteLn('ok');
end.
