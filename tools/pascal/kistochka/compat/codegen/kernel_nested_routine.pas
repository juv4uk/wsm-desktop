{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена п╕дпрограма без захоплення зовн╕шн╕х зм╕нних.
  Кожен крок зв╕ря╓ться з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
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
