{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_text на емодзі.

  Емодзі - це символи поза BMP: у UTF-8 вони займають 4 байти й
  кодуються як U+1F300..U+1FAFF. Для системи на 168 гліфах їх немає
  в шрифті, але розбір мусить бути коректним: не рвати рядок, не
  плутати межі символів, не виходити за діапазон.

  Перевіряємо саме розбір і ширину, не малювання: гліфа немає, тож
  малювання дасть порожню клітинку замість емодзі.

  Запуск: vy_text_emoji_selftest --selftest }

program vy_text_emoji_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

var
  P: LongInt;
  Cp, W1, W2, W3: LongInt;
  Grin, Party, Heart: string;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_emoji_selftest --selftest');
    Halt(2);
  end;

  { 😀 U+1F600, 🎉 U+1F389, ❤ U+2764 (у BMP, 3 байти) }
  Grin := #$F0#$9F#$98#$80;
  Party := #$F0#$9F#$8E#$89;
  Heart := #$E2#$9D#$A4;

  WriteLn('== Розбір 4-байтових послідовностей ==');

  P := 1;
  Cp := NextCodePoint(Grin, P);
  Check('😀 дає U+1F600', Cp = $1F600, Format('$%x', [Cp]));
  Check('після 😀 позиція = 5', P = 5, Format('%d', [P]));

  P := 1;
  Cp := NextCodePoint(Party, P);
  Check('🎉 дає U+1F389', Cp = $1F389, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(Heart, P);
  Check('❤ дає U+2764', Cp = $2764, Format('$%x', [Cp]));

  WriteLn('== Гліфів немає, але ширина рахується ==');

  Check('😀 без гліфа', not HasGlyph($1F600));
  Check('🎉 без гліфа', not HasGlyph($1F389));

  { Ширина не адитивна: між літерами є проміжок. Тому перевіряємо
    не "вдвічі ширше", а сталий крок - це властивість, яку видно
    без знання величини проміжку. }
  W1 := TextWidth(Grin);
  W2 := TextWidth(Grin + Grin);
  W3 := TextWidth(Grin + Grin + Grin);
  Check('крок ширини сталий', (W2 - W1) = (W3 - W2),
    Format('%d, %d', [W2 - W1, W3 - W2]));
  Check('ширина зростає', (W2 > W1) and (W3 > W2),
    Format('%d %d %d', [W1, W2, W3]));

  WriteLn('== Суміш із кирилицею ==');

  { Емодзі має давати такий самий крок, як і будь-який інший символ. }
  Check('емодзі дає той самий крок, що й літера',
    (TextWidth('Я' + Grin) - TextWidth('Я')) = (W2 - W1),
    Format('%d vs %d', [TextWidth('Я' + Grin) - TextWidth('Я'), W2 - W1]));

  WriteLn('== Обірвана й хибна послідовність ==');

  P := 1;
  Cp := NextCodePoint(#$F0#$9F#$98, P);   { бракує четвертого байта }
  Check('обірвана послідовність -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$F5#$80#$80#$80, P); { $F5 поза UTF-8 }
  Check('$F5 -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$ED#$A0#$80, P);   { сурогат U+D800 }
  Check('сурогат -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
