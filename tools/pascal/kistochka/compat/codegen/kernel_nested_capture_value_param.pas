{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_nested_capture_value_param;

function Outer(A: LongInt): LongInt;
  function Inner: LongInt;
  begin
    Inner := A + 1;
  end;
begin
  Outer := Inner;
end;

begin
  if Outer(41) <> 42 then Halt(1);
end.
