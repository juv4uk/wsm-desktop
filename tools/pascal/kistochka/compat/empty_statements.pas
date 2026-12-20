{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program empty_statements;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  Flag: Boolean;
  Count: LongInt;
begin
  Flag := False;
  if Flag then else Count := 1;
  if Flag then ;
  while Flag do ;
  if Count <> 1 then Halt(1);
end.
