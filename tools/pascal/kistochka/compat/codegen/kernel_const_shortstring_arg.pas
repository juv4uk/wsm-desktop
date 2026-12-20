{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядковий л╕терал як аргумент `const ShortString`.

  Ст╕на самозб╕рки: `kistochka.lpr` кличе `Stop('kistochka: файл б╕льший за
  межу 1 MiB', 2)`, а `Stop` оголошено як `const Message: ShortString`. До ц╕╓╖
  ф╕кстури К╕сточка такий виклик в╕дхиляла (`ceTypeMismatch`), хоч FPC його
  прийма╓. Драйвер упирався саме тут - одразу п╕сля `GetMem` у `ReadSource`.

  Що перев╕ря╓ться:

  - л╕терал ляга╓ в пул сталою т╕╓╖ само╖ розкладки, що зм╕нна ShortString:
    256 байт╕в, [0] - довжина, [1..255] - байти, решта - нул╕;
  - довжина стала береться з байта [0], тож `Length` ╕ `WriteLn` бачать р╕вно
    те, що бачить FPC, включно з порожн╕м рядком ╕ 255-байтовим л╕тералом;
  - л╕терал можна передати дал╕ в `const`-параметр (читати дозволено);
  - л╕терал ╕ зм╕нна в одному виклику - незалежн╕ аргументи.

  Межа: л╕терал у `var`-параметр в╕дхиля╓ться - це refuse_shortstring_literal_to_var.
  Окрема, ще не закрита межа: односимвольний л╕терал ('a') приходить як
  символьна стала, а не рядкова, тож його К╕сточка дос╕ в╕дхиля╓ - це не цей
  крок ╕ тут не перев╕ря╓ться.

  Пор╕вню╓ться весь stdout побайтово й код виходу; FPC ╕ К╕сточка мусять дати
  те саме.

  Кодування файла - KOI8-U (RFC 2319, CP21866): байти 0xA6 ╕ 0xA4 - це "╕"
  та "╓". Якщо переглядач показу╓ на ╖хньому м╕сц╕ рамку, в╕н застосував
  ╕ншу таблицю верхньо╖ половини; з файлом усе гаразд. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_const_shortstring_arg;

var
  Bad: LongInt;

procedure Show(const S: ShortString);
begin
  WriteLn('[', S, '] ', Length(S));
end;

{ Л╕терал, переданий дал╕ в const: адреса стало╖ просто пере╖жджа╓. }
procedure Forward(const S: ShortString);
begin
  Show(S);
end;

{ Л╕терал ╕ зм╕нна поруч: у кожного аргументу своя адреса. }
procedure Pair(const A, B: ShortString);
begin
  WriteLn('<', A, '|', B, '>');
end;

{ Читання байта стало╖: перший байт л╕терала, не байт довжини. }
function FirstByte(const S: ShortString): Char;
begin
  FirstByte := S[1];
end;

var
  Variable: ShortString;
begin
  Bad := 0;
  Variable := 'зм╕нна';

  Show('');
  Show('abc');
  Show('два слова');
  Show('лапка '' всередин╕');
  Show('розрив'#10'рядка');

  Forward('вперед');
  Pair('один', 'два');
  Pair(Variable, 'л╕терал');
  Pair('л╕терал', Variable);

  WriteLn(FirstByte('xyz'));

  { Межа байта довжини: 255 байт╕в - найдовший ShortString. }
  Show('xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx');

  { Порожн╕й л╕терал ╕ зм╕нна з тим самим вм╕стом - те саме, що бачить FPC. }
  Variable := '';
  Show(Variable);
  Variable := 'abc';
  Show(Variable);

  if Bad <> 0 then
    Halt(1);
  Halt(42);
end.
