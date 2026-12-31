{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Str(V, S)` для цілих у AnsiString: десятковий запис числа в рядок.
  Цифри будуються в буфері на стеку, далі копіюються в новий блок купи
  SetLength (заголовок 24 байти, лічильник посилань 1, довжина, дані й
  нуль). Від'ємне число отримує мінус; беззнакові типи без мінуса.

  Стіна: ui/src/vy_faily_view.pas:91 `Str(V, Num)` - System-процедура Str
  давала ceUnknownName.

  Що перевіряється: 0, додатне, від'ємне, межі LongInt і QWord, Int64,
  Str у змінну й у результат функції; усе порівнюється з FPC побайтно. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_str_integer;

var
  S: string;
  I: LongInt;
  Q: QWord;
  B: Int64;

function Num(V: QWord): string;
begin
  Str(V, Num);
end;

begin
  Str(0, S);
  WriteLn('[', S, ']');
  Str(42, S);
  WriteLn('[', S, ']');
  I := -12345;
  Str(I, S);
  WriteLn('[', S, ']');
  I := -2147483647 - 1;
  Str(I, S);
  WriteLn('[', S, ']');
  Q := 18446744073709551615;
  Str(Q, S);
  WriteLn('[', S, ']');
  B := -9223372036854775807;
  Str(B, S);
  WriteLn('[', S, ']');
  WriteLn(Num(1000000007));
end.
