{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Типізовані сталі AnsiString: `const C: string = '...'` і
  `const M: array[0..N] of string = (...)` у режимі H+.

  Друга половина стіни самозбірки, яку kernel_constarray_shortstring закрила
  для `{$H-}`: `kistochka_kernel_report.pas` тримає маски пошуку в
  `ScanMasks: array[0..1] of string = ('*.pas', '*.lpr')`, а він компілюється
  з `{$H+}`, тож `string` там - AnsiString. Доти Кісточка відмовляла
  (`ceUnsupported`) на рядку оголошення: у AnsiString немає скалярного типу,
  а стара перевірка сталої-масиву вимагала рівно його, і окремої гілки для
  типізованої сталої-рядка теж не було - `const C: string = 'abc'` падало так
  само, хоч нетипізована `const M = 'abc'` працювала.

  Що перевіряється:

  - стала-рядок тримає вказівник на дані, а довжина лежить у заголовку перед
    ними: `Length` і `S[1]` читають те саме, що в FPC;
  - кожен елемент сталої-масиву - окремий блок у пулі, а в сховищі масиву
    лежать вісім байтів-вказівник, як у змінної AnsiString;
  - порожній літерал дає довжину 0 і не плутається з nil при порівнянні;
  - стала читається в `WriteLn`, у порівнянні, в індексації за змінною
    `M[K]`, у присвоєнні в AnsiString-змінну й у конкатенації;
  - односимвольний літерал у сталій AnsiString дає рядок довжиною 1, а не
    `Char`: `Length` це показує.

  Межі цього кроку: елементом може бути лише літерал (будь-що інше -
  `ceTypeMismatch`, бо стала мусить мати байти вже при збиранні). Елемент
  сталої-масиву ще не годиться як операнд порівняння (`Masks[1] = ''` дає
  `ceTypeMismatch`), тож порівняння тут ідуть через копію в змінну - сама
  стала й копія читаються однаково. Рядки тут коротші за 231 байт - стеля
  конкатенації (kernel_ansistring_concat) не зачіпається.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_constarray_ansistring;

const
  Single: string = 'abc';
  Empty: string = '';
  OneChar: string = 'x';
  Masks: array[0..2] of string = ('*.pas', '', '*.lpr');
  Words: array[0..1] of string = ('kernel', 'image');

procedure Show(const S: string);
begin
  WriteLn('[', S, ']', Length(S));
end;

var
  Copy: string;
  K: LongInt;
begin
  Show(Single);
  Show(Empty);
  Show(OneChar);
  WriteLn(Length(OneChar));
  for K := 0 to 2 do
    Show(Masks[K]);
  WriteLn(Masks[0][1], Masks[2][1], Masks[2][3]);
  WriteLn(Words[0], '+', Words[1]);
  Copy := Single;
  WriteLn(Copy, '/', Length(Copy));
  Copy := Masks[1];
  WriteLn('empty=', Length(Copy));
  if Copy = '' then
    WriteLn('empty equals blank')
  else
    WriteLn('empty differs');
  if Single <> Copy then
    WriteLn('single differs from mask');
  Copy := Masks[0];
  if Single = Copy then
    WriteLn('single matches first mask');
  Copy := Words[1];
  WriteLn(Single + ':' + Copy);
  Halt(Ord(Masks[2][3]) - 88);
end.
