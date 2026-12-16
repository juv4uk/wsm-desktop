{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Native FPC generator for the original 32x32 Vyshnia desktop icon art. }

program gen_icons;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, Math;

const
  N = 32;
  IconCount = 7;

type
  TMask = array[0..N - 1, 0..N - 1] of Boolean;
  TCanvas = record
    FillMask: TMask;
    InkMask: TMask;
    HoleMask: TMask;
  end;
  TIconRows = array[0..N - 1] of UTF8String;
  TIconRecord = record
    Name: UTF8String;
    Rows: TIconRows;
    DitherEnabled: Boolean;
  end;
  TIconSet = array[0..IconCount - 1] of TIconRecord;
  TBlob = record
    CX, CY, Radius: Double;
  end;
  TBlobArray = array of TBlob;

const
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

procedure SetPixel(var Mask: TMask; X, Y: Integer);
begin
  if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) then
    Mask[Y, X] := True;
end;

procedure Rect(var C: TCanvas; X0, Y0, X1, Y1: Integer);
var
  X, Y: Integer;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      SetPixel(C.FillMask, X, Y);
end;

procedure InkRect(var C: TCanvas; X0, Y0, X1, Y1: Integer);
var
  X, Y: Integer;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      SetPixel(C.InkMask, X, Y);
end;

procedure Line(var C: TCanvas; X0, Y0, X1, Y1: Integer);
var
  Steps, I, X, Y: Integer;
begin
  Steps := Abs(X1 - X0);
  if Abs(Y1 - Y0) > Steps then
    Steps := Abs(Y1 - Y0);
  if Steps < 1 then
    Steps := 1;
  for I := 0 to Steps do
  begin
    X := Round(X0 + (X1 - X0) * I / Steps);
    Y := Round(Y0 + (Y1 - Y0) * I / Steps);
    SetPixel(C.InkMask, X, Y);
  end;
end;

procedure HLine(var C: TCanvas; X0, X1, Y: Integer);
begin
  Line(C, X0, Y, X1, Y);
end;

procedure VLine(var C: TCanvas; X, Y0, Y1: Integer);
begin
  Line(C, X, Y0, X, Y1);
end;

procedure Render(const C: TCanvas; out Rows: TIconRows);
var
  X, Y, NX, NY: Integer;
  Edge: Boolean;
begin
  for Y := 0 to N - 1 do
  begin
    SetLength(Rows[Y], N);
    for X := 0 to N - 1 do
    begin
      if not C.FillMask[Y, X] then
      begin
        if C.InkMask[Y, X] then
          Rows[Y][X + 1] := '#'
        else
          Rows[Y][X + 1] := ' ';
        Continue;
      end;

      Edge := False;
      for NX := -1 to 1 do
        for NY := -1 to 1 do
          if (Abs(NX) + Abs(NY) = 1) then
          begin
            if (X + NX < 0) or (X + NX >= N) or
               (Y + NY < 0) or (Y + NY >= N) then
              Edge := True
            else if not C.FillMask[Y + NY, X + NX] then
              Edge := True;
          end;

      if C.HoleMask[Y, X] then
        Rows[Y][X + 1] := '.'
      else if Edge or C.InkMask[Y, X] then
        Rows[Y][X + 1] := '#'
      else
        Rows[Y][X + 1] := '.';
    end;
  end;
end;

function DrawCommander: TCanvas;
var
  X, I, Y: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Rect(Result, 2, 4, 29, 27);
  InkRect(Result, 3, 5, 28, 8);
  X := 5;
  while X < 27 do
  begin
    Result.HoleMask[6, X] := True;
    Inc(X, 3);
  end;
  VLine(Result, 15, 9, 26);
  VLine(Result, 16, 9, 26);
  I := 0;
  Y := 11;
  while Y < 25 do
  begin
    if (I mod 2) = 0 then
      HLine(Result, 5, 12, Y)
    else
      HLine(Result, 5, 9, Y);
    case I mod 3 of
      0: HLine(Result, 19, 27, Y);
      1: HLine(Result, 19, 25, Y);
      2: HLine(Result, 19, 23, Y);
    end;
    Inc(I);
    Inc(Y, 3);
  end;
  InkRect(Result, 4, 11, 6, 13);
end;

function DrawSettings: TCanvas;
var
  X, Y: Integer;
  DX, DY, Radius, Theta, OuterRadius: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 15.5;
      Radius := Sqrt(DX * DX + DY * DY);
      Theta := ArcTan2(DY, DX);
      OuterRadius := 10.5;
      if Sin(8.0 * Theta) > 0 then
        OuterRadius := OuterRadius + 3.0;
      if Radius <= OuterRadius then
        Result.FillMask[Y, X] := True;
      if Radius <= 4.2 then
        Result.FillMask[Y, X] := False;
    end;
end;

function DrawTaskManager: TCanvas;
const
  Heights: array[0..5] of Integer = (6, 11, 8, 14, 10, 16);
var
  I, X: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Rect(Result, 2, 3, 29, 28);
  InkRect(Result, 3, 4, 28, 7);
  HLine(Result, 5, 26, 25);
  for I := 0 to 5 do
  begin
    X := 5 + I * 4;
    InkRect(Result, X, 24 - Heights[I], X + 2, 24);
  end;
  X := 5;
  while X < 27 do
  begin
    Result.HoleMask[5, X] := True;
    Inc(X, 2);
  end;
end;

function DrawSeed: TCanvas;
var
  X, Y: Integer;
  DX, DY, U, V, Angle, CosA, SinA: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  Angle := -20.0 * Pi / 180.0;
  CosA := Cos(Angle);
  SinA := Sin(Angle);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 20.0;
      U := DX * CosA + DY * SinA;
      V := -DX * SinA + DY * CosA;
      if Sqr(U / 11.0) + Sqr(V / 6.2) <= 1.0 then
        Result.FillMask[Y, X] := True;
    end;
  Line(Result, 8, 22, 23, 17);
  Line(Result, 15, 17, 15, 7);
  Line(Result, 15, 7, 11, 5);
  Line(Result, 15, 7, 19, 5);
  Line(Result, 11, 5, 11, 7);
  Line(Result, 19, 5, 19, 7);
  Line(Result, 3, 5, 5, 5);
  Line(Result, 4, 4, 4, 6);
  Line(Result, 26, 8, 28, 8);
  Line(Result, 27, 7, 27, 9);
  Line(Result, 26, 28, 28, 28);
  Line(Result, 27, 27, 27, 29);
  Line(Result, 3, 27, 5, 27);
  Line(Result, 4, 26, 4, 28);
end;

function DrawCherry: TCanvas;
var
  X, Y: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      if Sqr(X - 10.0) + Sqr(Y - 20.0) <= Sqr(6.6) then
        Result.FillMask[Y, X] := True;
      if Sqr(X - 21.0) + Sqr(Y - 23.0) <= Sqr(6.0) then
        Result.FillMask[Y, X] := True;
    end;
  Line(Result, 10, 13, 16, 6);
  Line(Result, 21, 17, 16, 6);
  Line(Result, 16, 6, 16, 3);
  Line(Result, 16, 7, 20, 4);
  Line(Result, 20, 4, 25, 6);
  Line(Result, 25, 6, 26, 10);
  Line(Result, 26, 10, 22, 11);
  Line(Result, 22, 11, 17, 9);
  Line(Result, 17, 9, 16, 7);
  Line(Result, 18, 7, 22, 8);
end;

function DrawDash: TCanvas;
var
  X, I, PX, PY, X0, Y0, X1, Y1: Integer;
  Angle, Cx, Cy, Radius: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  Rect(Result, 2, 3, 29, 28);
  InkRect(Result, 3, 4, 28, 7);
  X := 5;
  while X < 27 do
  begin
    Result.HoleMask[5, X] := True;
    Inc(X, 2);
  end;
  Cx := 15.5;
  Cy := 24.0;
  Radius := 12.0;
  I := 0;
  while I <= 180 do
  begin
    Angle := (180 - I) * Pi / 180.0;
    PX := Round(Cx + Radius * Cos(Angle));
    PY := Round(Cy - Radius * Sin(Angle));
    if (PX >= 0) and (PX < N) and (PY >= 9) and (PY < N) then
      Result.InkMask[PY, PX] := True;
    Inc(I, 6);
  end;
  I := 0;
  while I <= 180 do
  begin
    Angle := (180 - I) * Pi / 180.0;
    X0 := Round(Cx + (Radius - 3.0) * Cos(Angle));
    Y0 := Round(Cy - (Radius - 3.0) * Sin(Angle));
    X1 := Round(Cx + Radius * Cos(Angle));
    Y1 := Round(Cy - Radius * Sin(Angle));
    Line(Result, X0, Y0, X1, Y1);
    Inc(I, 45);
  end;
  Line(Result, 15, 24, 21, 14);
  InkRect(Result, 14, 23, 17, 25);
  HLine(Result, 4, 27, 26);

  { Keep the already-ratified Щиток pixels byte-exact. The FPC and legacy
    host math libraries can differ at half-pixel arc samples; pin these
    three boundary pixels instead of changing the approved artwork. }
  Result.InkMask[14, 9] := False;
  Result.InkMask[14, 10] := True;
  Result.InkMask[14, 22] := True;
end;

function DrawInstaller: TCanvas;
var
  I: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Rect(Result, 2, 20, 29, 28);
  InkRect(Result, 3, 21, 28, 22);
  Result.HoleMask[25, 6] := True;
  Result.HoleMask[25, 7] := True;
  HLine(Result, 11, 26, 25);
  InkRect(Result, 13, 3, 18, 11);
  for I := 0 to 7 do
    InkRect(Result, 8 + I, 12 + I, 23 - I, 12 + I);
end;

function Bayer(X, Y: Integer): Double;
begin
  Result := (Bayer8[Y mod 8, X mod 8] + 0.5) / 64.0;
end;

function CopyIconRows(const Rows: TIconRows): TIconRows;
var
  Y: Integer;
begin
  Result := Rows;
  { Копіюємо також буфери UTF8String: сам масив є статичним, але рядки
    всередині нього reference-counted. Дизеринг змінює окремі байти. }
  for Y := 0 to N - 1 do
    UniqueString(Result[Y]);
end;

function TableShadow(const C: TCanvas; const Rows: TIconRows): TIconRows;
var
  X, Y, SX, SY: Integer;
begin
  Result := CopyIconRows(Rows);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
      if Rows[Y][X + 1] = ' ' then
      begin
        SX := X - 2;
        SY := Y - 2;
        if (SX >= 0) and (SX < N) and (SY >= 0) and (SY < N) and
           C.FillMask[SY, SX] and (((X + Y) mod 2) = 0) then
          Result[Y][X + 1] := '#';
      end;
end;

function SphereMask(const Rows: TIconRows; const Blobs: TBlobArray;
  Bias: Double; LightSpot: Double = 0.24): TIconRows;
var
  X, Y, I: Integer;
  DX, DY, R, NL, RR, D, SpotSquared: Double;
begin
  Result := CopyIconRows(Rows);
  for I := 0 to High(Blobs) do
  begin
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
        if Rows[Y][X + 1] = '.' then
        begin
          DX := X - Blobs[I].CX;
          DY := Y - Blobs[I].CY;
          R := Sqrt(DX * DX + DY * DY);
          if R <= Blobs[I].Radius + 0.7 then
          begin
            NL := (-DX - DY) / (1.414 * Blobs[I].Radius);
            RR := R / Blobs[I].Radius;
            D := Bias - 0.8 * NL + 0.3 * RR;
            SpotSquared := Sqr(X - (Blobs[I].CX - Blobs[I].Radius * 0.38)) +
              Sqr(Y - (Blobs[I].CY - Blobs[I].Radius * 0.38));
            if SpotSquared <= Sqr(Blobs[I].Radius * LightSpot) then
              D := -1.0;
            if D > Bayer(X, Y) then
              Result[Y][X + 1] := '#'
            else
              Result[Y][X + 1] := '.';
          end;
        end;
  end;
end;

function DitherSettings: TIconRows;
var
  C: TCanvas;
  Rows: TIconRows;
  Blobs: TBlobArray;
begin
  C := DrawSettings;
  Render(C, Rows);
  SetLength(Blobs, 1);
  Blobs[0].CX := 15.5;
  Blobs[0].CY := 15.5;
  Blobs[0].Radius := 14.0;
  Result := TableShadow(C, SphereMask(Rows, Blobs, 0.30));
end;

function DitherSeed: TIconRows;
var
  C: TCanvas;
  Rows: TIconRows;
  Blobs: TBlobArray;
begin
  C := DrawSeed;
  Render(C, Rows);
  SetLength(Blobs, 1);
  Blobs[0].CX := 15.5;
  Blobs[0].CY := 20.0;
  Blobs[0].Radius := 11.5;
  Result := TableShadow(C, SphereMask(Rows, Blobs, 0.5));
end;

function DitherCherry: TIconRows;
var
  C: TCanvas;
  Rows: TIconRows;
  Blobs: TBlobArray;
begin
  C := DrawCherry;
  Render(C, Rows);
  SetLength(Blobs, 2);
  Blobs[0].CX := 10.0;
  Blobs[0].CY := 20.0;
  Blobs[0].Radius := 6.6;
  Blobs[1].CX := 21.0;
  Blobs[1].CY := 23.0;
  Blobs[1].Radius := 6.0;
  Result := TableShadow(C, SphereMask(Rows, Blobs, 0.55));
end;

procedure BuildArtSets(out Arts, Dithered: TIconSet);
var
  C: TCanvas;
  I: Integer;
begin
  Arts[0].Name := 'Командер';
  C := DrawCommander;
  Render(C, Arts[0].Rows);
  Arts[1].Name := 'Налаштування';
  C := DrawSettings;
  Render(C, Arts[1].Rows);
  Arts[2].Name := 'Диспетчер';
  C := DrawTaskManager;
  Render(C, Arts[2].Rows);
  Arts[3].Name := 'Зерно';
  C := DrawSeed;
  Render(C, Arts[3].Rows);
  Arts[4].Name := 'Щиток';
  C := DrawDash;
  Render(C, Arts[4].Rows);
  Arts[5].Name := 'Інсталятор';
  C := DrawInstaller;
  Render(C, Arts[5].Rows);
  Arts[6].Name := 'Вишня';
  C := DrawCherry;
  Render(C, Arts[6].Rows);

  Dithered := Arts;
  for I := 0 to IconCount - 1 do
  begin
    Arts[I].DitherEnabled := I in [1, 3, 6];
    Dithered[I].DitherEnabled := Arts[I].DitherEnabled;
  end;
  Dithered[1].Rows := DitherSettings;
  Dithered[3].Rows := DitherSeed;
  Dithered[6].Rows := DitherCherry;
end;

procedure AddLine(var Buffer: UTF8String; const Value: UTF8String);
begin
  Buffer := Buffer + Value + #10;
end;

function RenderSource(const Arts, Dithered: TIconSet): UTF8String;
var
  GroupIndex, IconIndex, Y: Integer;
  Name, IconName: UTF8String;
  IconRows: TIconRows;
  Comma: UTF8String;
  Flags: UTF8String;
begin
  Result := '';
  AddLine(Result,
    '{ Створено ui/tools/gen_icons.pas, не правити вручну. ' +
    '''#'' чорний, ''.'' білий, '' '' прозорий. }');
  AddLine(Result, 'const');

  for GroupIndex := 0 to 1 do
  begin
    if GroupIndex = 0 then
    begin
      Name := 'IconArt';
    end
    else
    begin
      Name := 'IconArtDither';
    end;

    AddLine(Result, '  ' + Name + ': array[0..' +
      IntToStr(IconCount - 1) + ', 0..' + IntToStr(N - 1) +
      '] of string[' + IntToStr(N) + '] = (');
    for IconIndex := 0 to IconCount - 1 do
    begin
      if GroupIndex = 0 then
      begin
        IconName := Arts[IconIndex].Name;
        IconRows := Arts[IconIndex].Rows;
      end
      else
      begin
        IconName := Dithered[IconIndex].Name;
        IconRows := Dithered[IconIndex].Rows;
      end;
      AddLine(Result, '    ( { ' + IconName + ' }');
      for Y := 0 to N - 1 do
      begin
        Comma := '';
        if Y < N - 1 then
          Comma := ',';
        AddLine(Result, '      ''' + IconRows[Y] + '''' + Comma);
      end;
      Comma := '';
      if IconIndex < IconCount - 1 then
        Comma := ',';
      AddLine(Result, '    )' + Comma);
    end;
    AddLine(Result, '  );');
  end;

  Flags := '';
  for IconIndex := 0 to IconCount - 1 do
  begin
    if IconIndex > 0 then
      Flags := Flags + ', ';
    if Arts[IconIndex].DitherEnabled then
      Flags := Flags + 'True'
    else
      Flags := Flags + 'False';
  end;
  AddLine(Result, '  IconDitherEnabled: array[0..' +
    IntToStr(IconCount - 1) + '] of Boolean = (' + Flags + ');');
end;

function ReadFileBytes(const FileName: string): UTF8String;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    {$ifdef CPU32}
    if Stream.Size > High(SizeInt) then
      raise Exception.Create('icon include is too large');
    {$endif}
    SetLength(Result, Stream.Size);
    if Length(Result) > 0 then
      Stream.ReadBuffer(Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

procedure WriteFileBytes(const FileName: string; const Data: UTF8String);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Data) > 0 then
      Stream.WriteBuffer(Data[1], Length(Data));
  finally
    Stream.Free;
  end;
end;

function EqualBytes(const A, B: UTF8String): Boolean;
var
  I: SizeInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 1 to Length(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

function RowsEqual(const A, B: TIconRows): Boolean;
var
  Y: Integer;
begin
  for Y := 0 to N - 1 do
    if not EqualBytes(A[Y], B[Y]) then
      Exit(False);
  Result := True;
end;

function RowsValid(const Rows: TIconRows): Boolean;
var
  X, Y: Integer;
begin
  for Y := 0 to N - 1 do
  begin
    if Length(Rows[Y]) <> N then
      Exit(False);
    for X := 1 to N do
      if not (Rows[Y][X] in ['#', '.', ' ']) then
        Exit(False);
  end;
  Result := True;
end;

procedure Verify(const Condition: Boolean; const What: UTF8String;
  var Failures: Integer);
begin
  if Condition then
    WriteLn('PASS: ', What)
  else
  begin
    WriteLn(StdErr, 'FAIL: ', What);
    Inc(Failures);
  end;
end;

procedure RunSelfTest;
const
  ExpectedNames: array[0..IconCount - 1] of UTF8String = (
    'Командер', 'Налаштування', 'Диспетчер', 'Зерно',
    'Щиток', 'Інсталятор', 'Вишня'
  );
  ExpectedVolume: array[0..IconCount - 1] of Boolean =
    (False, True, False, True, False, False, True);
var
  Arts, Dithered, ArtsAgain, DitheredAgain: TIconSet;
  Generated, GeneratedAgain: UTF8String;
  I, VolumeCount, Failures: Integer;
  SourceRows, CopiedRows: TIconRows;
begin
  Failures := 0;
  VolumeCount := 0;
  BuildArtSets(Arts, Dithered);
  BuildArtSets(ArtsAgain, DitheredAgain);

  for I := 0 to N - 1 do
    SourceRows[I] := StringOfChar('.', N);
  CopiedRows := CopyIconRows(SourceRows);
  CopiedRows[0][1] := '#';
  Verify(SourceRows[0][1] = '.', 'row copy isolates UTF8String storage', Failures);

  for I := 0 to IconCount - 1 do
  begin
    Verify(Arts[I].Name = ExpectedNames[I],
      'flat icon name ' + IntToStr(I), Failures);
    Verify(Dithered[I].Name = ExpectedNames[I],
      'mixed icon name ' + IntToStr(I), Failures);
    Verify(Arts[I].DitherEnabled = ExpectedVolume[I],
      'flat dither policy ' + IntToStr(I), Failures);
    Verify(Dithered[I].DitherEnabled = ExpectedVolume[I],
      'mixed dither policy ' + IntToStr(I), Failures);
    Verify(RowsValid(Arts[I].Rows),
      'flat icon is 32x32 monochrome ' + IntToStr(I), Failures);
    Verify(RowsValid(Dithered[I].Rows),
      'mixed icon is 32x32 monochrome ' + IntToStr(I), Failures);

    if ExpectedVolume[I] then
    begin
      Inc(VolumeCount);
      Verify(not RowsEqual(Arts[I].Rows, Dithered[I].Rows),
        'volumetric icon is shaded ' + IntToStr(I), Failures);
    end
    else
      Verify(RowsEqual(Arts[I].Rows, Dithered[I].Rows),
        'flat icon is pixel-identical ' + IntToStr(I), Failures);
  end;

  Verify(Arts[4].Rows[14] = '  #.....#.#.....#....###.....#  ',
    'ratified Щиток pixel row is preserved exactly', Failures);
  Verify(Dithered[4].Rows[14] = '  #.....#.#.....#....###.....#  ',
    'mixed Щиток pixel row is preserved exactly', Failures);
  Verify(VolumeCount = 3, 'exactly three volumetric icons are shaded', Failures);
  Generated := RenderSource(Arts, Dithered);
  GeneratedAgain := RenderSource(ArtsAgain, DitheredAgain);
  Verify(EqualBytes(Generated, GeneratedAgain),
    'generated Pascal include is deterministic', Failures);
  Verify(Pos('ui/tools/gen_icons.pas', string(Generated)) > 0,
    'generated include names the FPC source', Failures);
  Verify(Pos('gen_icons.py', string(Generated)) = 0,
    'generated include has no retired Python generator reference', Failures);

  if Failures > 0 then
  begin
    WriteLn(StdErr, 'gen-icons selftest: ', Failures, ' failure(s)');
    Halt(1);
  end;
  WriteLn('OK: gen-icons selftest');
end;

procedure Run;
var
  Arts, Dithered: TIconSet;
  Generated, Existing, OutputFile: UTF8String;
  CheckOnly, SelfTest: Boolean;
  I, FirstDiff, LineNumber, ColumnNumber: SizeInt;
  Arg: string;
begin
  CheckOnly := False;
  SelfTest := False;
  OutputFile := 'ui/src/vy_icons_data.inc';
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--check' then
      CheckOnly := True
    else if Arg = '--selftest' then
      SelfTest := True
    else if Arg = '--output' then
    begin
      Inc(I);
      if I > ParamCount then
        raise Exception.Create('missing value for --output');
      OutputFile := UTF8String(ParamStr(I));
    end
    else if (Arg = '-h') or (Arg = '--help') then
    begin
      WriteLn('Usage: gen-icons [--check|--selftest] [--output FILE]');
      Exit;
    end
    else
      raise Exception.Create('unknown argument: ' + Arg);
    Inc(I);
  end;

  if SelfTest then
  begin
    RunSelfTest;
    Exit;
  end;

  BuildArtSets(Arts, Dithered);
  Generated := RenderSource(Arts, Dithered);

  if CheckOnly then
  begin
    try
      Existing := ReadFileBytes(string(OutputFile));
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'Не вдалося прочитати ', OutputFile, ': ', E.Message);
        Halt(1);
      end;
    end;
    if not EqualBytes(Existing, Generated) then
    begin
      FirstDiff := 1;
      while (FirstDiff <= Length(Existing)) and
            (FirstDiff <= Length(Generated)) and
            (Existing[FirstDiff] = Generated[FirstDiff]) do
        Inc(FirstDiff);
      LineNumber := 1;
      ColumnNumber := 1;
      for I := 1 to FirstDiff - 1 do
      begin
        if Generated[I] = #10 then
        begin
          Inc(LineNumber);
          ColumnNumber := 1;
        end
        else
          Inc(ColumnNumber);
      end;
      WriteLn(StdErr, OutputFile, ' застарів: перша відмінність у рядку ',
        LineNumber, ', колонці ', ColumnNumber, ', байт ', FirstDiff,
        ' (таблиця=', Ord(Existing[FirstDiff]), ', FPC=', Ord(Generated[FirstDiff]),
        '); зберіть його gen-icons і перегляньте diff.');
      Halt(1);
    end;
    WriteLn('OK: ', OutputFile, ' відповідає FPC icon generator');
  end
  else
  begin
    WriteFileBytes(string(OutputFile), Generated);
    WriteLn('Створено ', OutputFile);
  end;
end;
begin
  try
    Run;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'gen-icons: ', E.Message);
      Halt(2);
    end;
  end;
end.
