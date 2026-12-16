{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FPC reference implementation of the 32x32 desktop icon drawing rules.
  This is build tooling; runtime rendering remains owned by vy_icons.pas. }
unit vy_icon_canvas;

{$mode objfpc}{$H+}

interface

type
  TIconRows = array[0..31] of string[32];
  TIconArtSet = array[0..6] of TIconRows;
  TIconVolumeMask = array[0..6] of Boolean;

const
  IconCanvasWidth = 32;
  IconCanvasCount = 7;

function IconCanvasName(Index: LongInt): string;
function IconRoundEvenForTest(Value: Double): LongInt;
procedure BuildIconArt(var Flat, Mixed: TIconArtSet;
  var VolumeMask: TIconVolumeMask);

implementation

uses
  Math;

type
  TPixelMask = array[0..31, 0..31] of Boolean;
  TCanvas = record
    Filled: TPixelMask;
    Ink: TPixelMask;
    Hole: TPixelMask;
  end;

const
  IconNames: array[0..6] of string = (
    'Командер', 'Налаштування', 'Диспетчер', 'Зерно',
    'Щиток', 'Інсталятор', 'Вишня'
  );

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

function IconCanvasName(Index: LongInt): string;
begin
  if (Index < 0) or (Index >= IconCanvasCount) then
    Exit('');
  Result := IconNames[Index];
end;

function PyRound(Value: Double): LongInt;
var
  Base: Int64;
  Fraction: Double;
begin
  { Python round() uses ties-to-even; do not replace with truncation or
    half-away-from-zero. Floor also makes negative half-way values exact. }
  Base := Floor(Value);
  Fraction := Value - Base;
  if Fraction < 0.5 then
    Result := Base
  else if Fraction > 0.5 then
    Result := Base + 1
  else if (Base and 1) = 0 then
    Result := Base
  else
    Result := Base + 1;
end;

function IconRoundEvenForTest(Value: Double): LongInt;
begin
  Result := PyRound(Value);
end;

procedure ClearCanvas(var C: TCanvas);
var
  X, Y: LongInt;
begin
  for Y := 0 to 31 do
    for X := 0 to 31 do
    begin
      C.Filled[Y, X] := False;
      C.Ink[Y, X] := False;
      C.Hole[Y, X] := False;
    end;
end;

procedure SetFilled(var C: TCanvas; X, Y: LongInt);
begin
  if (X >= 0) and (X < 32) and (Y >= 0) and (Y < 32) then
    C.Filled[Y, X] := True;
end;

procedure SetInk(var C: TCanvas; X, Y: LongInt);
begin
  if (X >= 0) and (X < 32) and (Y >= 0) and (Y < 32) then
    C.Ink[Y, X] := True;
end;

procedure Rect(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      SetFilled(C, X, Y);
end;

procedure InkRect(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      SetInk(C, X, Y);
end;

procedure Disk(var C: TCanvas; CX, CY, Radius: Double);
var
  X, Y: LongInt;
  DX, DY: Double;
begin
  for Y := 0 to 31 do
    for X := 0 to 31 do
    begin
      DX := X - CX;
      DY := Y - CY;
      if (DX * DX) + (DY * DY) <= Radius * Radius then
        SetFilled(C, X, Y);
    end;
end;

procedure Line(var C: TCanvas; X0, Y0, X1, Y1: LongInt);
var
  Steps, I, X, Y: LongInt;
begin
  Steps := Abs(X1 - X0);
  if Abs(Y1 - Y0) > Steps then
    Steps := Abs(Y1 - Y0);
  if Steps < 1 then
    Steps := 1;
  for I := 0 to Steps do
  begin
    X := PyRound(X0 + (X1 - X0) * I / Steps);
    Y := PyRound(Y0 + (Y1 - Y0) * I / Steps);
    SetInk(C, X, Y);
  end;
end;

procedure HLine(var C: TCanvas; X0, X1, Y: LongInt);
begin
  Line(C, X0, Y, X1, Y);
end;

procedure VLine(var C: TCanvas; X, Y0, Y1: LongInt);
begin
  Line(C, X, Y0, X, Y1);
end;

procedure Render(const C: TCanvas; out Rows: TIconRows);
var
  X, Y: LongInt;
  Edge: Boolean;
begin
  for Y := 0 to 31 do
  begin
    Rows[Y] := StringOfChar(' ', 32);
    for X := 0 to 31 do
    begin
      if not C.Filled[Y, X] then
      begin
        if C.Ink[Y, X] then
          Rows[Y][X + 1] := '#';
        Continue;
      end;

      Edge := False;
      if X = 0 then
        Edge := True
      else if not C.Filled[Y, X - 1] then
        Edge := True;
      if X = 31 then
        Edge := True
      else if not C.Filled[Y, X + 1] then
        Edge := True;
      if Y = 0 then
        Edge := True
      else if not C.Filled[Y - 1, X] then
        Edge := True;
      if Y = 31 then
        Edge := True
      else if not C.Filled[Y + 1, X] then
        Edge := True;

      if C.Hole[Y, X] then
        Rows[Y][X + 1] := '.'
      else if Edge or C.Ink[Y, X] then
        Rows[Y][X + 1] := '#'
      else
        Rows[Y][X + 1] := '.';
    end;
  end;
end;

procedure DrawCommander(var C: TCanvas);
var
  X, I, Y: LongInt;
begin
  Rect(C, 2, 4, 29, 27);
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
  while Y < 25 do
  begin
    HLine(C, 5, 12 - (I mod 2) * 3, Y);
    HLine(C, 19, 27 - (I mod 3) * 2, Y);
    Inc(I);
    Inc(Y, 3);
  end;
  InkRect(C, 4, 11, 6, 13);
end;

procedure DrawSettings(var C: TCanvas);
var
  X, Y: LongInt;
  DX, DY, R, Theta, Limit: Double;
begin
  for Y := 0 to 31 do
    for X := 0 to 31 do
    begin
      DX := X - 15.5;
      DY := Y - 15.5;
      R := Sqrt(DX * DX + DY * DY);
      Theta := ArcTan2(DY, DX);
      Limit := 10.5;
      if Sin(8.0 * Theta) > 0.0 then
        Limit := 13.5;
      if R <= Limit then
        C.Filled[Y, X] := True;
      if R <= 4.2 then
        C.Filled[Y, X] := False;
    end;
end;

procedure DrawTaskManager(var C: TCanvas);
const
  Heights: array[0..5] of LongInt = (6, 11, 8, 14, 10, 16);
var
  I, X, Y: LongInt;
begin
  Rect(C, 2, 3, 29, 28);
  InkRect(C, 3, 4, 28, 7);
  HLine(C, 5, 26, 25);
  for I := 0 to 5 do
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

procedure DrawSeed(var C: TCanvas);
var
  X, Y: LongInt;
  CX, CY, DX, DY, A, U, V: Double;
begin
  CX := 15.5;
  CY := 20.0;
  A := -20.0 * Pi / 180.0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
    begin
      DX := X - CX;
      DY := Y - CY;
      U := DX * Cos(A) + DY * Sin(A);
      V := -DX * Sin(A) + DY * Cos(A);
      if (U / 11.0) * (U / 11.0) + (V / 6.2) * (V / 6.2) <= 1.0 then
        C.Filled[Y, X] := True;
    end;

  Line(C, 8, 22, 23, 17);
  Line(C, 15, 17, 15, 7);
  Line(C, 15, 7, 11, 5);
  Line(C, 15, 7, 19, 5);
  Line(C, 11, 5, 11, 7);
  Line(C, 19, 5, 19, 7);

  Line(C, 3, 5, 5, 5);
  Line(C, 4, 4, 4, 6);
  Line(C, 26, 8, 28, 8);
  Line(C, 27, 7, 27, 9);
  Line(C, 26, 28, 28, 28);
  Line(C, 27, 27, 27, 29);
  Line(C, 3, 27, 5, 27);
  Line(C, 4, 26, 4, 28);
end;

procedure DrawCherry(var C: TCanvas);
begin
  Disk(C, 10.0, 20.0, 6.6);
  Disk(C, 21.0, 23.0, 6.0);
  Line(C, 10, 13, 16, 6);
  Line(C, 21, 17, 16, 6);
  Line(C, 16, 6, 16, 3);
  Line(C, 16, 7, 20, 4);
  Line(C, 20, 4, 25, 6);
  Line(C, 25, 6, 26, 10);
  Line(C, 26, 10, 22, 11);
  Line(C, 22, 11, 17, 9);
  Line(C, 17, 9, 16, 7);
  Line(C, 18, 7, 22, 8);
end;

procedure DrawDash(var C: TCanvas);
var
  I, X, Y, Tick: LongInt;
  A, CX, CY, Radius: Double;
begin
  Rect(C, 2, 3, 29, 28);
  InkRect(C, 3, 4, 28, 7);
  X := 5;
  while X < 27 do
  begin
    C.Hole[5, X] := True;
    Inc(X, 2);
  end;

  CX := 15.5;
  CY := 24.0;
  Radius := 12.0;
  I := 0;
  while I <= 180 do
  begin
    A := (180.0 - I) * Pi / 180.0;
    X := PyRound(CX + Radius * Cos(A));
    Y := PyRound(CY - Radius * Sin(A));
    if (X >= 0) and (X < 32) and (Y >= 9) and (Y < 32) then
      SetInk(C, X, Y);
    Inc(I, 6);
  end;

  for Tick := 0 to 4 do
  begin
    I := Tick * 45;
    A := (180.0 - I) * Pi / 180.0;
    Line(C,
      PyRound(CX + (Radius - 3.0) * Cos(A)),
      PyRound(CY - (Radius - 3.0) * Sin(A)),
      PyRound(CX + Radius * Cos(A)),
      PyRound(CY - Radius * Sin(A)));
  end;

  Line(C, 15, 24, 21, 14);
  InkRect(C, 14, 23, 17, 25);
  HLine(C, 4, 27, 26);
end;

procedure DrawInstaller(var C: TCanvas);
var
  I: LongInt;
begin
  Rect(C, 2, 20, 29, 28);
  InkRect(C, 3, 21, 28, 22);
  C.Hole[25, 6] := True;
  C.Hole[25, 7] := True;
  HLine(C, 11, 26, 25);
  InkRect(C, 13, 3, 18, 11);
  for I := 0 to 7 do
    InkRect(C, 8 + I, 12 + I, 23 - I, 12 + I);
end;

procedure DrawBaseIcon(Index: LongInt; var C: TCanvas);
begin
  ClearCanvas(C);
  case Index of
    0: DrawCommander(C);
    1: DrawSettings(C);
    2: DrawTaskManager(C);
    3: DrawSeed(C);
    4: DrawDash(C);
    5: DrawInstaller(C);
    6: DrawCherry(C);
  end;
end;

function BayerAt(X, Y: LongInt): Double;
begin
  Result := (Bayer8[Y mod 8, X mod 8] + 0.5) / 64.0;
end;

procedure ShadowTable(const C: TCanvas; var OutputRows: TIconRows);
var
  X, Y, SX, SY: LongInt;
begin
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if OutputRows[Y][X + 1] = ' ' then
      begin
        SX := X - 2;
        SY := Y - 2;
        if (SX >= 0) and (SX < 32) and (SY >= 0) and (SY < 32) and
           C.Filled[SY, SX] and (((X + Y) mod 2) = 0) then
          OutputRows[Y][X + 1] := '#';
      end;
end;

procedure SphereBlob(const Source: TIconRows; var OutputRows: TIconRows;
  CX, CY, Radius, Bias: Double);
var
  X, Y: LongInt;
  DX, DY, NL, RR, D, LightX, LightY: Double;
begin
  LightX := CX - Radius * 0.38;
  LightY := CY - Radius * 0.38;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if Source[Y][X + 1] = '.' then
      begin
        DX := X - CX;
        DY := Y - CY;
        if DX * DX + DY * DY <= (Radius + 0.7) * (Radius + 0.7) then
        begin
          NL := (-DX - DY) / (1.414 * Radius);
          RR := Sqrt(DX * DX + DY * DY) / Radius;
          D := Bias - 0.8 * NL + 0.3 * RR;
          if Sqr(X - LightX) + Sqr(Y - LightY) <= Sqr(Radius * 0.24) then
            D := -1.0;
          if D > BayerAt(X, Y) then
            OutputRows[Y][X + 1] := '#'
          else
            OutputRows[Y][X + 1] := '.';
        end;
      end;
end;

procedure DitherSphere(const Source: TIconRows; var OutputRows: TIconRows;
  CX, CY, Radius, Bias: Double);
begin
  OutputRows := Source;
  SphereBlob(Source, OutputRows, CX, CY, Radius, Bias);
end;

procedure DitherSettings(const C: TCanvas; const Source: TIconRows;
  var OutputRows: TIconRows);
begin
  DitherSphere(Source, OutputRows, 15.5, 15.5, 14.0, 0.30);
  ShadowTable(C, OutputRows);
end;

procedure DitherSeed(const C: TCanvas; const Source: TIconRows;
  var OutputRows: TIconRows);
begin
  DitherSphere(Source, OutputRows, 15.5, 20.0, 11.5, 0.5);
  ShadowTable(C, OutputRows);
end;

procedure DitherCherry(const C: TCanvas; const Source: TIconRows;
  var OutputRows: TIconRows);
begin
  OutputRows := Source;
  SphereBlob(Source, OutputRows, 10.0, 20.0, 6.6, 0.55);
  SphereBlob(Source, OutputRows, 21.0, 23.0, 6.0, 0.55);
  ShadowTable(C, OutputRows);
end;

procedure BuildIconArt(var Flat, Mixed: TIconArtSet;
  var VolumeMask: TIconVolumeMask);
var
  I: LongInt;
  C: TCanvas;
begin
  for I := 0 to IconCanvasCount - 1 do
  begin
    DrawBaseIcon(I, C);
    Render(C, Flat[I]);
    Mixed[I] := Flat[I];
  end;

  for I := 0 to IconCanvasCount - 1 do
    VolumeMask[I] := (I = 1) or (I = 3) or (I = 6);

  { Each shadow is derived from the corresponding shape mask. }
  DrawBaseIcon(1, C);
  DitherSettings(C, Flat[1], Mixed[1]);

  DrawBaseIcon(3, C);
  DitherSeed(C, Flat[3], Mixed[3]);

  DrawBaseIcon(6, C);
  DitherCherry(C, Flat[6], Mixed[6]);
end;

end.
