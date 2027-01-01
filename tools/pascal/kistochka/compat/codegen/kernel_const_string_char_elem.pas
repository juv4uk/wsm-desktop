{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_const_string_char_elem;

{ Односимвольний літерал як елемент сталої-масиву рядків. Лексер віддає
  `'-'` як akCharacterLiteral, а не akStringLiteral, і Кісточка відмовляла
  ceTypeMismatch на всьому файлі. Дзеркало ui/src/vy_layout.pas:47:
  `const UkPunctPlain: array[0..10] of string = ('-', '=', 'х', ...)`. Тут
  і H+ (`string` = AnsiString), і режим коротких рядків (`ShortString`),
  і подвоєна лапка `''''`, і звичайний багатосимвольний літерал. }

{$mode fpc}{$H+}{$CODEPAGE UTF8}

const
  Plain: array[0..3] of string = ('-', '=', '''', 'ab');
  Short: array[0..2] of ShortString = ('x', 'yz', '-');

var
  I, N: LongInt;
  Total: LongInt;

begin
  if Plain[0] <> '-' then Halt(1);
  if Plain[1] <> '=' then Halt(2);
  if Plain[2] <> '''' then Halt(3);
  if Plain[3] <> 'ab' then Halt(4);
  if Length(Plain[0]) <> 1 then Halt(5);
  if Length(Plain[3]) <> 2 then Halt(6);

  if Short[0] <> 'x' then Halt(7);
  if Short[1] <> 'yz' then Halt(8);
  if Short[2] <> '-' then Halt(9);

  Total := 0;
  for I := 0 to 3 do
    N := Length(Plain[I]);
  Total := N + Length(Short[2]);
  if Total <> 3 then Halt(10);

  WriteLn('ok');
end.
