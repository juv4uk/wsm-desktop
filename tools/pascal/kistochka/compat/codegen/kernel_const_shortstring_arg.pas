{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядковий літерал як аргумент `const ShortString`.

  Стіна самозбірки: `kistochka.lpr` кличе `Stop('kistochka: файл більший за
  межу 1 MiB', 2)`, а `Stop` оголошено як `const Message: ShortString`. До цієї
  фікстури Кісточка такий виклик відхиляла (`ceTypeMismatch`), хоч FPC його
  приймає. Драйвер упирався саме тут - одразу після `GetMem` у `ReadSource`.

  Що перевіряється:

  - літерал лягає в пул сталою тієї самої розкладки, що змінна ShortString:
    256 байтів, [0] - довжина, [1..255] - байти, решта - нулі;
  - довжина стала береться з байта [0], тож `Length` і `WriteLn` бачать рівно
    те, що бачить FPC, включно з порожнім рядком і 255-байтовим літералом;
  - літерал можна передати далі в `const`-параметр (читати дозволено);
  - літерал і змінна в одному виклику - незалежні аргументи.

  Межа: літерал у `var`-параметр відхиляється - це refuse_shortstring_literal_to_var.
  Окрема, ще не закрита межа: односимвольний літерал ('a') приходить як
  символьна стала, а не рядкова, тож його Кісточка досі відхиляє - це не цей
  крок і тут не перевіряється.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме.

  Кодування файла - KOI8-U (RFC 2319, CP21866): байти 0xA6 і 0xA4 - це "і"
  та "є". Якщо переглядач показує на їхньому місці рамку, він застосував
  іншу таблицю верхньої половини; з файлом усе гаразд. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_const_shortstring_arg;

var
  Bad: LongInt;

procedure Show(const S: ShortString);
begin
  WriteLn('[', S, '] ', Length(S));
end;

{ Літерал, переданий далі в const: адреса сталої просто переїжджає. }
procedure Forward(const S: ShortString);
begin
  Show(S);
end;

{ Літерал і змінна поруч: у кожного аргументу своя адреса. }
procedure Pair(const A, B: ShortString);
begin
  WriteLn('<', A, '|', B, '>');
end;

{ Читання байта сталої: перший байт літерала, не байт довжини. }
function FirstByte(const S: ShortString): Char;
begin
  FirstByte := S[1];
end;

var
  Variable: ShortString;
begin
  Bad := 0;
  Variable := 'змінна';

  Show('');
  Show('abc');
  Show('два слова');
  Show('лапка '' всередині');
  Show('розрив'#10'рядка');

  Forward('вперед');
  Pair('один', 'два');
  Pair(Variable, 'літерал');
  Pair('літерал', Variable);

  WriteLn(FirstByte('xyz'));

  { Межа байта довжини: 255 байтів - найдовший ShortString. }
  Show('xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx');

  { Порожній літерал і змінна з тим самим вмістом - те саме, що бачить FPC. }
  Variable := '';
  Show(Variable);
  Variable := 'abc';
  Show(Variable);

  if Bad <> 0 then
    Halt(1);
  Halt(42);
end.
