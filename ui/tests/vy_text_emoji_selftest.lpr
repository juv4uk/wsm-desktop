{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест явного UTF-8 декодера для символів поза KOI8-U.
  KOI8-U і UTF-8 мають різні явні межі; цей тест перевіряє саме UTF-8. }

program vy_text_emoji_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_text, vy_utf8;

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

procedure MarkUtf8(var S: RawByteString);
begin
  SetCodePage(S, 65001, False);
end;

function Utf8Width(const S: RawByteString): LongInt;
var
  P: LongInt;
begin
  Result := 0;
  P := 1;
  while P <= Length(S) do
    Result := Result + GlyphW(NextUtf8CodePoint(S, P)) + GlyphGap;
  if Result > 0 then
    Dec(Result, GlyphGap);
end;

var
  P: LongInt;
  Cp, W1, W2, W3: LongInt;
  Grin, Party, Heart, Utf8Cyrillic, Utf8Mixed, Invalid: RawByteString;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Usage: vy_text_emoji_selftest --selftest');
    Halt(2);
  end;

  Grin := #$F0#$9F#$98#$80;
  Party := #$F0#$9F#$8E#$89;
  Heart := #$E2#$9D#$A4;
  MarkUtf8(Grin);
  MarkUtf8(Party);
  MarkUtf8(Heart);
  Check('UTF-8 fixture explicitly marked CP65001',
    (StringCodePage(Grin) = 65001) and
    (StringCodePage(Party) = 65001) and
    (StringCodePage(Heart) = 65001));

  WriteLn('== UTF-8 supplementary and BMP code points ==');

  P := 1;
  Cp := NextUtf8CodePoint(Grin, P);
  Check('U+1F600 decoded', Cp = $1F600, Format('$%x', [Cp]));
  Check('four-byte sequence advances to byte 5', P = 5, Format('%d', [P]));

  P := 1;
  Cp := NextUtf8CodePoint(Party, P);
  Check('U+1F389 decoded', Cp = $1F389, Format('$%x', [Cp]));

  P := 1;
  Cp := NextUtf8CodePoint(Heart, P);
  Check('U+2764 decoded', Cp = $2764, Format('$%x', [Cp]));

  WriteLn('== Missing glyphs still have a safe width ==');

  Check('U+1F600 has no bitmap glyph', not HasGlyph($1F600));
  Check('U+1F389 has no bitmap glyph', not HasGlyph($1F389));

  W1 := Utf8Width(Grin);
  W2 := Utf8Width(Grin + Grin);
  W3 := Utf8Width(Grin + Grin + Grin);
  Check('UTF-8 width step is stable', (W2 - W1) = (W3 - W2),
    Format('%d, %d', [W2 - W1, W3 - W2]));
  Check('UTF-8 width grows', (W2 > W1) and (W3 > W2),
    Format('%d %d %d', [W1, W2, W3]));

  WriteLn('== Mixed UTF-8 Cyrillic and supplementary character ==');

  Utf8Cyrillic := #$D0#$AF;
  MarkUtf8(Utf8Cyrillic);
  Utf8Mixed := Utf8Cyrillic + Grin;
  MarkUtf8(Utf8Mixed);
  Check('UTF-8 emoji adds one glyph-width step',
    (Utf8Width(Utf8Mixed) - Utf8Width(Utf8Cyrillic)) = (W2 - W1),
    Format('%d vs %d',
      [Utf8Width(Utf8Mixed) - Utf8Width(Utf8Cyrillic), W2 - W1]));

  Check('TextWidthUtf8 follows explicit UTF-8 API',
    TextWidthUtf8(Utf8Mixed) = Utf8Width(Utf8Mixed));

  WriteLn('== Truncated and malformed UTF-8 ==');

  Invalid := #$F0#$9F#$98;
  MarkUtf8(Invalid);
  P := 1;
  Cp := NextUtf8CodePoint(Invalid, P);
  Check('truncated sequence returns U+FFFD', Cp = $FFFD,
    Format('$%x', [Cp]));
  Check('truncated sequence advances past input', P = Length(Invalid) + 1,
    Format('%d', [P]));

  Invalid := #$F5#$80#$80#$80;
  MarkUtf8(Invalid);
  P := 1;
  Cp := NextUtf8CodePoint(Invalid, P);
  Check('F5 out of range returns U+FFFD', Cp = $FFFD,
    Format('$%x', [Cp]));

  Invalid := #$ED#$A0#$80;
  MarkUtf8(Invalid);
  P := 1;
  Cp := NextUtf8CodePoint(Invalid, P);
  Check('surrogate returns U+FFFD', Cp = $FFFD,
    Format('$%x', [Cp]));

  Invalid := #$E2#$28#$A1;
  MarkUtf8(Invalid);
  P := 1;
  Cp := NextUtf8CodePoint(Invalid, P);
  Check('bad continuation returns U+FFFD', Cp = $FFFD,
    Format('$%x', [Cp]));
  Check('bad continuation consumes only the lead byte', P = 2,
    Format('%d', [P]));

  { Байтовий шлях KOI8-U тепер окремий: NextCodePoint - це UTF-8, а
    клітинкова сітка читає байти через NextByteCodePoint. }
  Invalid := #$F0#$D2;
  SetCodePage(Invalid, 65001, False);
  P := 1;
  Cp := NextByteCodePoint(Invalid, P);
  Check('KOI8-U bytes decode one byte at a time', Cp = Koi8UToUnicode($F0),
    Format('$%x', [Cp]));
  Check('KOI8-U advances by one byte', P = 2, Format('%d', [P]));

  WriteLn;
  WriteLn(Format('Checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('RESULT: FAIL');
    Halt(1);
  end;
  WriteLn('RESULT: OK');
end.
