{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порівняння рядків у підмножині: = <> < <= > >= над ShortString.

  Стіна самозбірки: `kistochka_koi8u_literals.pas` і `kistochka_kernel_report.pas`
  порівнюють рядки (`Text = ''`, `SR.Name = '.'`, `Raw = '-'`, `Name <> ''`),
  а Кісточка відмовляла ceTypeMismatch: літерал у ній - адреса з пулу (PChar),
  змінна - адреса ShortString-блока, тож `=` порівнював би вказівники, а не
  байти. FPC ці самі рядки приймає.

  Що перевіряється:

  - змінна проти змінної, змінна проти літерала, літерал проти літерала;
  - односимвольний літерал у порівнянні - це рядок, як у FPC;
  - спільний префікс не робить рядки рівними: 'ab' < 'abc';
  - порядок байтів беззнаковий: 'a' > 'A' і #200 > 'a';
  - `string[4]` порівнюється своїми байтами, вже обрізаними до місткості;
  - параметр `const ShortString` і глобальна змінна - ті самі байти;
  - результат - Boolean, тож працює в and/or і в умові if.

  Коди Halt і є доказом: той самий вихід під FPC і під Кісточкою. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_shortstring_compare;

var
  A, B: ShortString;
  Bounded: string[4];
  Global: ShortString;

{ Той самий вираз, але через параметр: у Кісточки це інше місце в рамці. }
function Same(const X, Y: ShortString): Boolean;
begin
  Same := X = Y;
end;

begin
  A := 'ab';
  B := 'ab';
  if not (A = B) then Halt(1);
  if A <> B then Halt(2);
  if A < B then Halt(3);
  if A > B then Halt(4);
  if not (A <= B) then Halt(5);
  if not (A >= B) then Halt(6);

  B := 'ac';
  if A = B then Halt(7);
  if not (A < B) then Halt(8);
  if not (A <= B) then Halt(9);
  if B <= A then Halt(10);
  if not (B > A) then Halt(11);
  if not (B >= A) then Halt(12);

  { Літерал праворуч, літерал ліворуч, два літерали. }
  A := 'abc';
  if not (A = 'abc') then Halt(13);
  if A = 'ab' then Halt(14);
  if not (A > 'ab') then Halt(15);
  if not ('abc' = A) then Halt(16);
  if not ('ab' < 'abc') then Halt(17);
  if 'abc' < 'ab' then Halt(18);
  if not ('ab' = 'ab') then Halt(19);

  { Один символ у лапках - теж рядок у порівнянні. }
  A := 'a';
  if not (A = 'a') then Halt(20);
  if A = 'b' then Halt(21);
  if not (A < 'b') then Halt(22);
  if not (A > 'A') then Halt(23);
  if not (#200 > 'a') then Halt(24);

  { Порожній рядок коротший за будь-який інший. }
  A := '';
  if not (A = '') then Halt(25);
  if A = 'x' then Halt(26);
  if not (A < 'x') then Halt(27);
  if not ('' < 'x') then Halt(28);
  if '' = 'x' then Halt(29);

  { Обрізаний string[4] - це вже інший рядок, і порівнюється він своїми байтами. }
  Bounded := 'abcdef';
  if not (Bounded = 'abcd') then Halt(30);
  if Bounded = 'abcdef' then Halt(31);
  if not (Bounded < 'abcdef') then Halt(32);
  if not (Bounded > 'abc') then Halt(33);

  { Глобальна змінна і параметр. }
  Global := 'g';
  if not (Global = 'g') then Halt(34);
  if not Same('xy', 'xy') then Halt(35);
  if Same('xy', 'xz') then Halt(36);
  if not Same(A, '') then Halt(37);

  { Boolean як звичайне значення: and/or і повторне використання. }
  A := 'ab';
  B := 'ab';
  if not ((A = 'ab') and (B = 'ab')) then Halt(38);
  if not ((A = 'zz') or (B = 'ab')) then Halt(39);
  if (A = 'zz') and (B = 'ab') then Halt(40);
  if (A = 'ab') or (B = 'zz') then
    if not (A = B) then Halt(41);

  WriteLn('SHORTSTRING-COMPARE-PASS');
end.
