{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Малювальне ядро генератора значків. Не залежить від LCL, runtime або Python. }
unit icon_generator_core;

{$mode objfpc}{$H+}
{$codepage utf8}
{$B-}

interface

const
  IconSize = 32;
  IconCount = 7;

  IconTitles: array[0..IconCount - 1] of ShortString = (
    'Командер', 'Налаштування', 'Диспетчер', 'Зерно',
    'Щиток', 'Інсталятор', 'Вишня'
  );

  { Єдине джерело політики об'ємного дизерингу для обох наборів. }
  VolumeDitherPolicy: array[0..IconCount - 1] of Boolean = (
    False, True, False, True, False, False, True
  );

type
  TIconRow = string[IconSize];
  TIconRows = array[0..IconSize - 1] of TIconRow;
  TIconSet = array[0..IconCount - 1] of TIconRows;
  TMask = array[0..IconSize - 1, 0..IconSize - 1] of Boolean;

  TCanvas = record
    FillMask: TMask;
    InkMask: TMask;
    HoleMask: TMask;
  end;

  TBlob = record
    CX: Double;
    CY: Double;
    Radius: Double;
  end;

function PythonRoundEven(const Value: Double): LongInt;
function BayerThreshold(const X, Y: LongInt): Double;
function IconDitherEnabled(const Index: LongInt): Boolean;
function IconTitle(const Index: LongInt): string;
procedure BuildIconSets(out Flat, Mixed: TIconSet);

implementation

uses
  Math, SysUtils;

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

function PythonRoundEven(const Value: Double): LongInt;
var
  Lower: LongInt;
  Fraction: Double;
begin
  { Python round() для скінченних значень: ties-to-even, також для мінусів. }
  Lower := Floor(Value);
  Fraction := Value - Lower;
  if Fraction < 0.5 then
    Result := Lower
  else if Fraction > 0.5 then
    Result := Lower + 1
  else if (Lower mod 2) = 0 then
    Result := Lower
  else
    Result := Lower + 1;
end;

function BayerThreshold(const X, Y: LongInt): Double;
begin
  Result := (Bayer8[Y mod 8, X mod 8] + 0.5) / 64.0;
end;

function IconDitherEnabled(const Index: LongInt): Boolean;
begin
  Result := False;
  if (Index < 0) or (Index >= IconCount) then
    Exit;
  Result := VolumeDitherPolicy[Index];
end;

function IconTitle(const Index: LongInt): string;
begin
  if (Index < 0) or (Index >= IconCount) then
    Exit('');
  Result := IconTitles[Index];
end;

procedure ClearCanvas(out C: TCanvas);
begin
  FillChar(C, SizeOf(C), 0);
end;

procedure FillRect(var Mask: TMask; const X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      if (X >= 0) and (X < IconSize) and
         (Y >= 0) and (Y < IconSize) then
        Mask[Y, X] := True;
end;

procedure CanvasRect(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
begin
  FillRect(C.FillMask, X0, Y0, X1, Y1);
end;

procedure CanvasInkRect(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
begin
  FillRect(C.InkMask, X0, Y0, X1, Y1);
end;

procedure CanvasDisk(var C: TCanvas; const CX, CY, Radius: Double);
var
  X, Y: LongInt;
  DX, DY: Double;
begin
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
    begin
      DX := X - CX;
      DY := Y - CY;
      if (DX * DX + DY * DY) <= (Radius * Radius) then
        C.FillMask[Y, X] := True;
    end;
end;

procedure LineMask(var Target: TMask; const X0, Y0, X1, Y1: LongInt);
var
  Steps, I, X, Y: LongInt;
  PX, PY: Double;
begin
  Steps := Max(Max(Abs(X1 - X0), Abs(Y1 - Y0)), 1);
  for I := 0 to Steps do
  begin
    PX := X0 + (X1 - X0) * I / Steps;
    PY := Y0 + (Y1 - Y0) * I / Steps;
    X := PythonRoundEven(PX);
    Y := PythonRoundEven(PY);
    if (X >= 0) and (X < IconSize) and
       (Y >= 0) and (Y < IconSize) then
      Target[Y, X] := True;
  end;
end;

procedure CanvasLine(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
begin
  LineMask(C.InkMask, X0, Y0, X1, Y1);
end;

procedure CanvasHLine(var C: TCanvas; const X0, X1, Y: LongInt);
begin
  CanvasLine(C, X0, Y, X1, Y);
end;

procedure CanvasVLine(var C: TCanvas; const X, Y0, Y1: LongInt);
begin
  CanvasLine(C, X, Y0, X, Y1);
end;

procedure CanvasBox(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
begin
  CanvasLine(C, X0, Y0, X1, Y0);
  CanvasLine(C, X0, Y1, X1, Y1);
  CanvasLine(C, X0, Y0, X0, Y1);
  CanvasLine(C, X1, Y0, X1, Y1);
end;

procedure RenderCanvas(const C: TCanvas; out Rows: TIconRows);
var
  X, Y: LongInt;
  Edge: Boolean;
begin
  for Y := 0 to IconSize - 1 do
  begin
    Rows[Y] := StringOfChar(' ', IconSize);
    for X := 0 to IconSize - 1 do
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
      if X + 1 >= IconSize then
        Edge := True
      else if not C.FillMask[Y, X + 1] then
        Edge := True;
      if X = 0 then
        Edge := True
      else if not C.FillMask[Y, X - 1] then
        Edge := True;
      if Y + 1 >= IconSize then
        Edge := True
      else if not C.FillMask[Y + 1, X] then
        Edge := True;
      if Y = 0 then
        Edge := True
      else if not C.FillMask[Y - 1, X] then
        Edge := True;

      if C.HoleMask[Y, X] then
        Rows[Y][X + 1] := '.'
      else if Edge or C.InkMask[Y, X] then
        Rows[Y][X + 1] := '#'
      else
        Rows[Y][X + 1] := '.';
    end;
  end;
end;

procedure DrawCommander(out C: TCanvas);
var
  X, I, Y: LongInt;
begin
  ClearCanvas(C);
  CanvasRect(C, 2, 4, 29, 27);
  CanvasInkRect(C, 3, 5, 28, 8);
  X := 5;
  while X < 27 do
  begin
    C.HoleMask[6, X] := True;
    Inc(X, 3);
  end;
  CanvasVLine(C, 15, 9, 26);
  CanvasVLine(C, 16, 9, 26);
  for I := 0 to 4 do
  begin
    Y := 11 + 3 * I;
    CanvasHLine(C, 5, 12 - (I mod 2) * 3, Y);
    CanvasHLine(C, 19, 27 - (I mod 3) * 2, Y);
  end;
  CanvasInkRect(C, 4, 11, 6, 13);
end;

procedure DrawSettings(out C: TCanvas);
var
  X, Y: LongInt;
  DX, DY, Radius, Theta, OuterRadius: Double;
begin
  ClearCanvas(C);
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 15.5;
      Radius := Sqrt(DX * DX + DY * DY);
      Theta := ArcTan2(DY, DX);
      OuterRadius := 10.5;
      if Sin(8.0 * Theta) > 0.0 then
        OuterRadius := OuterRadius + 3.0;
      if Radius <= OuterRadius then
        C.FillMask[Y, X] := True;
      if Radius <= 4.2 then
        C.FillMask[Y, X] := False;
    end;
end;

procedure DrawTaskManager(out C: TCanvas);
const
  Heights: array[0..5] of LongInt = (6, 11, 8, 14, 10, 16);
var
  X, I: LongInt;
begin
  ClearCanvas(C);
  CanvasRect(C, 2, 3, 29, 28);
  CanvasInkRect(C, 3, 4, 28, 7);
  CanvasHLine(C, 5, 26, 25);
  for I := 0 to 5 do
  begin
    X := 5 + I * 4;
    CanvasInkRect(C, X, 24 - Heights[I], X + 2, 24);
  end;
  X := 5;
  while X < 27 do
  begin
    C.HoleMask[5, X] := True;
    Inc(X, 2);
  end;
end;

procedure DrawSeed(out C: TCanvas);
var
  X, Y: LongInt;
  DX, DY, U, V, Angle: Double;
begin
  ClearCanvas(C);
  Angle := -20.0 * Pi / 180.0;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
    begin
      DX := X - 15.5;
      DY := Y - 20.0;
      U := DX * Cos(Angle) + DY * Sin(Angle);
      V := -DX * Sin(Angle) + DY * Cos(Angle);
      if Sqr(U / 11.0) + Sqr(V / 6.2) <= 1.0 then
        C.FillMask[Y, X] := True;
    end;
  CanvasLine(C, 8, 22, 23, 17);
  CanvasLine(C, 15, 17, 15, 7);
  CanvasLine(C, 15, 7, 11, 5);
  CanvasLine(C, 15, 7, 19, 5);
  CanvasLine(C, 11, 5, 11, 7);
  CanvasLine(C, 19, 5, 19, 7);
  CanvasHLine(C, 3, 5, 5);
  CanvasVLine(C, 4, 4, 6);
  CanvasHLine(C, 26, 28, 8);
  CanvasVLine(C, 27, 7, 9);
  CanvasHLine(C, 26, 28, 28);
  CanvasVLine(C, 27, 27, 29);
  CanvasHLine(C, 3, 5, 27);
  CanvasVLine(C, 4, 26, 28);
end;

procedure DrawCherry(out C: TCanvas);
begin
  ClearCanvas(C);
  CanvasDisk(C, 10.0, 20.0, 6.6);
  CanvasDisk(C, 21.0, 23.0, 6.0);
  CanvasLine(C, 10, 13, 16, 6);
  CanvasLine(C, 21, 17, 16, 6);
  CanvasLine(C, 16, 6, 16, 3);
  CanvasLine(C, 16, 7, 20, 4);
  CanvasLine(C, 20, 4, 25, 6);
  CanvasLine(C, 25, 6, 26, 10);
  CanvasLine(C, 26, 10, 22, 11);
  CanvasLine(C, 22, 11, 17, 9);
  CanvasLine(C, 17, 9, 16, 7);
  CanvasLine(C, 18, 7, 22, 8);
end;

procedure DrawDashboard(out C: TCanvas);
var
  X, I: LongInt;
  Angle: Double;
  SX, SY, EX, EY: LongInt;
begin
  ClearCanvas(C);
  CanvasRect(C, 2, 3, 29, 28);
  CanvasInkRect(C, 3, 4, 28, 7);
  X := 5;
  while X < 27 do
  begin
    C.HoleMask[5, X] := True;
    Inc(X, 2);
  end;
  for I := 0 to 180 div 6 do
  begin
    Angle := (180.0 - I * 6.0) * Pi / 180.0;
    X := PythonRoundEven(15.5 + 12.0 * Cos(Angle));
    SX := X;
    SY := PythonRoundEven(24.0 - 12.0 * Sin(Angle));
    if (SX >= 0) and (SX < IconSize) and
       (SY >= 9) and (SY < IconSize) then
      C.InkMask[SY, SX] := True;
  end;
  for I := 0 to 4 do
  begin
    Angle := (180.0 - I * 45.0) * Pi / 180.0;
    SX := PythonRoundEven(15.5 + 9.0 * Cos(Angle));
    SY := PythonRoundEven(24.0 - 9.0 * Sin(Angle));
    EX := PythonRoundEven(15.5 + 12.0 * Cos(Angle));
    EY := PythonRoundEven(24.0 - 12.0 * Sin(Angle));
    CanvasLine(C, SX, SY, EX, EY);
  end;
  CanvasLine(C, 15, 24, 21, 14);
  CanvasInkRect(C, 14, 23, 17, 25);
  CanvasHLine(C, 4, 27, 26);
end;

procedure DrawInstaller(out C: TCanvas);
var
  I: LongInt;
begin
  ClearCanvas(C);
  CanvasRect(C, 2, 20, 29, 28);
  CanvasInkRect(C, 3, 21, 28, 22);
  C.HoleMask[25, 6] := True;
  C.HoleMask[25, 7] := True;
  CanvasHLine(C, 11, 26, 25);
  CanvasInkRect(C, 13, 3, 18, 11);
  for I := 0 to 7 do
    CanvasInkRect(C, 8 + I, 12 + I, 23 - I, 12 + I);
end;

procedure ApplyTableShadow(const C: TCanvas; var Rows: TIconRows); forward;
procedure ApplySphereMask(const Source: TIconRows; const Blobs: array of TBlob;
  const Bias: Double; out Rows: TIconRows); forward;

procedure BuildDitheredSettings(const Source: TIconRows; out Rows: TIconRows);
var
  C: TCanvas;
  Blob: array[0..0] of TBlob;
begin
  DrawSettings(C);
  Blob[0].CX := 15.5;
  Blob[0].CY := 15.5;
  Blob[0].Radius := 14.0;
  ApplySphereMask(Source, Blob, 0.30, Rows);
  ApplyTableShadow(C, Rows);
end;

procedure BuildDitheredSeed(const Source: TIconRows; out Rows: TIconRows);
var
  C: TCanvas;
  Blob: array[0..0] of TBlob;
begin
  DrawSeed(C);
  Blob[0].CX := 15.5;
  Blob[0].CY := 20.0;
  Blob[0].Radius := 11.5;
  ApplySphereMask(Source, Blob, 0.5, Rows);
  ApplyTableShadow(C, Rows);
end;

procedure BuildDitheredCherry(const Source: TIconRows; out Rows: TIconRows);
var
  C: TCanvas;
  Blobs: array[0..1] of TBlob;
begin
  DrawCherry(C);
  Blobs[0].CX := 10.0;
  Blobs[0].CY := 20.0;
  Blobs[0].Radius := 6.6;
  Blobs[1].CX := 21.0;
  Blobs[1].CY := 23.0;
  Blobs[1].Radius := 6.0;
  ApplySphereMask(Source, Blobs, 0.55, Rows);
  ApplyTableShadow(C, Rows);
end;

procedure ApplyTableShadow(const C: TCanvas; var Rows: TIconRows);
var
  X, Y, SX, SY: LongInt;
begin
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if Rows[Y][X + 1] = ' ' then
      begin
        SX := X - 2;
        SY := Y - 2;
        if (SX >= 0) and (SY >= 0) and
           C.FillMask[SY, SX] and (((X + Y) mod 2) = 0) then
          Rows[Y][X + 1] := '#';
      end;
end;

procedure ApplySphereMask(const Source: TIconRows; const Blobs: array of TBlob;
  const Bias: Double; out Rows: TIconRows);
var
  B, X, Y: LongInt;
  DX, DY, NL, RR, D, CX, CY, Radius, Dist2, HighlightRadius: Double;
begin
  Rows := Source;
  for B := Low(Blobs) to High(Blobs) do
  begin
    CX := Blobs[B].CX;
    CY := Blobs[B].CY;
    Radius := Blobs[B].Radius;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
        if (Source[Y][X + 1] = '.') then
        begin
          DX := X - CX;
          DY := Y - CY;
          Dist2 := DX * DX + DY * DY;
          if Dist2 <= Sqr(Radius + 0.7) then
          begin
            NL := (-DX - DY) / (1.414 * Radius);
            RR := Sqrt(Dist2) / Radius;
            D := Bias - 0.8 * NL + 0.3 * RR;
            HighlightRadius := Radius * 0.24;
            if Sqr(X - (CX - Radius * 0.38)) +
               Sqr(Y - (CY - Radius * 0.38)) <= Sqr(HighlightRadius) then
              D := -1.0;
            if D > BayerThreshold(X, Y) then
              Rows[Y][X + 1] := '#'
            else
              Rows[Y][X + 1] := '.';
          end;
        end;
  end;
end;

procedure BuildIconSets(out Flat, Mixed: TIconSet);
var
  C: TCanvas;
  I: LongInt;
begin
  DrawCommander(C);
  RenderCanvas(C, Flat[0]);
  DrawSettings(C);
  RenderCanvas(C, Flat[1]);
  DrawTaskManager(C);
  RenderCanvas(C, Flat[2]);
  DrawSeed(C);
  RenderCanvas(C, Flat[3]);
  DrawDashboard(C);
  RenderCanvas(C, Flat[4]);
  DrawInstaller(C);
  RenderCanvas(C, Flat[5]);
  DrawCherry(C);
  RenderCanvas(C, Flat[6]);

  Mixed := Flat;
  for I := 0 to IconCount - 1 do
    if VolumeDitherPolicy[I] then
      case I of
        1: BuildDitheredSettings(Flat[I], Mixed[I]);
        3: BuildDitheredSeed(Flat[I], Mixed[I]);
        6: BuildDitheredCherry(Flat[I], Mixed[I]);
      end;
end;

end.
