{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Піксельний шрифт «Вишнева» (#948): формат, повнота абетки, актуальність генерації;
  чистий FPC (замінює tests/test_ui_font.py).
  Запуск: font_selftest <корінь репозиторію>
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

function StudyRasterValid(const Path: string): Boolean;
var
  Lines: TStringList;
  I, Row, Col, Ink, GridCount: LongInt;
  S: string;
begin
  Result := False;
  if not FileExists(Path) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Path);
    I := 0;
    GridCount := 0;
    while I < Lines.Count do
    begin
      if Trim(Lines[I]) = 'GRID 16x16' then
      begin
        Inc(GridCount);
        if GridCount <> 1 then
          Exit;
        Inc(I);
        Ink := 0;
        for Row := 0 to 15 do
        begin
          if I >= Lines.Count then
            Exit;
          S := Trim(Lines[I]);
          if Length(S) <> 16 then
            Exit;
          for Col := 1 to 16 do
          begin
            if not (S[Col] in ['#', '.']) then
              Exit;
            if S[Col] = '#' then
            begin
              Inc(Ink);
              if (Row = 0) or (Row = 15) or (Col = 1) or (Col = 16) then
                Exit;
            end;
          end;
          Inc(I);
        end;
        if (Ink < 20) or (Ink > 160) then
          Exit;
      end
      else
        Inc(I);
    end;
    Result := GridCount = 1;
  finally
    Lines.Free;
  end;
end;

function Rejects(const Body: string): Boolean;
begin
  Result := False;
  try
    FontParse(Body);
  except
    on EFontError do
      Result := True;
  end;
end;

const
  Base = 'U+FFFD ? y=0'#10'#'#10;

procedure Run(const Root: string);
var
  I, J, Code, Rows, Missing: LongInt;
  G, H: TGlyph;
  Ok, Distinct: Boolean;
  All: array[0..65] of LongInt;
  Text: string;
  Tmp: TGlyphs;
begin
  Text := ReadAll(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim + 'fonts' + PathDelim + 'vyshneva.txt');
  Glyphs := FontParse(Text);
  Check('згенерований vy_fontdata.pas актуальний',
        FontRender(Glyphs) = ReadAll(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas'));
  Check('дослідний гліф U+0437 має цілісне полотно 16×16',
        StudyRasterValid(IncludeTrailingPathDelimiter(Root) + 'ui' + PathDelim +
          'fonts' + PathDelim + 'studies' + PathDelim + 'ukrainian-ze-16x16.txt'));

  Missing := 0;
  for I := 0 to 32 do
  begin
    if not Has(UkLower[I]) then Inc(Missing);
    if not Has(UkUpper[I]) then Inc(Missing);
  end;
  Check('уся українська абетка є (33 малих і 33 великих)', Missing = 0);
  Check('апостроф у трьох написаннях', Has($27) and Has($2019) and Has($2BC));

  Ok := Has($FFFD);
  for I := Ord('A') to Ord('Z') do Ok := Ok and Has(I) and Has(I + 32);
  for I := Ord('0') to Ord('9') do Ok := Ok and Has(I);
  Check('латиниця, цифри й літера-заміна', Ok);
  Ok := True;
  for I := $20 to $7E do Ok := Ok and Has(I);
  Check('увесь друкований ASCII є (IDE fp використовує всі знаки)', Ok);

  Ok := True;
  for I := 0 to High(Glyphs) do
  begin
    G := Glyphs[I];
    if G.Code = $20 then Continue;
    Rows := 0;
    for J := 0 to FontCell - 1 do
    begin
      Rows := Rows or G.Data[J];
      if (G.Data[J] and ((1 shl (8 - G.Width)) - 1)) <> 0 then Ok := False;   { піксель за шириною }
    end;
    if (Rows = 0) or (G.Width > 8) then Ok := False;
  end;
  Check('кожна видима літера має пікселі й вміщується в комірку', Ok);

  Distinct := True;
  for I := 0 to 32 do
    All[I] := UkLower[I];
  for I := 0 to 32 do
    All[33 + I] := UkUpper[I];
  for I := 0 to 65 do
    for J := I + 1 to 65 do
      if SameShape(Gl(All[I]), Gl(All[J])) then Distinct := False;
  Check('українські літери мають різні форми (повтор означає помилку копіювання)', Distinct);

  Check('ї має крапки зверху, і та ї, г та ґ, е та є різні',
        (Gl($457).Width = 3) and (Gl($457).Data[0] = $A0) and (not SameShape(Gl($456), Gl($457))) and
        (not SameShape(Gl($433), Gl($491))) and (not SameShape(Gl($435), Gl($454))));
  Check('латинські двійники мають кирилічну форму',
        SameShape(Gl(Ord('A')), Gl($410)) and SameShape(Gl(Ord('o')), Gl($43E)));
  Check('великі літери не торкаються рядків виносних елементів, р і у їх мають, мала не вища за x-висоту',
        (Gl($41F).Data[7] = 0) and (Gl($41F).Data[8] = 0) and
        ((Gl($440).Data[7] or Gl($440).Data[8]) <> 0) and ((Gl($443).Data[7] or Gl($443).Data[8]) <> 0) and
        (Gl($430).Data[0] = 0) and (Gl($430).Data[1] = 0));

  Check('нерівні рядки відхиляються', Rejects('U+0041 A y=0'#10'##'#10'#'#10 + Base));
  Check('зайвий символ відхиляється', Rejects('U+0041 A y=0'#10'#x'#10 + Base));
  Check('дубль коду відхиляється', Rejects('U+0041 A y=0'#10'#'#10#10'U+0041 A y=0'#10'#'#10 + Base));
  Check('псевдонім на відсутню літеру відхиляється', Rejects('U+0041 A = U+0999'#10 + Base));
  Check('літера за межею комірки відхиляється', Rejects('U+0041 A y=8'#10'#'#10'#'#10 + Base));
  Check('завелика ширина відхиляється', Rejects('U+0041 A y=0'#10'#########'#10 + Base));
  Check('відсутня літера-заміна відхиляється', Rejects('U+0041 A y=0'#10'#'#10));
  Check('не заголовок відхиляється', Rejects('це не заголовок'#10 + Base));
  Tmp := FontParse('U+0042 B = U+0041'#10#10'U+0041 A y=0'#10'#'#10 + Base);
  Check('псевдонім може стояти до своєї літери',
        (FontFind(Tmp, $42) >= 0) and (FontFind(Tmp, $41) >= 0) and
        SameShape(Tmp[FontFind(Tmp, $42)], Tmp[FontFind(Tmp, $41)]));
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn('використання: font_selftest <корінь репозиторію>');
    Halt(2);
  end;
  Run(ParamStr(1));
  if Fails = 0 then
  begin
    WriteLn('FONT_SELFTEST_OK (', Total, ' перевірок)');
    Halt(0);
  end;
  WriteLn('FONT_SELFTEST_FAIL: ', Fails, ' з ', Total);
  Halt(1);
end.
