{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Тло стола: галактика із зорями "Зерна" та орнамент. Замість менеджера вікон
  отримує лише вид, тож перевіряється й міняється окремо. }
unit vy_backdrop;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_region, vy_text, vy_galaxy, vy_seed
  {$IFNDEF WSM_KERNEL}, vy_ornament{$ENDIF};

type
  TBackView = record
    CX, CY: LongInt;       { точка екрана в центрі стола }
    GX0, GY0: Int64;       { клітинка світу під нею на рівні Z }
    Z: LongInt;            { рівень масштабу }
    Negative: Boolean;
  end;

procedure DrawGalaxy(var F: TFrame; const V: TBackView);
{$IFNDEF WSM_KERNEL}
procedure DrawOrnament(var F: TFrame; const V: TBackView);
{$ENDIF}

implementation

{ Зорі "Зерна" у видимій частині: чим ближче, тим докладніше (крапка, хрестик, назва). }
procedure DrawSeedStars(var F: TFrame; const V: TBackView; const R: TRect);
var
  Cell: array[0..1] of TStar;
  CellPx, WX0, WY0, WX1, WY1, CXa, CYa, CXb, CYb, X, Y: Int64;
  N, K, SX, SY, Mx, My: LongInt;
  W: Int64;
  Ink: Boolean;
  Caption: string;
  Z, CX, CY: LongInt;
  GX0, GY0: Int64;
begin
  Z := V.Z; CX := V.CX; CY := V.CY; GX0 := V.GX0; GY0 := V.GY0;
  if Z > 13 then
    Exit;
  Ink := V.Negative;                 { білим у позитиві, чорним у негативі }
  CellPx := Int64(1) shl CellShift;
  W := Int64(1) shl Z;
  { світові межі області, з запасом на хрестик ліворуч-вгору й на назву праворуч }
  WX0 := (GX0 + (R.L - CX) - 6) * W;
  WY0 := (GY0 + (R.T - CY) - 6) * W;
  WX1 := (GX0 + (R.R - CX) + 100) * W;
  WY1 := (GY0 + (R.B - CY) + 8) * W;
  CXa := WX0 div CellPx; if WX0 < 0 then Dec(CXa);
  CYa := WY0 div CellPx; if WY0 < 0 then Dec(CYa);
  CXb := WX1 div CellPx; if WX1 < 0 then Dec(CXb);
  CYb := WY1 div CellPx; if WY1 < 0 then Dec(CYb);
  for Y := CYa to CYb do
    for X := CXa to CXb do
    begin
      N := SeedCellStars(X, Y, Cell);
      for K := 0 to N - 1 do
      begin
        SX := CX + LongInt(GalaxyCellCoordinate(Cell[K].WX, Z) - GX0);
        SY := CY + LongInt(GalaxyCellCoordinate(Cell[K].WY, Z) - GY0);
        FrameSet(F, SX, SY, Ink);
        if Z <= 11 then
        begin
          FrameSet(F, SX - 1, SY, Ink);
          FrameSet(F, SX + 1, SY, Ink);
          FrameSet(F, SX, SY - 1, Ink);
          FrameSet(F, SX, SY + 1, Ink);
        end;
        if Z <= 8 then
        begin
          Mx := SX + 5;
          My := SY - 4;
          Caption := Cell[K].Name;
          Caption := Caption + ' ';
          Caption := Caption + Cell[K].Cls;
          DrawTextUtf8(F, Mx, My, Caption, Ink);
        end;
      end;
    end;
end;

{ Фон-галактика: лише те, що потрапляє в область малювання, точка за точкою.
  Точка екрана (x, y) це клітинка сітки рівня Z: GX0 + (x - CX), GY0 + (y - CY). }
procedure DrawGalaxy(var F: TFrame; const V: TBackView);
var
  I, X, Y, CX, CY, Z: LongInt;
  GX0, GY0: Int64;
  R: TRect;
  Lit: Boolean;
  Rects: TRegion;
begin
  Z := V.Z; CX := V.CX; CY := V.CY; GX0 := V.GX0; GY0 := V.GY0;
  if F.ClipOn then
    Rects := F.Clip
  else
  begin
    RgnClear(Rects);
    RgnAddRect(Rects, MakeRect(0, 0, FrameW(F), FrameH(F)));
  end;
  for I := 0 to Rects.Count - 1 do
  begin
    R := Rects.Items[I];
    if R.L < 0 then R.L := 0;
    if R.T < 0 then R.T := 0;
    if R.R > FrameW(F) then R.R := FrameW(F);
    if R.B > FrameH(F) then R.B := FrameH(F);
    for Y := R.T to R.B - 1 do
      for X := R.L to R.R - 1 do
      begin
        Lit := GalaxyLitAt(GX0 + (X - CX), GY0 + (Y - CY), Z);
        if V.Negative then
          FrameSetFast(F, X, Y, Lit)
        else
          FrameSetFast(F, X, Y, not Lit);
      end;
    DrawSeedStars(F, V, R);
  end;
end;

{$IFNDEF WSM_KERNEL}
{ Орнамент SENS (vy_ornament): трит 0 чорний, 1 червоний (на чорно-білому екрані шахівниця), 2 білий.
  Один піксель орнаменту це одна точка екрана на домашньому рівні масштабу; рівні далі й ближче
  масштабують степенями двійки. Орнамент відбивається від країв і заповнює всю площину. }
procedure DrawOrnament(var F: TFrame; const V: TBackView);
const
  HomeZ = 10;
var
  I, X, Y, CX, CY, Z, T: LongInt;
  GX0, GY0, OX, OY: Int64;
  R: TRect;
  Lit: Boolean;
  Rects: TRegion;
begin
  Z := V.Z; CX := V.CX; CY := V.CY; GX0 := V.GX0; GY0 := V.GY0;
  if F.ClipOn then
    Rects := F.Clip
  else
  begin
    RgnClear(Rects);
    RgnAddRect(Rects, MakeRect(0, 0, FrameW(F), FrameH(F)));
  end;
  for I := 0 to Rects.Count - 1 do
  begin
    R := Rects.Items[I];
    if R.L < 0 then R.L := 0;
    if R.T < 0 then R.T := 0;
    if R.R > FrameW(F) then R.R := FrameW(F);
    if R.B > FrameH(F) then R.B := FrameH(F);
    for Y := R.T to R.B - 1 do
      for X := R.L to R.R - 1 do
      begin
        OX := GX0 + (X - CX);
        OY := GY0 + (Y - CY);
        if Z >= HomeZ then
        begin
          OX := OX shl (Z - HomeZ);
          OY := OY shl (Z - HomeZ);
        end
        else
        begin
          OX := GalaxyCellCoordinate(OX, HomeZ - Z);
          OY := GalaxyCellCoordinate(OY, HomeZ - Z);
        end;
        T := OrnamentTritWorld(OX, OY);
        Lit := (T = OrnWhite) or ((T = OrnRed) and (((X + Y) and 1) = 1));
        if V.Negative then
          FrameSetFast(F, X, Y, Lit)
        else
          FrameSetFast(F, X, Y, not Lit);
      end;
  end;
end;

{$ENDIF}
end.
