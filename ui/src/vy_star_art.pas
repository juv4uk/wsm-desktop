{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вус, ніс і око кота меню-зірки. Лише малюнок: стану меню не знають. }
unit vy_star_art;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame;

procedure DrawWhisker(var F: TFrame; CX, CY, TX, TY: LongInt; Bold: Boolean);
procedure DrawNose(var F: TFrame; CX, CY: LongInt);
{ Wide: зіниця під вказівником, кругла й широка. }
procedure DrawEye(var F: TFrame; CX, CY: LongInt; Wide: Boolean);

implementation

{ Вигнутий вус: квадратична крива цілими числами. Біла облямівка відділяє його
  від сірого столу; вибраний вус товщий. }
procedure DrawWhisker(var F: TFrame; CX, CY, TX, TY: LongInt; Bold: Boolean);
const
  N = 8;
var
  K, Pass, SX, SY, MX, MY, X, Y, PX, PY, Side: LongInt;
begin
  if TX > CX then Side := 1 else Side := -1;
  SX := CX + Side * 5;
  SY := CY + (TY - CY) div 8;
  MX := CX + (TX - CX) * 55 div 100;
  MY := CY + (TY - CY) * 3 div 4 - 8;
  for Pass := 0 to 1 do
  begin
    PX := SX;
    PY := SY;
    for K := 1 to N do
    begin
      X := (SX * (N - K) * (N - K) + 2 * MX * K * (N - K) + TX * K * K) div (N * N);
      Y := (SY * (N - K) * (N - K) + 2 * MY * K * (N - K) + TY * K * K) div (N * N);
      if Pass = 0 then
      begin
        LineF(F, PX, PY - 1, X, Y - 1, False);
        LineF(F, PX, PY + 1, X, Y + 1, False);
        if Bold then LineF(F, PX, PY + 2, X, Y + 2, False);
      end
      else
      begin
        LineF(F, PX, PY, X, Y, True);
        if Bold then LineF(F, PX, PY + 1, X, Y + 1, True);
      end;
      PX := X;
      PY := Y;
    end;
  end;
end;

procedure DrawNose(var F: TFrame; CX, CY: LongInt);
var
  R: LongInt;
begin
  FillRect(F, CX - 5, CY - 4, CX + 6, CY + 5, PatWhite);
  for R := 0 to 4 do
    HLine(F, CX - 4 + R, CX + 5 - R, CY - 2 + R, True);
end;

{ Котяче око: щілинна зіниця, а під вказівником зіниця кругла й широка. }
procedure DrawEye(var F: TFrame; CX, CY: LongInt; Wide: Boolean);
const
  Slit: array[0..8] of string = (
    '....#####....',
    '..##..#..##..',
    '.#...###...#.',
    '#....###....#',
    '#....###....#',
    '#....###....#',
    '.#...###...#.',
    '..##..#..##..',
    '....#####....');
  Round_: array[0..8] of string = (
    '....#####....',
    '..#########..',
    '.##########..',
    '###..########',
    '###..########',
    '#############',
    '.###########.',
    '..#########..',
    '....#####....');
var
  R, C, X0, Y0, A, B: LongInt;
  Row: string;
begin
  X0 := CX - 6;
  Y0 := CY - 4;
  for R := 0 to 8 do
  begin
    if Wide then Row := Round_[R] else Row := Slit[R];
    { біле тло по контуру ока, щоб воно не зливалося з візерунком столу }
    A := Pos('#', Slit[R]);
    B := Length(Slit[R]);
    while Slit[R][B] <> '#' do Dec(B);
    FillRect(F, X0 + A - 2, Y0 + R - 1, X0 + B + 1, Y0 + R + 2, PatWhite);
  end;
  for R := 0 to 8 do
  begin
    if Wide then Row := Round_[R] else Row := Slit[R];
    for C := 1 to Length(Row) do
      if Row[C] = '#' then
        HLine(F, X0 + C - 1, X0 + C, Y0 + R, True);
  end;
end;

end.
