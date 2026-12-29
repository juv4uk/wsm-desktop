{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вишенька стрічки меню. Малюнок не знає про вікна. }
unit vy_cherry;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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

const
  Steps = 24;

function Bez(A, B, C, K: LongInt): LongInt;
begin
  Bez := ((Steps - K) * (Steps - K) * A + 2 * (Steps - K) * K * B + K * K * C) div (Steps * Steps);
end;

function Sq(DX, DY: LongInt): LongInt;
begin
  Sq := DX * DX + DY * DY;
end;

{ Вишенька. У кадрі зі Scale = 1 це піксельний малюнок; у великому кадрі вона малюється
  по-справжньому у фізичних пікселях: круглий плід із відблиском, вигнутий хвостик і
  листочок із прожилкою, що звисає вниз. Усе в логічних одиницях, початок у (X, Y). }
procedure DrawCherry(var F: TFrame; X, Y: LongInt);
{ Усе цілими числами в 1/1024 логічної одиниці: ядро й "Кісточка" без дробових.
  Відстані порівнюються квадратами, тож корінь не потрібен. }
const
  { ширина листочка в точці K/24: 1,4*sin(pi*u)*(1-0,3u) }
  LeafW: array[0..Steps] of LongInt = (
    0, 185, 362, 528, 681, 818, 938, 1038, 1117, 1175, 1212, 1226, 1219,
    1190, 1142, 1076, 993, 896, 786, 665, 538, 405, 269, 133, 0);
var
  StemX, StemY, LeafX, LeafY: array[0..Steps] of LongInt;
  PX, PY, I, LX, LY, BestD, BestK: LongInt;
  Ink: Boolean;

  { найближча точка кривої: квадрат відстані й номер }
  procedure Nearest(Leaf: Boolean);
  var
    K, Dd: LongInt;
  begin
    BestD := 2000000000;
    BestK := 0;
    for K := 0 to Steps do
    begin
      if Leaf then
        Dd := Sq(LeafX[K] - LX, LeafY[K] - LY)
      else
        Dd := Sq(StemX[K] - LX, StemY[K] - LY);
      if Dd < BestD then
      begin
        BestD := Dd;
        BestK := K;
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
    StemX[I] := Bez(4198, 4301, 5734, I);
    StemY[I] := Bez(3482, 1946, 1229, I);
    LeafX[I] := Bez(5734, 9421, 9933, I);
    LeafY[I] := Bez(1229, 922, 4813, I);
  end;
  for PY := 0 to 9 * F.Scale - 1 do
    for PX := 0 to 11 * F.Scale - 1 do
    begin
      { середина фізичного пікселя }
      LX := (2 * PX + 1) * 512 div F.Scale;
      LY := (2 * PY + 1) * 512 div F.Scale;
      { плід }
      Ink := Sq(LX - 4096, LY - 6144) <= 9437184;
      { відблиск }
      if Ink and (Sq(LX - 2970, LY - 5222) <= 443556) then
        Ink := False;
      { хвостик }
      if not Ink then
      begin
        Nearest(False);
        if BestD <= 94249 then
          Ink := True;
      end;
      { листочок: ширина росте до середини й спадає до вістря }
      if not Ink then
      begin
        Nearest(True);
        if BestD <= LeafW[BestK] * LeafW[BestK] then
        begin
          Ink := True;
          { прожилка: 0,12 < u < 0,8 це номери 3..19 }
          if (BestD <= 20449) and (BestK >= 3) and (BestK <= 19) then
            Ink := False;
        end;
      end;
      if Ink then
        FrameSetPhys(F, X * F.Scale + PX, Y * F.Scale + PY, True);
    end;
end;

end.
