{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_globals;
var
  GHead: LongInt = 5;
  Active: Boolean = True;
  Tk: QWord = 7;
  Zero: LongInt = 0;
  C: Byte = 200;
procedure Bump(var R: LongInt; var Q: QWord);
begin
  R := GHead + 1;
  Q := Tk * 2;
end;
var
  A: LongInt;
  B: QWord;
begin
  Bump(A, B);
  if (A <> 6) or (B <> 14) or not Active or (Zero <> 0) or (C <> 200) then Halt(1);
  Halt(40);
end.
