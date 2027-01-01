{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Delete(S, Index, Count)` над `AnsiString`: прибирає Count знаків від
  1-базового Index. Семантика FPC 3.2.2: Index < 1 або Index > Length(S) -
  нічого; Count <= 0 - нічого; Count понад хвіст обрізається до нього.
  Перед записом copy-on-write: `T := S; Delete(T, ...)` не зачіпає S.

  Стіна: ui/src/vy_faily_view.pas:354 `Delete(Rest, 1, Length(Head))` -
  System-процедура Delete давала ceUnknownName.

  Що перевіряється: середина, обрізання до кінця, Index 0 і від'ємний,
  Index за кінцем, останній знак, Count 0 і від'ємний, порожній рядок,
  спільний блок (copy-on-write), Delete у циклі та в результаті функції;
  усе порівнюється з FPC побайтно. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_delete_string;

var
  S, T, Rest, Head: string;

function Cut(const S: string; N: LongInt): string;
begin
  Cut := S;
  Delete(Cut, 1, N);
end;

begin
  Rest := 'hello world';
  Head := 'hello ';
  Delete(Rest, 1, Length(Head));
  WriteLn('[', Rest, ']');

  S := 'abcdef';
  Delete(S, 2, 3);
  WriteLn('[', S, '] ', Length(S));

  S := 'abcdef';
  Delete(S, 1, 100);
  WriteLn('[', S, '] ', Length(S));

  S := 'abcdef';
  Delete(S, 5, 2);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, 6, 1);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, 7, 1);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, 0, 2);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, -1, 2);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, 2, 0);
  WriteLn('[', S, ']');

  S := 'abcdef';
  Delete(S, 2, -1);
  WriteLn('[', S, ']');

  S := '';
  Delete(S, 1, 1);
  WriteLn('[', S, '] ', Length(S));

  S := 'abcdef';
  T := S;
  Delete(T, 2, 2);
  WriteLn('[', S, '] [', T, ']');

  S := 'x';
  T := S;
  Delete(S, 1, 1);
  WriteLn('[', S, '] [', T, '] ', Length(T));

  S := 'abcdefghij';
  while Length(S) > 3 do
    Delete(S, 2, 1);
  WriteLn('[', S, ']');

  WriteLn('[', Cut('0123456789', 3), ']');
  WriteLn('[', Cut('ab', 5), ']');
end.
