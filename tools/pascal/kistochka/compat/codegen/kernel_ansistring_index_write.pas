{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис у елемент `AnsiString` (`S[i] := ch`) і `Move(src, S[i], n)`:
  перед записом copy-on-write. Якщо блок рядка не унікальний (лічильник
  посилань не 1 - стала пулу чи інший спільний блок), Кісточка копіює його
  в купу SetLength і кладе новий вказівник у слот; свіжі блоки SetLength
  мають лічильник 1, тож звичайний шлях копії не робить.

  Стіна: ui/src/vy_fat.pas:614 `Move(B[0], Data[Got + 1], Part)` у
  FatReadHead (`Data` після SetLength) - запис у елемент рядка відмовляв
  ceUnsupported.

  Що перевіряється:

  - `S[2] := 'X'` у рядку-літералі - змінюється лише S;
  - `T := 'abc'; S := T; S[1] := 'Z'` - T лишається `abc` (стала пулу не
    зіпсована);
  - запис у результат конкатенації;
  - `Move(B[0], S[2], 3)` і `Move(S[2], B[0], 3)` - як у FatReadHead;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_index_write;

var
  S, T: AnsiString;
  B: array[0..7] of Byte;
  I: LongInt;
begin
  S := 'abc';
  S[2] := 'X';
  WriteLn(S);
  T := 'abc';
  S := T;
  S[1] := 'Z';
  WriteLn(T, ' ', S);
  T := '';
  T := T + 'hello';
  T[1] := 'H';
  WriteLn(T);
  S := '0123456789';
  B[0] := Ord('A');
  B[1] := Ord('B');
  B[2] := Ord('C');
  Move(B[0], S[3], 3);
  WriteLn(S);
  Move(S[2], B[0], 3);
  for I := 0 to 2 do
    Write(Chr(B[I]));
  WriteLn;
end.
