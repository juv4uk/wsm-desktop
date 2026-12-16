{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{
  Нативний FPC-генератор двох наборів авторських значків Вишні.
  Генерує ui/src/vy_icons_data.inc; --check перевіряє байтову тотожність,
  --selftest перевіряє розмір, алфавіт і політику об'ємного дизерингу.
}
program gen_icons;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  Classes, SysUtils, Math;

const
  N = 32;
  IconCount = 7;
  ExpectedIconNames: array[0..IconCount - 1] of AnsiString = (
    'Командер', 'Налаштування', 'Диспетчер', 'Зерно',
    'Щиток', 'Інсталятор', 'Вишня'
  );
  DitherPolicy: array[0..IconCount - 1] of Boolean =
    (False, True, False, True, False, False, True);
  Bayer8: array[0..7, 0..7] of Byte = (
    (0, 32, 8, 40, 2, 34, 10, 42),
    (48, 16, 56, 24, 50, 18, 58, 26),
    (12, 44, 4, 36, 14, 46, 6, 38),
    (60, 28, 52, 20, 62, 30, 54, 22),
    (3, 35, 11, 43, 1, 33, 9, 41),
    (51, 19, 59, 27, 49, 17, 57, 25),
    (15, 47, 7, 39, 13, 45, 5, 37),
    (63, 31, 55, 23, 61, 29, 53, 21)
  );

type
  TMask = array[0..N - 1, 0..N - 1] of Boolean;
  TCanvas = record
    Fill: TMask;
    Ink: TMask;
    Hole: TMask;
  end;
  TIconRows = array[0..N - 1] of AnsiString;
  TIconArt = record
    Name: AnsiString;
    Rows: TIconRows;
  end;
  TIconSet = array[0..IconCount - 1] of TIconArt;
  TBlob = record
    CX, CY, Radius: Double;
  end;
  TBlobArray = array of TBlob;

var
  FlatArts, MixedArts: TIconSet;
  Generated: RawByteString;
  OutputPath: string;

procedure CanvasInit(out C: TCanvas);
begin
  FillChar(C, SizeOf(C), 0);
end;

procedure RectFill(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) then
        C.Fill[Y, X] := True;
end;

procedure DiskFill(var C: TCanvas; CX, CY, Radius: LongInt);
var
  X, Y: LongInt;
begin
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
      if Sqr(X - CX) + Sqr(Y - CY) <= Sqr(Radius) then
        C.Fill[Y, X] := True;
end;

procedure PlotLine(var Target: TMask; X0, Y0, X1, Y1: LongInt);
var
  Steps, I, X, Y: LongInt;
begin
  Steps := Max(Max(Abs(X1 - X0), Abs(Y1 - Y0)), 1);
  for I := 0 to Steps do
  begin
    X := Round(X0 + (X1 - X0) * I / Steps);
    Y := Round(Y0 + (Y1 - Y0) * I / Steps);
    if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) then
      Target[Y, X] := True;
  end;
end;

procedure InkLine(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
begin
  PlotLine(C.Ink, X0, Y0, X1, Y1);
end;

procedure HLine(var C: TCanvas; X0, X1, Y: LongInt);
begin
  InkLine(C, X0, Y, X1, Y);
end;

procedure VLine(var C: TCanvas; X, Y0, Y1: LongInt);
begin
  InkLine(C, X, Y0, X, Y1);
end;

procedure InkRect(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) then
        C.Ink[Y, X] := True;
end;

function RenderCanvas(const C: TCanvas): TIconRows;
var
  X, Y, DX, DY, NX, NY: LongInt;
  Edge: Boolean;
  Ch: AnsiChar;
begin
  for Y := 0 to N - 1 do
  begin
    Result[Y] := '';
    for X := 0 to N - 1 do
    begin
      if not C.Fill[Y, X] then
      begin
        if C.Ink[Y, X] then Ch := '#' else Ch := ' ';
      end
      else
      begin
        Edge := False;
        for DX := -1 to 1 do
          for DY := -1 to 1 do
            if Abs(DX) + Abs(DY) = 1 then
            begin
              NX := X + DX;
              NY := Y + DY;
              if (NX < 0) or (NX >= N) or (NY < 0) or (NY >= N) then
                Edge := True
              else if not C.Fill[NY, NX] then
                Edge := True;
            end;
        if C.Hole[Y, X] then
          Ch := '.'
        else if Edge or C.Ink[Y, X] then
          Ch := '#'
        else
          Ch := '.';
      end;
      Result[Y] := Result[Y] + Ch;
    end;
  end;
end;

procedure DrawCommander(out C: TCanvas);
var
  X, I, Y: LongInt;
begin
  CanvasInit(C);
  RectFill(C, 2, 4, 29, 27);
  InkRect(C, 3, 5, 28, 8);
  X := 5;
  while X < 27 do
  begin
    C.Hole[6, X] := True;
    Inc(X, 3);
  end;
  VLine(C, 15, 9, 26);
  VLine(C, 16, 9, 26);
  I := 0;
  Y := 11;
  while Y <= 23 do
  begin
    if I mod 2 = 0 then HLine(C, 5, 12, Y)
    else HLine(C, 5, 9, Y);
    case I mod 3 of
      0: HLine(C, 19, 27, Y);
      1: HLine(C, 19, 25, Y);
      2: HLine(C, 19, 23, Y);
    end;
    Inc(I);
    Inc(Y, 3);
  end;
  InkRect(C, 4, 11, 6, 13);
end;

procedure DrawSettings(out C: TCanvas);
var
  X, Y: LongInt;
  DX, DY, R, Theta, Limit: Double;
begin
  CanvasInit(C);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 15.5;
      R := Hypot(DX, DY);
      Theta := ArcTan2(DY, DX);
      Limit := 10.5;
      if Sin(8 * Theta) > 0 then
        Limit := Limit + 3.0;
      if R <= Limit then
        C.Fill[Y, X] := True;
      if R <= 4.2 then
        C.Fill[Y, X] := False;
    end;
end;

procedure DrawTaskMgr(out C: TCanvas);
const
  Heights: array[0..5] of LongInt = (6, 11, 8, 14, 10, 16);
var
  X, I: LongInt;
begin
  CanvasInit(C);
  RectFill(C, 2, 3, 29, 28);
  InkRect(C, 3, 4, 28, 7);
  HLine(C, 5, 26, 25);
  for I := 0 to High(Heights) do
  begin
    X := 5 + I * 4;
    InkRect(C, X, 24 - Heights[I], X + 2, 24);
  end;
  X := 5;
  while X < 27 do
  begin
    C.Hole[5, X] := True;
    Inc(X, 2);
  end;
end;

procedure DrawSeed(out C: TCanvas);
var
  X, Y: LongInt;
  DX, DY, U, V, A, CA, SA: Double;
begin
  CanvasInit(C);
  A := DegToRad(-20);
  CA := Cos(A);
  SA := Sin(A);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 20.0;
      U := DX * CA + DY * SA;
      V := -DX * SA + DY * CA;
      if Sqr(U / 11.0) + Sqr(V / 6.2) <= 1.0 then
        C.Fill[Y, X] := True;
    end;
  InkLine(C, 8, 22, 23, 17);
  InkLine(C, 15, 17, 15, 7);
  InkLine(C, 15, 7, 11, 5);
  InkLine(C, 15, 7, 19, 5);
  InkLine(C, 11, 5, 11, 7);
  InkLine(C, 19, 5, 19, 7);
  InkLine(C, 3, 5, 5, 5); InkLine(C, 4, 4, 4, 6);
  InkLine(C, 26, 8, 28, 8); InkLine(C, 27, 7, 27, 9);
  InkLine(C, 26, 28, 28, 28); InkLine(C, 27, 27, 27, 29);
  InkLine(C, 3, 27, 5, 27); InkLine(C, 4, 26, 4, 28);
end;

procedure DrawCherry(out C: TCanvas);
var
  X, Y: LongInt;
begin
  CanvasInit(C);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      if Sqr(X - 10.0) + Sqr(Y - 20.0) <= Sqr(6.6) then
        C.Fill[Y, X] := True;
      if Sqr(X - 21.0) + Sqr(Y - 23.0) <= Sqr(6.0) then
        C.Fill[Y, X] := True;
    end;
  InkLine(C, 10, 13, 16, 6);
  InkLine(C, 21, 17, 16, 6);
  InkLine(C, 16, 6, 16, 3);
  InkLine(C, 16, 7, 20, 4);
  InkLine(C, 20, 4, 25, 6);
  InkLine(C, 25, 6, 26, 10);
  InkLine(C, 26, 10, 22, 11);
  InkLine(C, 22, 11, 17, 9);
  InkLine(C, 17, 9, 16, 7);
  InkLine(C, 18, 7, 22, 8);
end;

procedure DrawDash(out C: TCanvas);
var
  I, X, Y: LongInt;
  A: Double;
begin
  CanvasInit(C);
  RectFill(C, 2, 3, 29, 28);
  InkRect(C, 3, 4, 28, 7);
  X := 5;
  while X < 27 do
  begin
    C.Hole[5, X] := True;
    Inc(X, 2);
  end;
  for I := 0 to 180 do
    if I mod 6 = 0 then
    begin
      A := DegToRad(180 - I);
      X := Round(15.5 + 12.0 * Cos(A));
      Y := Round(24.0 - 12.0 * Sin(A));
      if (Y >= 9) and (X >= 0) and (X < N) and (Y < N) then
        C.Ink[Y, X] := True;
    end;
  for I := 0 to 180 do
    if I mod 45 = 0 then
    begin
      A := DegToRad(180 - I);
      InkLine(C,
        Round(15.5 + 9.0 * Cos(A)), Round(24.0 - 9.0 * Sin(A)),
        Round(15.5 + 12.0 * Cos(A)), Round(24.0 - 12.0 * Sin(A)));
    end;
  InkLine(C, 15, 24, 21, 14);
  InkRect(C, 14, 23, 17, 25);
  HLine(C, 4, 27, 26);
end;

procedure DrawInstaller(out C: TCanvas);
var
  I: LongInt;
begin
  CanvasInit(C);
  RectFill(C, 2, 20, 29, 28);
  InkRect(C, 3, 21, 28, 22);
  C.Hole[25, 6] := True;
  C.Hole[25, 7] := True;
  HLine(C, 11, 26, 25);
  InkRect(C, 13, 3, 18, 11);
  for I := 0 to 7 do
    InkRect(C, 8 + I, 12 + I, 23 - I, 12 + I);
end;

function Bayer(X, Y: LongInt): Double;
begin
  Result := (Bayer8[Y mod 8, X mod 8] + 0.5) / 64.0;
end;

procedure ApplyTableShadow(const C: TCanvas; var Rows: TIconRows);
var
  X, Y, SX, SY: LongInt;
begin
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
      if Rows[Y][X + 1] = ' ' then
      begin
        SX := X - 2;
        SY := Y - 2;
        if (SX >= 0) and (SX < N) and (SY >= 0) and (SY < N) and
           C.Fill[SY, SX] and (((X + Y) mod 2) = 0) then
          Rows[Y][X + 1] := '#';
      end;
end;

function SphereMask(const C: TCanvas; const BaseRows: TIconRows;
  const Blobs: array of TBlob; Bias, LightSpot: Double): TIconRows;
var
  X, Y, I: LongInt;
  DX, DY, R, NL, RR, D: Double;
begin
  Result := BaseRows;
  for I := Low(Blobs) to High(Blobs) do
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
        if BaseRows[Y][X + 1] = '.' then
        begin
          DX := X - Blobs[I].CX;
          DY := Y - Blobs[I].CY;
          R := Blobs[I].Radius;
          if Sqr(DX) + Sqr(DY) <= Sqr(R + 0.7) then
          begin
            NL := (-DX - DY) / (1.414 * R);
            RR := Hypot(DX, DY) / R;
            D := Bias - 0.8 * NL + 0.3 * RR;
            if Sqr(X - (Blobs[I].CX - R * 0.38)) +
               Sqr(Y - (Blobs[I].CY - R * 0.38)) <= Sqr(R * LightSpot) then
              D := -1;
            if D > Bayer(X, Y) then
              Result[Y][X + 1] := '#'
            else
              Result[Y][X + 1] := '.';
          end;
        end;
  ApplyTableShadow(C, Result);
end;

procedure BuildIconCanvas(Index: LongInt; out Name: AnsiString; out C: TCanvas);
begin
  case Index of
    0: begin Name := 'Командер'; DrawCommander(C); end;
    1: begin Name := 'Налаштування'; DrawSettings(C); end;
    2: begin Name := 'Диспетчер'; DrawTaskMgr(C); end;
    3: begin Name := 'Зерно'; DrawSeed(C); end;
    4: begin Name := 'Щиток'; DrawDash(C); end;
    5: begin Name := 'Інсталятор'; DrawInstaller(C); end;
    6: begin Name := 'Вишня'; DrawCherry(C); end;
  end;
end;

procedure BuildAll;
var
  I: LongInt;
  C: TCanvas;
  Name: AnsiString;
  Blobs: TBlobArray;
begin
  for I := 0 to IconCount - 1 do
  begin
    BuildIconCanvas(I, Name, C);
    FlatArts[I].Name := Name;
    FlatArts[I].Rows := RenderCanvas(C);
    MixedArts[I] := FlatArts[I];
    case I of
      1:
        begin
          SetLength(Blobs, 1);
          Blobs[0].CX := 15.5; Blobs[0].CY := 15.5; Blobs[0].Radius := 14.0;
          MixedArts[I].Rows := SphereMask(C, FlatArts[I].Rows, Blobs, 0.30, 0.24);
        end;
      3:
        begin
          SetLength(Blobs, 1);
          Blobs[0].CX := 15.5; Blobs[0].CY := 20.0; Blobs[0].Radius := 11.5;
          MixedArts[I].Rows := SphereMask(C, FlatArts[I].Rows, Blobs, 0.5, 0.24);
        end;
      6:
        begin
          SetLength(Blobs, 2);
          Blobs[0].CX := 10.0; Blobs[0].CY := 20.0; Blobs[0].Radius := 6.6;
          Blobs[1].CX := 21.0; Blobs[1].CY := 23.0; Blobs[1].Radius := 6.0;
          MixedArts[I].Rows := SphereMask(C, FlatArts[I].Rows, Blobs, 0.55, 0.24);
        end;
    end;
  end;
end;

procedure AddLine(const S: AnsiString);
begin
  Generated := Generated + S + #10;
end;

procedure RenderSource;
var
  Style, I, Y: LongInt;
  StyleName, MaskText: AnsiString;
  Item: TIconArt;
begin
  Generated := '';
  AddLine('{ Створено ui/tools/gen_icons.lpr, не правити вручну. ''#'' чорний, ''.'' білий, '' '' прозорий. }');
  AddLine('const');
  for Style := 0 to 1 do
  begin
    if Style = 0 then StyleName := 'IconArt'
    else StyleName := 'IconArtDither';
    AddLine(Format('  %s: array[0..%d, 0..%d] of string[%d] = (',
      [StyleName, IconCount - 1, N - 1, N]));
    for I := 0 to IconCount - 1 do
    begin
      if Style = 0 then Item := FlatArts[I]
      else Item := MixedArts[I];
      AddLine('    ( { ' + Item.Name + ' }');
      for Y := 0 to N - 1 do
        if Y < N - 1 then
          AddLine('      ' + QuotedStr(Item.Rows[Y]) + ',')
        else
          AddLine('      ' + QuotedStr(Item.Rows[Y]));
      if I < IconCount - 1 then
        AddLine('    ),')
      else
        AddLine('    )');
    end;
    AddLine('  );');
  end;
  MaskText := '';
  for I := 0 to IconCount - 1 do
  begin
    if I > 0 then MaskText := MaskText + ', ';
    if DitherPolicy[I] then MaskText := MaskText + 'True'
    else MaskText := MaskText + 'False';
  end;
  AddLine('  IconDitherEnabled: array[0..' + IntToStr(IconCount - 1) +
    '] of Boolean = (' + MaskText + ');');
end;

function ReadFileText(const Path: string): RawByteString;
var
  F: TFileStream;
begin
  Result := '';
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure WriteFileText(const Path: string; const S: RawByteString);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(S) > 0 then
      F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

function SelfTest: Boolean;
var
  I, X, Y, Diff: LongInt;
  Ch: AnsiChar;
  FirstRender: RawByteString;
begin
  Result := True;
  if IconCount <> 7 then Result := False;

  for I := 0 to IconCount - 1 do
  begin
    if FlatArts[I].Name <> ExpectedIconNames[I] then Result := False;
    if MixedArts[I].Name <> ExpectedIconNames[I] then Result := False;
    if DitherPolicy[I] <> (I in [1, 3, 6]) then Result := False;
    if Length(FlatArts[I].Rows[0]) <> N then Result := False;

    for Y := 0 to N - 1 do
    begin
      if Length(FlatArts[I].Rows[Y]) <> N then Result := False;
      if Length(MixedArts[I].Rows[Y]) <> N then Result := False;
      for X := 1 to N do
      begin
        Ch := FlatArts[I].Rows[Y][X];
        if not (Ch in ['#', '.', ' ']) then Result := False;
        Ch := MixedArts[I].Rows[Y][X];
        if not (Ch in ['#', '.', ' ']) then Result := False;
      end;
    end;

    Diff := 0;
    for Y := 0 to N - 1 do
      for X := 1 to N do
        if FlatArts[I].Rows[Y][X] <> MixedArts[I].Rows[Y][X] then
          Inc(Diff);

    if DitherPolicy[I] and (Diff = 0) then Result := False;
    if not DitherPolicy[I] and (Diff <> 0) then Result := False;
  end;

  { Повторна генерація має бути детермінованою та зберігати ту саму маску. }
  FirstRender := Generated;
  BuildAll;
  RenderSource;
  if Generated <> FirstRender then Result := False;
end;

var
  CheckOnly, TestOnly: Boolean;
  ActualText: RawByteString;
  FirstDiff, LineNumber, I: LongInt;
begin
  CheckOnly := (ParamCount = 1) and (ParamStr(1) = '--check');
  TestOnly := (ParamCount = 1) and (ParamStr(1) = '--selftest');
  if (ParamCount > 1) or ((ParamCount = 1) and not CheckOnly and not TestOnly) then
  begin
    WriteLn(ErrOutput, 'Використання: gen_icons [--check | --selftest]');
    Halt(2);
  end;

  BuildAll;
  RenderSource;
  OutputPath := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../ui/src/vy_icons_data.inc');

  if TestOnly then
  begin
    if not SelfTest then
    begin
      WriteLn(ErrOutput, 'GEN_ICONS_SELFTEST_FAILED');
      Halt(1);
    end;
    WriteLn('GEN_ICONS_SELFTEST_OK');
    Halt(0);
  end;

  if CheckOnly then
  begin
    try
      ActualText := ReadFileText(OutputPath);
      if ActualText <> Generated then
      begin
        FirstDiff := 1;
        while (FirstDiff <= Length(ActualText)) and
              (FirstDiff <= Length(Generated)) and
              (ActualText[FirstDiff] = Generated[FirstDiff]) do
          Inc(FirstDiff);
        LineNumber := 1;
        for I := 1 to FirstDiff - 1 do
          if Generated[I] = #10 then
            Inc(LineNumber);
        WriteLn(ErrOutput, OutputPath, ' застарів: перша відмінність у рядку ',
          LineNumber, '; запустіть ui/build/gen-icons для оновлення.');
        Halt(1);
      end;
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'Не вдалося прочитати ', OutputPath, ': ', E.Message);
        Halt(1);
      end;
    end;
    WriteLn('OK: ', OutputPath, ' відповідає ui/tools/gen_icons.lpr');
  end
  else
  begin
    try
      WriteFileText(OutputPath, Generated);
      WriteLn('Створено ', OutputPath);
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'Не вдалося записати ', OutputPath, ': ', E.Message);
        Halt(2);
      end;
    end;
  end;
end.
