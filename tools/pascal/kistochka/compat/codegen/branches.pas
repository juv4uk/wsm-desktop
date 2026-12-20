{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program branches;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  X, Hits: LongInt;
begin
  X := 0;
  Hits := 0;
  while X < 10 do
  begin
    if X < 3 then
    else
      if X > 6 then Hits := Hits + 10
      else Hits := Hits + 1;
    X := X + 1
  end;
  if Hits >= 34 then Halt(Hits);
  Halt
end.
