{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Геометрія масштабованого простору «Вишні».

  Це чистий детермінований контракт камери: жодних вікон, подій,
  сховища, динамічної пам'яті чи залежностей від платформи.

  Координати світу — signed Q16.16 у Int64.
  Масштаб — signed Q16.16 у LongInt, від 1/16x до 16x.
  Screen — цілі логічні пікселі.

  Усі перетворення округлюють до найближчого цілого (половину від нуля).
  Некоректний масштаб, переповнення або непредставний екранний результат
  дають False. Вихідні записи при відмові обнуляються; зміна камери
  виконується атомарно лише після повної перевірки.
}
unit vy_space;

{$mode objfpc}{$H+}

interface

const
  SpaceFixedOne = Int64(65536);        { 1.0 у Q16.16 }
  SpaceZoomMinQ16 = 4096;             { 1/16x }
  SpaceZoomOneQ16 = 65536;            { 1x }
  SpaceZoomMaxQ16 = 1048576;          { 16x }

type
  TSpacePoint = record
    X, Y: Int64;                      { світові координати Q16.16 }
  end;

  TSpaceScreenPoint = record
    X, Y: LongInt;                    { логічні екранні пікселі }
  end;

  TSpaceView = record
    CameraX, CameraY: Int64;          { світова точка в AnchorX/AnchorY }
    ZoomQ16: LongInt;                 { масштаб Q16.16 }
    AnchorX, AnchorY: LongInt;        { екранна позиція камери }
  end;

function SpaceZoomValid(ZoomQ16: LongInt): Boolean;

{ Ініціалізує камеру. За некоректного масштабу View не змінюється. }
function SpaceViewInit(var View: TSpaceView;
  CameraX, CameraY: Int64; ZoomQ16, AnchorX, AnchorY: LongInt): Boolean;

{ Перетворення координат. На відмові вихідна точка обнуляється. }
function SpaceWorldToScreen(const View: TSpaceView;
  const World: TSpacePoint; out Screen: TSpaceScreenPoint): Boolean;
function SpaceScreenToWorld(const View: TSpaceView;
  const Screen: TSpaceScreenPoint; out World: TSpacePoint): Boolean;

{ Змінює масштаб відносно екранної точки Anchor.
  Світова точка під Anchor залишається під ним; при будь-якій відмові
  початковий View лишається незмінним. }
function SpaceZoomAt(var View: TSpaceView;
  const Anchor: TSpaceScreenPoint; NewZoomQ16: LongInt): Boolean;

implementation

const
  ScaleDenominator = Int64(4294967296); { 2^32 }

function AddInt64(A, B: Int64; out Value: Int64): Boolean;
begin
  Result := False;
  Value := 0;
  if (B > 0) and (A > High(Int64) - B) then
    Exit;
  if (B < 0) and (A < Low(Int64) - B) then
    Exit;
  Value := A + B;
  Result := True;
end;

function SubInt64(A, B: Int64; out Value: Int64): Boolean;
begin
  Result := False;
  Value := 0;
  if (B > 0) and (A < Low(Int64) + B) then
    Exit;
  if (B < 0) and (A > High(Int64) + B) then
    Exit;
  Value := A - B;
  Result := True;
end;

{ Внутрішні виклики передають обмежений чисельник, далекий від Low(Int64). }
function DivideNearest(Numerator, Denominator: Int64): Int64; inline;
begin
  if Numerator >= 0 then
    Result := (Numerator + (Denominator div 2)) div Denominator
  else
    Result := -((-Numerator + (Denominator div 2)) div Denominator);
end;

{ Перетворює різницю world-Q16.16 на пікселі:
  Delta * ZoomQ16 / 2^32 без проміжного переповнення Delta*Zoom. }
function WorldDeltaToPixels(Delta: Int64; ZoomQ16: LongInt;
  out Pixels: Int64): Boolean;
var
  Whole, Remainder, Major, Minor: Int64;
begin
  Pixels := 0;
  Result := False;
  if not SpaceZoomValid(ZoomQ16) then
    Exit;

  Whole := Delta div ScaleDenominator;
  Remainder := Delta mod ScaleDenominator;
  Major := Whole * Int64(ZoomQ16);
  Minor := DivideNearest(Remainder * Int64(ZoomQ16),
    ScaleDenominator);
  Result := AddInt64(Major, Minor, Pixels);
end;

{ Перетворює різницю екранних пікселів у world-Q16.16. }
function ScreenDeltaToWorld(Delta: Int64; ZoomQ16: LongInt;
  out WorldDelta: Int64): Boolean;
var
  Whole, Remainder, Major, Minor: Int64;
begin
  WorldDelta := 0;
  Result := False;
  if not SpaceZoomValid(ZoomQ16) then
    Exit;

  Whole := Delta div Int64(ZoomQ16);
  Remainder := Delta mod Int64(ZoomQ16);
  Major := Whole * ScaleDenominator;
  Minor := DivideNearest(Remainder * ScaleDenominator,
    Int64(ZoomQ16));
  Result := AddInt64(Major, Minor, WorldDelta);
end;

function ScreenCoordinate(Anchor, Offset: Int64;
  out Coordinate: LongInt): Boolean;
var
  Combined: Int64;
begin
  Coordinate := 0;
  Result := False;
  if not AddInt64(Int64(Anchor), Offset, Combined) then
    Exit;
  if (Combined < Low(LongInt)) or (Combined > High(LongInt)) then
    Exit;
  Coordinate := LongInt(Combined);
  Result := True;
end;

function SpaceZoomValid(ZoomQ16: LongInt): Boolean;
begin
  Result := (ZoomQ16 >= SpaceZoomMinQ16) and
    (ZoomQ16 <= SpaceZoomMaxQ16);
end;

function SpaceViewInit(var View: TSpaceView;
  CameraX, CameraY: Int64; ZoomQ16, AnchorX, AnchorY: LongInt): Boolean;
var
  Candidate: TSpaceView;
begin
  Result := False;
  if not SpaceZoomValid(ZoomQ16) then
    Exit;

  Candidate.CameraX := CameraX;
  Candidate.CameraY := CameraY;
  Candidate.ZoomQ16 := ZoomQ16;
  Candidate.AnchorX := AnchorX;
  Candidate.AnchorY := AnchorY;
  View := Candidate;
  Result := True;
end;

function SpaceWorldToScreen(const View: TSpaceView;
  const World: TSpacePoint; out Screen: TSpaceScreenPoint): Boolean;
var
  DeltaX, DeltaY, PixelX, PixelY: Int64;
begin
  Screen.X := 0;
  Screen.Y := 0;
  Result := False;

  if not SpaceZoomValid(View.ZoomQ16) then
    Exit;
  if not SubInt64(World.X, View.CameraX, DeltaX) then
    Exit;
  if not SubInt64(World.Y, View.CameraY, DeltaY) then
    Exit;
  if not WorldDeltaToPixels(DeltaX, View.ZoomQ16, PixelX) then
    Exit;
  if not WorldDeltaToPixels(DeltaY, View.ZoomQ16, PixelY) then
    Exit;
  if not ScreenCoordinate(View.AnchorX, PixelX, Screen.X) then
  begin
    Screen.X := 0;
    Exit;
  end;
  if not ScreenCoordinate(View.AnchorY, PixelY, Screen.Y) then
  begin
    Screen.X := 0;
    Screen.Y := 0;
    Exit;
  end;

  Result := True;
end;

function SpaceScreenToWorld(const View: TSpaceView;
  const Screen: TSpaceScreenPoint; out World: TSpacePoint): Boolean;
var
  DeltaX, DeltaY, WorldX, WorldY: Int64;
begin
  World.X := 0;
  World.Y := 0;
  Result := False;

  if not SpaceZoomValid(View.ZoomQ16) then
    Exit;

  DeltaX := Int64(Screen.X) - Int64(View.AnchorX);
  DeltaY := Int64(Screen.Y) - Int64(View.AnchorY);
  if not ScreenDeltaToWorld(DeltaX, View.ZoomQ16, WorldX) then
    Exit;
  if not ScreenDeltaToWorld(DeltaY, View.ZoomQ16, WorldY) then
    Exit;
  if not AddInt64(View.CameraX, WorldX, World.X) then
  begin
    World.X := 0;
    Exit;
  end;
  if not AddInt64(View.CameraY, WorldY, World.Y) then
  begin
    World.X := 0;
    World.Y := 0;
    Exit;
  end;

  Result := True;
end;

function SpaceZoomAt(var View: TSpaceView;
  const Anchor: TSpaceScreenPoint; NewZoomQ16: LongInt): Boolean;
var
  WorldAtAnchor: TSpacePoint;
  Candidate: TSpaceView;
  DeltaX, DeltaY, NewOffsetX, NewOffsetY: Int64;
  Verified: TSpaceScreenPoint;
begin
  Result := False;
  if not SpaceZoomValid(View.ZoomQ16) or
     not SpaceZoomValid(NewZoomQ16) then
    Exit;
  if not SpaceScreenToWorld(View, Anchor, WorldAtAnchor) then
    Exit;

  DeltaX := Int64(Anchor.X) - Int64(View.AnchorX);
  DeltaY := Int64(Anchor.Y) - Int64(View.AnchorY);
  if not ScreenDeltaToWorld(DeltaX, NewZoomQ16, NewOffsetX) then
    Exit;
  if not ScreenDeltaToWorld(DeltaY, NewZoomQ16, NewOffsetY) then
    Exit;
  if not SubInt64(WorldAtAnchor.X, NewOffsetX, Candidate.CameraX) then
    Exit;
  if not SubInt64(WorldAtAnchor.Y, NewOffsetY, Candidate.CameraY) then
    Exit;

  Candidate.ZoomQ16 := NewZoomQ16;
  Candidate.AnchorX := View.AnchorX;
  Candidate.AnchorY := View.AnchorY;

  { Перевіряємо реальне перетворення до публікації нового стану. }
  if not SpaceWorldToScreen(Candidate, WorldAtAnchor, Verified) then
    Exit;
  if (Verified.X <> Anchor.X) or (Verified.Y <> Anchor.Y) then
    Exit;

  View := Candidate;
  Result := True;
end;

end.
