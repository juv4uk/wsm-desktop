{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  П╕ксельний шрифт "Вишнева" (#948): формат, повнота абетки, актуальн╕сть генерац╕╖;
  чистий FPC (зам╕ню╓ tests/test_ui_font.py).
  Запуск: font_selftest <кор╕нь репозитор╕ю>
}
program font_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, vy_fontgen;

const
  UkLower: array[0..32] of LongInt = (
    $430, $431, $432, $433, $491, $434, $435, $454, $436, $437, $438, $456, $457, $439, $43A, $43B,
    $43C, $43D, $43E, $43F, $440, $441, $442, $443, $444, $445, $446, $447, $448, $449, $44C, $44E, $44F);
  UkUpper: array[0..32] of LongInt = (
    $410, $411, $412, $413, $490, $414, $415, $404, $416, $417, $418, $406, $407, $419, $41A, $41B,
    $41C, $41D, $41E, $41F, $420, $421, $422, $423, $424, $425, $426, $427, $428, $429, $42C, $42E, $42F);

var
  Fails, Total: LongInt;
  Glyphs: TGlyphs;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Total);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

function Has(Code: LongInt): Boolean;
begin
  Result := FontFind(Glyphs, Code) >= 0;
end;

function Gl(Code: LongInt): TGlyph;
var
  I: LongInt;
begin
  FillChar(Result, SizeOf(Result), 0);
  I := FontFind(Glyphs, Code);
  if I >= 0 then
    Result := Glyphs[I];
end;

function SameShape(const A, B: TGlyph): Boolean;
begin
  Result := (A.Width = B.Width) and CompareMem(@A.Data[0], @B.Data[0], FontCell);
end;

function Rejects(const Body: string): Boolean;
var
  E: string;
  G: TGlyphs;
begin
  G := FontParse(Body, E);
  Result := E <> '';
  if G <> nil then
    Result := True;   { ненульовий результат при помилц╕ - теж прив╕д }
end;

const
  Base = 'U+FFFD ? y=0'#10'#'#10;

procedure Run(const Root: string);
var
  I, J, Code, Rows, Missing: LongInt;
  G, H: TGlyph;
  Ok, Distinct: Boolean;
  All: array[0..65] of LongInt;
  Text, ParseErr: string;
  Tmp: TGlyphs;
begin
  Text := ReadAll(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim + 'fonts' + PathDelim + 'vyshneva.txt');
  Glyphs := FontParse(Text, ParseErr);
  Check(#$DA#$C7#$C5#$CE#$C5#$D2#$CF#$D7#$C1#$CE#$C9#$CA' vy_fontdata.pas '#$C1#$CB#$D4#$D5#$C1#$CC#$D8#$CE#$C9#$CA'',
        FontRender(Glyphs) = ReadAll(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas'));

  Missing := 0;
  for I := 0 to 32 do
  begin
    if not Has(UkLower[I]) then Inc(Missing);
    if not Has(UkUpper[I]) then Inc(Missing);
  end;
  Check(#$D5#$D3#$D1' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$C1#$C2#$C5#$D4#$CB#$C1' '#$A4' (33 '#$CD#$C1#$CC#$C9#$C8' '#$A6' 33 '#$D7#$C5#$CC#$C9#$CB#$C9#$C8')', Missing = 0);
  Check(#$C1#$D0#$CF#$D3#$D4#$D2#$CF#$C6' '#$D5' '#$D4#$D2#$D8#$CF#$C8' '#$CE#$C1#$D0#$C9#$D3#$C1#$CE#$CE#$D1#$C8'', Has($27) and Has($2019) and Has($2BC));

  Ok := Has($FFFD);
  for I := Ord('A') to Ord('Z') do Ok := Ok and Has(I) and Has(I + 32);
  for I := Ord('0') to Ord('9') do Ok := Ok and Has(I);
  Check(#$CC#$C1#$D4#$C9#$CE#$C9#$C3#$D1', '#$C3#$C9#$C6#$D2#$C9' '#$CA' '#$CC#$A6#$D4#$C5#$D2#$C1'-'#$DA#$C1#$CD#$A6#$CE#$C1'', Ok);
  Ok := True;
  for I := $20 to $7E do Ok := Ok and Has(I);
  Check(#$D5#$D7#$C5#$D3#$D8' '#$C4#$D2#$D5#$CB#$CF#$D7#$C1#$CE#$C9#$CA' ASCII '#$A4' (IDE fp '#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$CF#$D7#$D5#$A4' '#$D7#$D3#$A6' '#$DA#$CE#$C1#$CB#$C9')', Ok);

  Ok := True;
  for I := 0 to High(Glyphs) do
  begin
    G := Glyphs[I];
    if G.Code = $20 then Continue;
    Rows := 0;
    for J := 0 to FontCell - 1 do
    begin
      Rows := Rows or G.Data[J];
      if (G.Data[J] and ((1 shl (8 - G.Width)) - 1)) <> 0 then Ok := False;   { п╕ксель за шириною }
    end;
    if (Rows = 0) or (G.Width > 8) then Ok := False;
  end;
  Check(#$CB#$CF#$D6#$CE#$C1' '#$D7#$C9#$C4#$C9#$CD#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1' '#$CD#$C1#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6' '#$CA' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CB#$CF#$CD#$A6#$D2#$CB#$D5'', Ok);

  Distinct := True;
  for I := 0 to 32 do
    All[I] := UkLower[I];
  for I := 0 to 32 do
    All[33 + I] := UkUpper[I];
  for I := 0 to 65 do
    for J := I + 1 to 65 do
      if SameShape(Gl(All[I]), Gl(All[J])) then Distinct := False;
  Check(#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$D2#$A6#$DA#$CE#$A6' '#$C6#$CF#$D2#$CD#$C9' ('#$D0#$CF#$D7#$D4#$CF#$D2' '#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1')', Distinct);

  Check(#$A7' '#$CD#$C1#$A4' '#$CB#$D2#$C1#$D0#$CB#$C9' '#$DA#$D7#$C5#$D2#$C8#$D5', '#$A6' '#$D4#$C1' '#$A7', '#$C7' '#$D4#$C1' '#$AD', '#$C5' '#$D4#$C1' '#$A4' '#$D2#$A6#$DA#$CE#$A6'',
        (Gl($457).Width = 3) and (Gl($457).Data[0] = $A0) and (not SameShape(Gl($456), Gl($457))) and
        (not SameShape(Gl($433), Gl($491))) and (not SameShape(Gl($435), Gl($454))));
  Check(#$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$A6' '#$C4#$D7#$A6#$CA#$CE#$C9#$CB#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$CB#$C9#$D2#$C9#$CC#$A6#$DE#$CE#$D5' '#$C6#$CF#$D2#$CD#$D5'',
        SameShape(Gl(Ord('A')), Gl($410)) and SameShape(Gl(Ord('o')), Gl($43E)));
  Check(#$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$CE#$C5' '#$D4#$CF#$D2#$CB#$C1#$C0#$D4#$D8#$D3#$D1' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$D7#$C9#$CE#$CF#$D3#$CE#$C9#$C8' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7', '#$D2' '#$A6' '#$D5' '#$A7#$C8' '#$CD#$C1#$C0#$D4#$D8', '#$CD#$C1#$CC#$C1' '#$CE#$C5' '#$D7#$C9#$DD#$C1' '#$DA#$C1' x-'#$D7#$C9#$D3#$CF#$D4#$D5'',
        (Gl($41F).Data[7] = 0) and (Gl($41F).Data[8] = 0) and
        ((Gl($440).Data[7] or Gl($440).Data[8]) <> 0) and ((Gl($443).Data[7] or Gl($443).Data[8]) <> 0) and
        (Gl($430).Data[0] = 0) and (Gl($430).Data[1] = 0));

  Check(#$CE#$C5#$D2#$A6#$D7#$CE#$A6' '#$D2#$D1#$C4#$CB#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=0'#10'##'#10'#'#10 + Base));
  Check(#$DA#$C1#$CA#$D7#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=0'#10'#x'#10 + Base));
  Check(#$C4#$D5#$C2#$CC#$D8' '#$CB#$CF#$C4#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=0'#10'#'#10#10'U+0041 A y=0'#10'#'#10 + Base));
  Check(#$D0#$D3#$C5#$D7#$C4#$CF#$CE#$A6#$CD' '#$CE#$C1' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$C0' '#$CC#$A6#$D4#$C5#$D2#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A = U+0999'#10 + Base));
  Check(#$CC#$A6#$D4#$C5#$D2#$C1' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CB#$CF#$CD#$A6#$D2#$CB#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=8'#10'#'#10'#'#10 + Base));
  Check(#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=0'#10'#########'#10 + Base));
  Check(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D1' '#$CC#$A6#$D4#$C5#$D2#$C1'-'#$DA#$C1#$CD#$A6#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('U+0041 A y=0'#10'#'#10));
  Check(#$CE#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(#$C3#$C5' '#$CE#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB''#10 + Base));
  Tmp := FontParse('U+0042 B = U+0041'#10#10'U+0041 A y=0'#10'#'#10 + Base, ParseErr);
  Check(#$D0#$D3#$C5#$D7#$C4#$CF#$CE#$A6#$CD' '#$CD#$CF#$D6#$C5' '#$D3#$D4#$CF#$D1#$D4#$C9' '#$C4#$CF' '#$D3#$D7#$CF#$A4#$A7' '#$CC#$A6#$D4#$C5#$D2#$C9'',
        (FontFind(Tmp, $42) >= 0) and (FontFind(Tmp, $41) >= 0) and
        SameShape(Tmp[FontFind(Tmp, $42)], Tmp[FontFind(Tmp, $41)]));
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn(#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': font_selftest <'#$CB#$CF#$D2#$A6#$CE#$D8' '#$D2#$C5#$D0#$CF#$DA#$C9#$D4#$CF#$D2#$A6#$C0'>');
    Halt(2);
  end;
  Run(ParamStr(1));
  if Fails = 0 then
  begin
    WriteLn('FONT_SELFTEST_OK (', Total, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB')');
    Halt(0);
  end;
  WriteLn('FONT_SELFTEST_FAIL: ', Fails, ' '#$DA' ', Total);
  Halt(1);
end.
