{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  П╕ксельний шрифт "Вишнева" (#948): формат, повнота абетки, актуальн╕сть генерац╕╖;
  чистий FPC (зам╕ню╓ tests/test_ui_font.py).
  Запуск: font_selftest <кор╕нь репозитор╕ю>
}
program font_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check('згенерований vy_fontdata.pas актуальний',
        FontRender(Glyphs) = ReadAll(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas'));

  Missing := 0;
  for I := 0 to 32 do
  begin
    if not Has(UkLower[I]) then Inc(Missing);
    if not Has(UkUpper[I]) then Inc(Missing);
  end;
  Check('уся укра╖нська абетка ╓ (33 малих ╕ 33 великих)', Missing = 0);
  Check('апостроф у трьох написаннях', Has($27) and Has($2019) and Has($2BC));

  Ok := Has($FFFD);
  for I := Ord('A') to Ord('Z') do Ok := Ok and Has(I) and Has(I + 32);
  for I := Ord('0') to Ord('9') do Ok := Ok and Has(I);
  Check('латиниця, цифри й л╕тера-зам╕на', Ok);
  Ok := True;
  for I := $20 to $7E do Ok := Ok and Has(I);
  Check('увесь друкований ASCII ╓ (IDE fp використову╓ вс╕ знаки)', Ok);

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
  Check('кожна видима л╕тера ма╓ п╕ксел╕ й вм╕щу╓ться в ком╕рку', Ok);

  Distinct := True;
  for I := 0 to 32 do
    All[I] := UkLower[I];
  for I := 0 to 32 do
    All[33 + I] := UkUpper[I];
  for I := 0 to 65 do
    for J := I + 1 to 65 do
      if SameShape(Gl(All[I]), Gl(All[J])) then Distinct := False;
  Check('укра╖нськ╕ л╕тери мають р╕зн╕ форми (повтор означа╓ помилку коп╕ювання)', Distinct);

  Check('╖ ма╓ крапки зверху, ╕ та ╖, г та ╜, е та ╓ р╕зн╕',
        (Gl($457).Width = 3) and (Gl($457).Data[0] = $A0) and (not SameShape(Gl($456), Gl($457))) and
        (not SameShape(Gl($433), Gl($491))) and (not SameShape(Gl($435), Gl($454))));
  Check('латинськ╕ дв╕йники мають кирил╕чну форму',
        SameShape(Gl(Ord('A')), Gl($410)) and SameShape(Gl(Ord('o')), Gl($43E)));
  Check('велик╕ л╕тери не торкаються рядк╕в виносних елемент╕в, р ╕ у ╖х мають, мала не вища за x-висоту',
        (Gl($41F).Data[7] = 0) and (Gl($41F).Data[8] = 0) and
        ((Gl($440).Data[7] or Gl($440).Data[8]) <> 0) and ((Gl($443).Data[7] or Gl($443).Data[8]) <> 0) and
        (Gl($430).Data[0] = 0) and (Gl($430).Data[1] = 0));

  Check('нер╕вн╕ рядки в╕дхиляються', Rejects('U+0041 A y=0'#10'##'#10'#'#10 + Base));
  Check('зайвий символ в╕дхиля╓ться', Rejects('U+0041 A y=0'#10'#x'#10 + Base));
  Check('дубль коду в╕дхиля╓ться', Rejects('U+0041 A y=0'#10'#'#10#10'U+0041 A y=0'#10'#'#10 + Base));
  Check('псевдон╕м на в╕дсутню л╕теру в╕дхиля╓ться', Rejects('U+0041 A = U+0999'#10 + Base));
  Check('л╕тера за межею ком╕рки в╕дхиля╓ться', Rejects('U+0041 A y=8'#10'#'#10'#'#10 + Base));
  Check('завелика ширина в╕дхиля╓ться', Rejects('U+0041 A y=0'#10'#########'#10 + Base));
  Check('в╕дсутня л╕тера-зам╕на в╕дхиля╓ться', Rejects('U+0041 A y=0'#10'#'#10));
  Check('не заголовок в╕дхиля╓ться', Rejects('це не заголовок'#10 + Base));
  Tmp := FontParse('U+0042 B = U+0041'#10#10'U+0041 A y=0'#10'#'#10 + Base, ParseErr);
  Check('псевдон╕м може стояти до сво╓╖ л╕тери',
        (FontFind(Tmp, $42) >= 0) and (FontFind(Tmp, $41) >= 0) and
        SameShape(Tmp[FontFind(Tmp, $42)], Tmp[FontFind(Tmp, $41)]));
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn('використання: font_selftest <кор╕нь репозитор╕ю>');
    Halt(2);
  end;
  Run(ParamStr(1));
  if Fails = 0 then
  begin
    WriteLn('FONT_SELFTEST_OK (', Total, ' перев╕рок)');
    Halt(0);
  end;
  WriteLn('FONT_SELFTEST_FAIL: ', Fails, ' з ', Total);
  Halt(1);
end.
