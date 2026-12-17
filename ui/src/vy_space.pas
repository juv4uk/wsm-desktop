{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Єдиний контракт координат простору стола.

  WorldX/WorldY — сталі координати предмета у світі.
  ViewX/ViewY — координата початку огляду.
  ScreenX/ScreenY = World - View.

  Зворотне перетворення навмисно обмежене LongInt: саме цей тип зберігає
  геометрію предметів у TWm. Переповнення відхиляється, а не обгортається.
}
unit vy_space;

{$mode objfpc}{$H+}

interface

function SpaceWorldToScreen(WorldX, WorldY, ViewX, ViewY: Int64;
  out ScreenX, ScreenY: LongInt): Boolean;

function SpaceScreenToWorld(ScreenX, ScreenY: LongInt;
  ViewX, ViewY: Int64; out WorldX, WorldY: LongInt): Boolean;

implementation

function AddInt64(A, B: Int64; out Value: Int64): Boolean;
begin
  Value := 0;
  Result := False;
  if B > 0 then
    if A > High(Int64) - B then
      Exit;
  if B < 0 then
    if A < Low(Int64) - B then
      Exit;
  Value := A + B;
  Result := True;
end;

function SubInt64(A, B: Int64; out Value: Int64): Boolean;
begin
  Value := 0;
  Result := False;
  if B > 0 then
    if A < Low(Int64) + B then
      Exit;
  if B < 0 then
    if A > High(Int64) + B then
      Exit;
  Value := A - B;
  Result := True;
end;

function SpaceWorldToScreen(WorldX, WorldY, ViewX, ViewY: Int64;
  out ScreenX, ScreenY: LongInt): Boolean;
var
  X, Y: Int64;
begin
  ScreenX := 0;
  ScreenY := 0;
  Result := False;
  if not SubInt64(WorldX, ViewX, X) then
    Exit;
  if not SubInt64(WorldY, ViewY, Y) then
    Exit;
  if (X < Low(LongInt)) or (X > High(LongInt)) or
     (Y < Low(LongInt)) or (Y > High(LongInt)) then
    Exit;
  ScreenX := LongInt(X);
  ScreenY := LongInt(Y);
  Result := True;
end;

function SpaceScreenToWorld(ScreenX, ScreenY: LongInt;
  ViewX, ViewY: Int64; out WorldX, WorldY: LongInt): Boolean;
var
  X, Y: Int64;
begin
  WorldX := 0;
  WorldY := 0;
  Result := False;
  if not AddInt64(ViewX, Int64(ScreenX), X) then
    Exit;
  if not AddInt64(ViewY, Int64(ScreenY), Y) then
    Exit;
  if (X < Low(LongInt)) or (X > High(LongInt)) or
     (Y < Low(LongInt)) or (Y > High(LongInt)) then
    Exit;
  WorldX := LongInt(X);
  WorldY := LongInt(Y);
  Result := True;
end;

end.
