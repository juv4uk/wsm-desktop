{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Standalone golden test for the FPC icon canvas. Run from repository root. }
program vy_icon_canvas_selftest;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, vy_icon_canvas;

const
  GoldenPath = 'ui/src/vy_icons_data.inc';
  GoldenRowsCount = 14 * 32;
  ExpectedVolume: array[0..6] of Boolean =
    (False, True, False, True, False, False, True);

type
  TGoldenRows = array[0..GoldenRowsCount - 1] of string[32];

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(Condition: Boolean; const Description: string);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Description);
  end;
end;

function IsPixelRow(const Line: string; out Value: string): Boolean;
var
  FirstQuote, LastQuote, I: LongInt;
begin
  Result := False;
  Value := '';
  FirstQuote := Pos(#39, Line);
  LastQuote := LastDelimiter(#39, Line);
  if (FirstQuote = 0) or (LastQuote <= FirstQuote) then
    Exit;
  Value := Copy(Line, FirstQuote + 1, LastQuote - FirstQuote - 1);
  if Length(Value) <> 32 then
    Exit;
  for I := 1 to 32 do
    if not (Value[I] in ['#', '.', ' ']) then
      Exit;
  Result := True;
end;

function LoadGoldenRows(out Rows: TGoldenRows): LongInt;
var
  Lines: TStringList;
  I, Count: LongInt;
  Candidate: string;
begin
  Result := -1;
  if not FileExists(GoldenPath) then
  begin
    WriteLn('FAIL: не знайдено еталон ', GoldenPath);
    Exit;
  end;

  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(GoldenPath);
    Count := 0;
    for I := 0 to Lines.Count - 1 do
      if IsPixelRow(Lines[I], Candidate) then
      begin
        if Count >= GoldenRowsCount then
        begin
          WriteLn('FAIL: еталон містить більше ніж ', GoldenRowsCount,
            ' рядків пікселів');
          Exit;
        end;
        Rows[Count] := Candidate;
        Inc(Count);
      end;
    Result := Count;
  finally
    Lines.Free;
  end;
end;

procedure TestGoldenPixels;
var
  Flat, Mixed: TIconArtSet;
  VolumeMask: TIconVolumeMask;
  Golden: TGoldenRows;
  Count, IconIndex, Y, GoldenIndex, Different: LongInt;
begin
  Count := LoadGoldenRows(Golden);
  Check(Count = GoldenRowsCount,
    'еталон містить рівно 14 наборів по 32 рядки');
  if Count <> GoldenRowsCount then
    Exit;

  BuildIconArt(Flat, Mixed, VolumeMask);
  for IconIndex := 0 to IconCanvasCount - 1 do
  begin
    Check(IconCanvasName(IconIndex) <> '',
      'каталог має назву для значка ' + IntToStr(IconIndex));
    Check(VolumeMask[IconIndex] = ExpectedVolume[IconIndex],
      'політика об''ємного дизерингу для ' +
      IconCanvasName(IconIndex));

    Different := 0;
    for Y := 0 to 31 do
    begin
      GoldenIndex := IconIndex * 32 + Y;
      Check(Flat[IconIndex][Y] = Golden[GoldenIndex],
        'плаский еталон: ' + IconCanvasName(IconIndex) +
        ', рядок ' + IntToStr(Y));

      GoldenIndex := (IconCanvasCount + IconIndex) * 32 + Y;
      Check(Mixed[IconIndex][Y] = Golden[GoldenIndex],
        'змішаний еталон: ' + IconCanvasName(IconIndex) +
        ', рядок ' + IntToStr(Y));

      if Flat[IconIndex][Y] <> Mixed[IconIndex][Y] then
        Inc(Different);
    end;

    if ExpectedVolume[IconIndex] then
      Check(Different > 0,
        'об''ємний значок має окремий змішаний шар: ' +
        IconCanvasName(IconIndex))
    else
      Check(Different = 0,
        'плаский значок не змінюється у змішаному режимі: ' +
        IconCanvasName(IconIndex));
  end;
end;

procedure TestRoundToEven;
begin
  Check(IconRoundEvenForTest(2.5) = 2, 'round(2.5) = 2');
  Check(IconRoundEvenForTest(3.5) = 4, 'round(3.5) = 4');
  Check(IconRoundEvenForTest(-2.5) = -2, 'round(-2.5) = -2');
  Check(IconRoundEvenForTest(-3.5) = -4, 'round(-3.5) = -4');
end;

begin
  TestRoundToEven;
  TestGoldenPixels;
  WriteLn('FPC icon canvas: ', Checks, ' перевірок, ',
    Failures, ' провалів');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
