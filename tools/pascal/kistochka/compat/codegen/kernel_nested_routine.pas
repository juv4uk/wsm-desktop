{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена підпрограма без захоплення зовнішніх змінних.
  Кожен крок звіряється з FPC тим самим кодом виходу. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_nested_routine;

function Outer: LongInt;
  function Inner: LongInt;
  begin
    Inner := 42;
  end;

  function Twice(A: LongInt): LongInt;
  begin
    Twice := A * 2;
  end;
begin
  Outer := Inner + Twice(0);
end;

begin
  if Outer <> 42 then Halt(1);
end.
