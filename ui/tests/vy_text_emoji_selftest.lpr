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
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_emoji_selftest --selftest');
    Halt(2);
  end;

  { ? U+1F600, ? U+1F389, ? U+2764 (у BMP, 3 байти) }
  Grin := #$F0#$9F#$98#$80;
  Party := #$F0#$9F#$8E#$89;
  Heart := #$E2#$9D#$A4;

  WriteLn('== '#$F2#$CF#$DA#$C2#$A6#$D2' 4-'#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$C8' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$CF#$D3#$D4#$C5#$CA' ==');

  P := 1;
  Cp := NextCodePoint(Grin, P);
  Check(#$3F' '#$C4#$C1#$A4' U+1F600', Cp = $1F600, Format('$%x', [Cp]));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$3F' '#$D0#$CF#$DA#$C9#$C3#$A6#$D1' = 5', P = 5, Format('%d', [P]));

  P := 1;
  Cp := NextCodePoint(Party, P);
  Check(#$3F' '#$C4#$C1#$A4' U+1F389', Cp = $1F389, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(Heart, P);
  Check(#$3F' '#$C4#$C1#$A4' U+2764', Cp = $2764, Format('$%x', [Cp]));

  WriteLn('== '#$E7#$CC#$A6#$C6#$A6#$D7' '#$CE#$C5#$CD#$C1#$A4', '#$C1#$CC#$C5' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1' ==');

  Check(#$3F' '#$C2#$C5#$DA' '#$C7#$CC#$A6#$C6#$C1, not HasGlyph($1F600));
  Check(#$3F' '#$C2#$C5#$DA' '#$C7#$CC#$A6#$C6#$C1, not HasGlyph($1F389));

  { Ширина не адитивна: м╕ж л╕терами ╓ пром╕жок. Тому перев╕ря╓мо
    не "вдв╕ч╕ ширше", а сталий крок - це властив╕сть, яку видно
    без знання величини пром╕жку. }
  W1 := TextWidth(Grin);
  W2 := TextWidth(Grin + Grin);
  W3 := TextWidth(Grin + Grin + Grin);
  Check(#$CB#$D2#$CF#$CB' '#$DB#$C9#$D2#$C9#$CE#$C9' '#$D3#$D4#$C1#$CC#$C9#$CA, (W2 - W1) = (W3 - W2),
    Format('%d, %d', [W2 - W1, W3 - W2]));
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$DA#$D2#$CF#$D3#$D4#$C1#$A4, (W2 > W1) and (W3 > W2),
    Format('%d %d %d', [W1, W2, W3]));

  WriteLn('== '#$F3#$D5#$CD#$A6#$DB' '#$A6#$DA' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$C5#$C0' ==');

  { Емодз╕ ма╓ давати такий самий крок, як ╕ будь-який ╕нший символ. }
  Check(#$C5#$CD#$CF#$C4#$DA#$A6' '#$C4#$C1#$A4' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$CB#$D2#$CF#$CB', '#$DD#$CF' '#$CA' '#$CC#$A6#$D4#$C5#$D2#$C1,
    (TextWidth(#$F1 + Grin) - TextWidth(#$F1)) = (W2 - W1),
    Format('%d vs %d', [TextWidth(#$F1 + Grin) - TextWidth(#$F1), W2 - W1]));

  WriteLn('== '#$EF#$C2#$A6#$D2#$D7#$C1#$CE#$C1' '#$CA' '#$C8#$C9#$C2#$CE#$C1' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8' ==');

  P := 1;
  Cp := NextCodePoint(#$F0#$9F#$98, P);   { браку╓ четвертого байта }
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C1' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8' '#$2D#$3E' U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$F5#$80#$80#$80, P); { $F5 поза UTF-8 }
  Check('$F5 '#$2D#$3E' U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  P := 1;
  Cp := NextCodePoint(#$ED#$A0#$80, P);   { сурогат U+D800 }
  Check(#$D3#$D5#$D2#$CF#$C7#$C1#$D4' '#$2D#$3E' U+FFFD', Cp = $FFFD, Format('$%x', [Cp]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
