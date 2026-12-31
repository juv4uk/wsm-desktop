{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Pos(Sub, S)` для AnsiString: номер першого входження (з 1), 0 - не
  знайдено. Порожній Sub дає 0 (так у FPC 3.2.2), Sub довший за S - 0.
  Операнди - літерал, змінна, символ (#0) чи вираз.

  Стіна: ui/src/vy_faily_view.pas:370 `Pos(#0, Data)` - System-функція Pos
  давала ceUnknownName.

  Що перевіряється: знайдено на початку, в середині, в кінці, не знайдено,
  порожній пошук, довший пошук, пошук символу-літерала, пошук у рядку з
  нульовим байтом; усе порівнюється з FPC побайтно. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_pos_string;

var
  S: string;
  I: LongInt;

begin
  S := 'hello world';
  WriteLn(Pos('world', S));
  WriteLn(Pos('xyz', S));
  WriteLn(Pos('h', S));
  WriteLn(Pos('', S));
  WriteLn(Pos('hello world!', S));
  WriteLn(Pos('hello world', S));
  WriteLn(Pos('l', S));
  WriteLn(Pos('o w', S));
  I := Pos('l', S);
  WriteLn(I);
  WriteLn(Pos(#0, S));
  S := 'a' + #0 + 'b';
  WriteLn(Pos(#0, S));
  WriteLn(Pos('b', 'abc'));
end.
