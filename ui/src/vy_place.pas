{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Просторове розміщення об'єктів на контракті камери.

  Об'єкт тут - прямокутник у СВІТІ, не на екрані. Це принципово: об'єкт
  не знає про масштаб і не перераховує себе при zoom. Перерахунок
  робить камера, і тільки в момент показу.

  Модуль не малює й не знає про вікна. Лише геометрія, щоб її можна
  було перевірити селфтестом.
}
unit vy_place;
{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_space;

type
  PPlaceRect = ^TPlaceRect;

  TPlaceRect = record
    X, Y: LongInt;   { лівий верхній кут у світі }
    W, H: LongInt;   { розмір у світі; мусить бути > 0 }
  end;

{ Прямокутник. False - якщо розмір не додатний: об'єкт нульового або
  від'ємного розміру не можна ні побачити, ні влучити в нього. }
function PlaceMake(X, Y, W, H: LongInt; var R: TPlaceRect): Boolean;

{ Чи точка світу всередині. Ліва й верхня межі входять, права й нижня -
  ні: інакше сусідні об'єкти "ділили" б спільний край. }
function PlaceContains(const R: TPlaceRect; WX, WY: LongInt): Boolean;

{ Перенести у світову точку. }
function PlaceMoveTo(const R: TPlaceRect; X, Y: LongInt): TPlaceRect;

{ Вписати в межі, не змінюючи розміру. Якщо об'єкт більший за межі -
  притискаємо до лівого верхнього краю, а не розтягуємо. }
function PlaceClamp(const R, Bounds: TPlaceRect): TPlaceRect;

{ Чи перекриваються. Дотик краями перекриттям НЕ вважається. }
function PlaceOverlaps(const A, B: TPlaceRect): Boolean;

{ Який об'єкт під екранною точкою. False - якщо жодного або камера не
  дає перетворити координати.

  Перебір іде З КІНЦЯ: пізніші в списку малюються зверху, тож і
  влучаємо спершу в них. Це і є "верхній об'єкт" без окремого z-order. }
function PlaceHitScreen(const C: TCamera; Rects: PPlaceRect; Count: LongInt;
  SX, SY: LongInt; var Index: LongInt): Boolean;

implementation

function PlaceMake(X, Y, W, H: LongInt; var R: TPlaceRect): Boolean;
begin
  if (W <= 0) or (H <= 0) then
    begin PlaceMake := False; Exit; end;
  R.X := X;
  R.Y := Y;
  R.W := W;
  R.H := H;
  PlaceMake := True;
end;

function PlaceContains(const R: TPlaceRect; WX, WY: LongInt): Boolean;
begin
  PlaceContains := (WX >= R.X) and (WX < R.X + R.W) and
            (WY >= R.Y) and (WY < R.Y + R.H);
end;

function PlaceMoveTo(const R: TPlaceRect; X, Y: LongInt): TPlaceRect;
begin
  PlaceMoveTo := R;
  PlaceMoveTo.X := X;
  PlaceMoveTo.Y := Y;
end;

function PlaceClamp(const R, Bounds: TPlaceRect): TPlaceRect;
begin
  PlaceClamp := R;
  if PlaceClamp.X < Bounds.X then
    PlaceClamp.X := Bounds.X;
  if PlaceClamp.Y < Bounds.Y then
    PlaceClamp.Y := Bounds.Y;
  if PlaceClamp.X + PlaceClamp.W > Bounds.X + Bounds.W then
  begin
    PlaceClamp.X := Bounds.X + Bounds.W - PlaceClamp.W;
    { Об'єкт ширший за межі: притискаємо до лівого краю. }
    if PlaceClamp.X < Bounds.X then
      PlaceClamp.X := Bounds.X;
  end;
  if PlaceClamp.Y + PlaceClamp.H > Bounds.Y + Bounds.H then
  begin
    PlaceClamp.Y := Bounds.Y + Bounds.H - PlaceClamp.H;
    if PlaceClamp.Y < Bounds.Y then
      PlaceClamp.Y := Bounds.Y;
  end;
end;

function PlaceOverlaps(const A, B: TPlaceRect): Boolean;
begin
  PlaceOverlaps := (A.X < B.X + B.W) and (B.X < A.X + A.W) and
            (A.Y < B.Y + B.H) and (B.Y < A.Y + A.H);
end;

function PlaceHitScreen(const C: TCamera; Rects: PPlaceRect; Count: LongInt;
  SX, SY: LongInt; var Index: LongInt): Boolean;
var
  WX, WY: LongInt;
  I: LongInt;
begin
  Index := -1;
  if (Rects = nil) or (Count <= 0) then
    begin PlaceHitScreen := False; Exit; end;
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    begin PlaceHitScreen := False; Exit; end;
  for I := Count - 1 downto 0 do
    if PlaceContains(Rects[I], WX, WY) then
    begin
      Index := I;
      PlaceHitScreen := True; Exit;
    end;
  PlaceHitScreen := False;
end;

end.
