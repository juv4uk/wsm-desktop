{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Copy(S, Index, Count) для AnsiString у режимі довгих рядків (H+).

  Стіна самозбірки: `kistochka_kernel_report.pas` розбирає джерело по
  рядках і відрізає шматки -

    Line := Copy(Text, StartPos, EndPos - StartPos);

  Доти Кісточка на кожен такий виклик відмовляла `ceUnsupported`: Copy
  була підтримана лише для ShortString і лише там, де місце призначення
  вже відоме (`X := Copy(...)`), бо писала просто в нього. Для AnsiString
  такого місця в загальному виразі немає, а власного блока під результат
  не було.

  Тепер блок є - та сама тимчасова арена підпрограми й той самий
  заголовок, що в конкатенації (кодова сторінка, розмір елемента,
  лічильник посилань -1, 64-бітна довжина). Через це Copy можна вживати
  будь-де у виразі, і два Copy в одному виразі не залежать один від
  одного: кожен бере власний блок.

  Що перевіряється:

  - звичайний шматок з середини, з початку, останній байт;
  - Index < 1 зводиться до 1, як у FPC (0 і від'ємний);
  - Count більший за лишок обрізається до кінця рядка;
  - Index за кінцем, Count <= 0 дають порожній рядок;
  - двоаргументна форма Copy(S, Index) - усе до кінця рядка;
  - джерело-літерал, джерело-параметр, джерело-результат функції;
  - Copy всередині конкатенації, в `Length`, у порівнянні, у WriteLn;
  - два Copy в одному виразі читають кожен своє;
  - Copy у циклі зі змінними Index і Count - те, чим користується звіт.

  Межа та сама, що в конкатенації: дані результату вкладаються у 231
  байт (блок 256 мінус заголовок 24 і термінатор), довше обрізається.
  Ядро таких рядків не будує, і фікстура цю межу не розширює.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять
  дати те саме. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_copy;

function Mid(const S: string; Index, Count: LongInt): string;
begin
  Mid := Copy(S, Index, Count);
end;

function Head(const S: string): string;
begin
  Head := Copy(S, 1, 3);
end;

procedure Show(const Tag, Value: string);
begin
  WriteLn(Tag, '=[', Value, ']', Length(Value));
end;

var
  S, T, U: string;
  K, N: LongInt;
begin
  S := 'abcdef';

  Show('mid', Copy(S, 2, 3));
  Show('start', Copy(S, 1, 2));
  Show('tail', Copy(S, 6, 1));
  Show('over', Copy(S, 2, 100));
  Show('zero-index', Copy(S, 0, 2));
  Show('neg-index', Copy(S, -5, 2));
  Show('past-end', Copy(S, 7, 2));
  Show('to-end', Copy(S, 3));
  Show('to-end-past', Copy(S, 9));
  Show('zero-count', Copy(S, 1, 0));
  Show('neg-count', Copy(S, 1, -3));

  Show('literal', Copy('abcdef', 3, 2));
  Show('param', Mid(S, 4, 2));
  Show('func', Head(S));

  T := Copy(S, 2, 3);
  Show('assigned', T);
  if T = 'bcd' then
    WriteLn('compare-yes')
  else
    WriteLn('compare-no');
  if Copy(S, 1, 3) = 'abc' then
    WriteLn('inline-compare-yes')
  else
    WriteLn('inline-compare-no');

  WriteLn('len=', Length(Copy(S, 3, 10)));
  U := 'x' + Copy(S, 2, 2) + 'y';
  Show('concat', U);
  Show('two-copies', Copy(S, 1, 2) + '/' + Copy(S, 4, 3));

  { Той самий цикл, що в звіті: Index і Count - змінні. }
  T := '';
  for K := 1 to 3 do
  begin
    N := K * 2;
    T := T + Copy(S, K, N);
  end;
  Show('loop', T);
  WriteLn('loop-len=', Length(T));

  if (Copy(S, 1, 3) = 'abc') and (Copy(S, 4, 3) = 'def') then
    Halt(Length(Copy(S, 2, 4)))
  else
    Halt(9);
end.
