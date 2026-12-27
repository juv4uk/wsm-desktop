{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `StringOfChar(C, N)` для AnsiString: рядок із N однакових символів C.
  Блок береться з купи SetLength (заголовок 24 байти, лічильник посилань 1,
  довжина, дані й нуль), дані заливаються `rep stosb`. Від'ємне N дає
  порожній рядок.

  Стіна: ui/src/vy_faily_view.pas:492 `StringOfChar(' ', Gap)` - System-
  функція давала ceUnknownName.

  Що перевіряється: літерал-символ, змінна-символ, від'ємне й нульове N,
  конкатенація з результатом, Length і порівняння з літералом; усе
  порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_stringofchar;

var
  S: string;
  C: Char;
  N: LongInt;

begin
  WriteLn('[', StringOfChar(' ', 3), ']');
  WriteLn('[', StringOfChar('-', 0), ']');
  WriteLn('[', StringOfChar('x', 1), ']');
  S := StringOfChar('a', 5);
  WriteLn(S, '|', Length(S));
  C := '-';
  N := 4;
  WriteLn(StringOfChar(C, N), '|');
  WriteLn('[', StringOfChar('z', -3), ']');
  S := 'x' + StringOfChar('*', 3) + 'y';
  WriteLn(S);
  N := 100;
  WriteLn(Length(StringOfChar('k', N)));
  WriteLn(StringOfChar('k', 3) = 'kkk');
end.
