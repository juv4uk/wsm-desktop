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
  те саме. }
{$mode objfpc}{$H-}
{$CODEPAGE UTF8}
program kernel_const_shortstring_arg;

{$IFDEF WSM_FPC_RUNTIME}
uses
  cwstring;
{$ENDIF}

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
  Variable := #208#183#208#188#209#150#208#189#208#189#208#176;

  Show('');
  Show('abc');
  Show(#208#180#208#178#208#176' '#209#129#208#187#208#190#208#178#208#176);
  Show(#208#187#208#176#208#191#208#186#208#176' '' '#208#178#209#129#208#181#209#128#208#181#208#180#208#184#208#189#209#150);
  Show(#209#128#208#190#208#183#209#128#208#184#208#178#10#209#128#209#143#208#180#208#186#208#176);

  Forward(#208#178#208#191#208#181#209#128#208#181#208#180);
  Pair(#208#190#208#180#208#184#208#189, #208#180#208#178#208#176);
  Pair(Variable, #208#187#209#150#209#130#208#181#209#128#208#176#208#187);
  Pair(#208#187#209#150#209#130#208#181#209#128#208#176#208#187, Variable);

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
