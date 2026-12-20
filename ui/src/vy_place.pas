{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Просторове розм╕щення об'╓кт╕в на контракт╕ камери.

  Об'╓кт тут - прямокутник у СВ╤Т╤, не на екран╕. Це принципово: об'╓кт
  не зна╓ про масштаб ╕ не перерахову╓ себе при zoom. Перерахунок
  робить камера, ╕ т╕льки в момент показу.

  Модуль не малю╓ й не зна╓ про в╕кна. Лише геометр╕я, щоб ╖╖ можна
  було перев╕рити селфтестом.
}
unit vy_place;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_space;

type
  PPlaceRect = ^TPlaceRect;

  TPlaceRect = record
    X, Y: LongInt;   { л╕вий верхн╕й кут у св╕т╕ }
    W, H: LongInt;   { розм╕р у св╕т╕; мусить бути > 0 }
  end;

{ Прямокутник. False - якщо розм╕р не додатний: об'╓кт нульового або
  в╕д'╓много розм╕ру не можна н╕ побачити, н╕ влучити в нього. }
function PlaceMake(X, Y, W, H: LongInt; out R: TPlaceRect): Boolean;

{ Чи точка св╕ту всередин╕. Л╕ва й верхня меж╕ входять, права й нижня -
  н╕: ╕накше сус╕дн╕ об'╓кти "д╕лили" б сп╕льний край. }
function PlaceContains(const R: TPlaceRect; WX, WY: LongInt): Boolean;

{ Перенести у св╕тову точку. }
function PlaceMoveTo(const R: TPlaceRect; X, Y: LongInt): TPlaceRect;

{ Вписати в меж╕, не зм╕нюючи розм╕ру. Якщо об'╓кт б╕льший за меж╕ -
  притиска╓мо до л╕вого верхнього краю, а не розтягу╓мо. }
function PlaceClamp(const R, Bounds: TPlaceRect): TPlaceRect;

{ Чи перекриваються. Дотик краями перекриттям НЕ вважа╓ться. }
function PlaceOverlaps(const A, B: TPlaceRect): Boolean;

{ Який об'╓кт п╕д екранною точкою. False - якщо жодного або камера не
  да╓ перетворити координати.

  Переб╕р ╕де З К╤НЦЯ: п╕зн╕ш╕ в списку малюються зверху, тож ╕
  влуча╓мо спершу в них. Це ╕ ╓ "верхн╕й об'╓кт" без окремого z-order. }
function PlaceHitScreen(const C: TCamera; Rects: PPlaceRect; Count: LongInt;
  SX, SY: LongInt; out Index: LongInt): Boolean;

implementation

function PlaceMake(X, Y, W, H: LongInt; out R: TPlaceRect): Boolean;
begin
  if (W <= 0) or (H <= 0) then
    Exit(False);
  R.X := X;
  R.Y := Y;
  R.W := W;
  R.H := H;
  Result := True;
end;

function PlaceContains(const R: TPlaceRect; WX, WY: LongInt): Boolean;
begin
  Result := (WX >= R.X) and (WX < R.X + R.W) and
            (WY >= R.Y) and (WY < R.Y + R.H);
end;

function PlaceMoveTo(const R: TPlaceRect; X, Y: LongInt): TPlaceRect;
begin
  Result := R;
  Result.X := X;
  Result.Y := Y;
end;

function PlaceClamp(const R, Bounds: TPlaceRect): TPlaceRect;
begin
  Result := R;
  if Result.X < Bounds.X then
    Result.X := Bounds.X;
  if Result.Y < Bounds.Y then
    Result.Y := Bounds.Y;
  if Result.X + Result.W > Bounds.X + Bounds.W then
  begin
    Result.X := Bounds.X + Bounds.W - Result.W;
    { Об'╓кт ширший за меж╕: притиска╓мо до л╕вого краю. }
    if Result.X < Bounds.X then
      Result.X := Bounds.X;
  end;
  if Result.Y + Result.H > Bounds.Y + Bounds.H then
  begin
    Result.Y := Bounds.Y + Bounds.H - Result.H;
    if Result.Y < Bounds.Y then
      Result.Y := Bounds.Y;
  end;
end;

function PlaceOverlaps(const A, B: TPlaceRect): Boolean;
begin
  Result := (A.X < B.X + B.W) and (B.X < A.X + A.W) and
            (A.Y < B.Y + B.H) and (B.Y < A.Y + A.H);
end;

function PlaceHitScreen(const C: TCamera; Rects: PPlaceRect; Count: LongInt;
  SX, SY: LongInt; out Index: LongInt): Boolean;
var
  WX, WY: LongInt;
  I: LongInt;
begin
  Index := -1;
  if (Rects = nil) or (Count <= 0) then
    Exit(False);
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    Exit(False);
  for I := Count - 1 downto 0 do
    if PlaceContains(Rects[I], WX, WY) then
    begin
      Index := I;
      Exit(True);
    end;
  Result := False;
end;

end.
