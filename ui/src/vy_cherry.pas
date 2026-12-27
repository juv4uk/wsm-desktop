{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вишенька стрічки меню. Малюнок не знає про вікна. }
unit vy_cherry;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame;

procedure DrawCherry(var F: TFrame; X, Y: LongInt);

implementation

const
  { Вишенька з хвостиком і листочком, що звисає вниз. }
  CherryRows: array[0..8] of string = (
    '.....##....',
    '....#.###..',
    '...#..#####',
    '..#####.###',
    '.#######..#',
    '##.######..',
    '#########..',
    '.#######...',
    '..#####....');

{ Вишенька. У кадрі зі Scale = 1 це піксельний малюнок; у великому кадрі вона малюється
  по-справжньому у фізичних пікселях: круглий плід із відблиском, вигнутий хвостик і
  листочок із прожилкою, що звисає вниз. Усе в логічних одиницях, початок у (X, Y). }
procedure DrawCherry(var F: TFrame; X, Y: LongInt);
const
  Steps = 24;
var
  StemX, StemY, LeafX, LeafY: array[0..Steps] of Double;
  PX, PY, I: LongInt;
  LX, LY, T, U, D, W, BestD, BestT: Double;
  Ink: Boolean;

  function Bez(A, B, C, Tt: Double): Double;
  begin
    Result := (1 - Tt) * (1 - Tt) * A + 2 * (1 - Tt) * Tt * B + Tt * Tt * C;
  end;

  { найближча точка кривої: відстань і параметр }
  procedure Nearest(const CX, CY: array of Double; PXf, PYf: Double);
  var
    K: LongInt;
    DX, DY, Dd: Double;
  begin
    BestD := 1E9;
    BestT := 0;
    for K := 0 to Steps do
    begin
      DX := CX[K] - PXf;
      DY := CY[K] - PYf;
      Dd := Sqrt(DX * DX + DY * DY);
      if Dd < BestD then
      begin
        BestD := Dd;
        BestT := K / Steps;
      end;
    end;
  end;

begin
  if F.Scale <= 1 then
  begin
    DrawSprite(F, X, Y, CherryRows);
    Exit;
  end;
  for I := 0 to Steps do
  begin
    T := I / Steps;
    StemX[I] := Bez(4.1, 4.2, 5.6, T);
    StemY[I] := Bez(3.4, 1.9, 1.2, T);
    LeafX[I] := Bez(5.6, 9.2, 9.7, T);
    LeafY[I] := Bez(1.2, 0.9, 4.7, T);
  end;
  for PY := 0 to 9 * F.Scale - 1 do
    for PX := 0 to 11 * F.Scale - 1 do
    begin
      LX := (PX + 0.5) / F.Scale;
      LY := (PY + 0.5) / F.Scale;
      Ink := False;
      { плід }
      D := Sqrt((LX - 4.0) * (LX - 4.0) + (LY - 6.0) * (LY - 6.0));
      if D <= 3.0 then
        Ink := True;
      { відблиск }
      if Ink and (Sqrt((LX - 2.9) * (LX - 2.9) + (LY - 5.1) * (LY - 5.1)) <= 0.65) then
        Ink := False;
      { хвостик }
      if not Ink then
      begin
        Nearest(StemX, StemY, LX, LY);
        if BestD <= 0.3 then
          Ink := True;
      end;
      { листочок: ширина росте до середини й спадає до вістря }
      if not Ink then
      begin
        Nearest(LeafX, LeafY, LX, LY);
        U := BestT;
        W := 1.4 * Sin(Pi * U) * (1 - 0.3 * U);
        if BestD <= W then
        begin
          Ink := True;
          { прожилка }
          if (BestD <= 0.14) and (U > 0.12) and (U < 0.8) then
            Ink := False;
        end;
      end;
      if Ink then
        FrameSetPhys(F, X * F.Scale + PX, Y * F.Scale + PY, True);
    end;
end;

end.
