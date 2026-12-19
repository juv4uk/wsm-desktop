{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_text на емодз╕.

  Емодз╕ - це символи поза BMP: у UTF-8 вони займають 4 байти й
  кодуються як U+1F300..U+1FAFF. Для системи на 168 гл╕фах ╖х нема╓
  в шрифт╕, але розб╕р мусить бути коректним: не рвати рядок, не
  плутати меж╕ символ╕в, не виходити за д╕апазон.

  Перев╕ря╓мо саме розб╕р ╕ ширину, не малювання: гл╕фа нема╓, тож
  малювання дасть порожню кл╕тинку зам╕сть емодз╕.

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

  { :) U+1F600, * U+1F389, <3 U+2764 (у BMP, 3 байти) }
  Grin := #$F0#$9F#$98#$80;
  Party := #$F0#$9F#$8E#$89;
  Heart := #$E2#$9D#$A4;

  WriteLn('== Розб╕р 4-байтових посл╕довностей ==');

  P := 1;
  Cp := NextCodePoint(Grin, P);
  Check(':) да╓ U+1F600', Cp = $1F600, Format('$%x', [Cp]));
  Check('п╕сля :) позиц╕я = 5', P = 5, Format('%d', [P]));

  P := 1;
  Cp := NextCodePoint(Party, P);
  Check('* да╓ U+1F389', Cp = $1F389, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(Heart, P);
  Check('<3 да╓ U+2764', Cp = $2764, Format('$%x', [Cp]));

  WriteLn('== Гл╕ф╕в нема╓, але ширина раху╓ться ==');

  Check(':) без гл╕фа', not HasGlyph($1F600));
  Check('* без гл╕фа', not HasGlyph($1F389));

  { Ширина не адитивна: м╕ж л╕терами ╓ пром╕жок. Тому перев╕ря╓мо
    не "вдв╕ч╕ ширше", а сталий крок - це властив╕сть, яку видно
    без знання величини пром╕жку. }
  W1 := TextWidth(Grin);
  W2 := TextWidth(Grin + Grin);
  W3 := TextWidth(Grin + Grin + Grin);
  Check('крок ширини сталий', (W2 - W1) = (W3 - W2),
    Format('%d, %d', [W2 - W1, W3 - W2]));
  Check('ширина зроста╓', (W2 > W1) and (W3 > W2),
    Format('%d %d %d', [W1, W2, W3]));

  WriteLn('== Сум╕ш ╕з кирилицею ==');

  { Емодз╕ ма╓ давати такий самий крок, як ╕ будь-який ╕нший символ. }
  Check('емодз╕ да╓ той самий крок, що й л╕тера',
    (TextWidth('Я' + Grin) - TextWidth('Я')) = (W2 - W1),
    Format('%d vs %d', [TextWidth('Я' + Grin) - TextWidth('Я'), W2 - W1]));

  WriteLn('== Об╕рвана й хибна посл╕довн╕сть ==');

  P := 1;
  Cp := NextCodePoint(#$F0#$9F#$98, P);   { браку╓ четвертого байта }
  Check('об╕рвана посл╕довн╕сть -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$F5#$80#$80#$80, P); { $F5 поза UTF-8 }
  Check('$F5 -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$ED#$A0#$80, P);   { сурогат U+D800 }
  Check('сурогат -> U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
