{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Ц╕л╕ приведення тип╕в ╕ запис через вказ╕вник з ╕ндексом. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_casts;
const
  Big = LongWord($FFFFFFFF);
  Mid = ShortInt(200);
var
  A: LongInt;
  B: Byte;
  W: Word;
  S: ShortInt;
  Q: QWord;
  Data: array[0..3] of Word;
  P: PWord;
begin
  A := 300;
  B := Byte(A);
  if B <> 44 then Halt(1);
  S := ShortInt(A + 28);                 { 328 -> 72 }
  if S <> 72 then Halt(2);
  if Mid <> -56 then Halt(3);
  Q := QWord(Big);
  if Q <> 4294967295 then Halt(4);
  A := -1;
  W := Word(A);
  if W <> 65535 then Halt(5);
  A := LongInt(LongWord(A));             { знову -1 через беззнакове }
  if A <> -1 then Halt(6);
  P := @Data[0];
  P[0] := 7;
  P[3] := 9;
  Inc(P, 3);
  if P^ <> 9 then Halt(7);
  Dec(P, 3);
  if Data[0] <> 7 then Halt(8);
  Halt(42);
end.
