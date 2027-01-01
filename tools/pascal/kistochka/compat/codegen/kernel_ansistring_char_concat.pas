{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Елемент масиву Char як операнд конкатенації AnsiString: `S := S + Buf[I]`.
  Доти Кісточка відмовляла ceTypeMismatch: `Buf[I]` не визнавався значенням
  Char (IsCharOperandNode знав лише літерал, Chr і змінну-Char), а шлях
  AnsiString його не брав. Тепер те саме, що в FPC, і для PChar[I], і для
  AnsiString[I], і для `Buf[I] + S` зліва. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_char_concat;
var
  Buf: array[0..7] of Char;
  S: AnsiString;
  P: PChar;
  I: LongInt;
begin
  Buf[0] := 'a'; Buf[1] := 'b'; Buf[2] := 'c';
  Buf[3] := 'd'; Buf[4] := 'e';
  S := '';
  for I := 0 to 2 do
    S := S + Buf[I];
  WriteLn('[', S, '] ', Length(S));
  S := 'X';
  S := S + Buf[3];
  WriteLn('[', S, '] ', Length(S));
  P := @Buf[0];
  S := 'Y';
  S := S + P[4];
  WriteLn('[', S, '] ', Length(S));
  S := 'z';
  S := S + S[1];
  WriteLn('[', S, '] ', Length(S));
  S := Buf[1] + 'q';
  WriteLn('[', S, '] ', Length(S));
  S := Buf[2];
  WriteLn('[', S, '] ', Length(S));
end.
