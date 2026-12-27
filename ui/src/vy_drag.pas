{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетягування об'єкта в масштабованому просторі.

  Стан, а не події: тут немає ні черги повідомлень, ні вікон. Лише
  машина станів, яку можна прогнати селфтестом.

  ГОЛОВНЕ: при захопленні запам'ятовується зсув між курсором і кутом
  об'єкта. Без нього об'єкт "стрибнув" би під курсор у момент
  захоплення - і саме це найпомітніша вада перетягування.
}
unit vy_drag;
{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_space, vy_place;

type
  TDragState = (
    dsIdle,      { нічого не тягнемо }
    dsDragging   { тягнемо об'єкт Index }
  );

  TDrag = record
    State: TDragState;
    Index: LongInt;      { який об'єкт тягнемо }
    GrabDX, GrabDY: LongInt;  { зсув курсора від кута об'єкта, у світі }
    Origin: TPlaceRect;  { початковий прямокутник - для скасування }
  end;

{ Порожній стан. }
function DragNone: TDrag;

{ Почати перетягування з екранної точки.

  False - якщо під точкою нічого немає або камера не дає перетворити
  координати. Стан тоді лишається dsIdle. }
function DragBegin(const C: TCamera; const D: TDrag;
  Rects: PPlaceRect; Count: LongInt; SX, SY: LongInt;
  var R: TDrag): Boolean;

{ Куди об'єкт має переміститись при курсорі в (SX, SY).

  Зсув захоплення зберігається: кут об'єкта лишається там, де його
  взяли, а не стрибає під курсор. }
function DragMoveTo(const C: TCamera; const D: TDrag;
  SX, SY: LongInt; var Moved: TPlaceRect): Boolean;

{ Те саме, але з утриманням у межах. }
function DragMoveClamped(const C: TCamera; const D: TDrag;
  const Bounds: TPlaceRect; SX, SY: LongInt; var Moved: TPlaceRect): Boolean;

{ Завершити. Повертає кінцевий прямокутник і скидає стан. }
function DragEnd(const D: TDrag; const Final: TPlaceRect;
  var R: TDrag): TPlaceRect;

{ Скасувати: повертає ПОЧАТКОВИЙ прямокутник, не поточний. }
function DragCancel(const D: TDrag; var R: TDrag): TPlaceRect;

implementation

function DragNone: TDrag;
begin
  DragNone.State := dsIdle;
  DragNone.Index := -1;
  DragNone.GrabDX := 0;
  DragNone.GrabDY := 0;
  FillChar(DragNone.Origin, SizeOf(DragNone.Origin), 0);
end;

function DragBegin(const C: TCamera; const D: TDrag;
  Rects: PPlaceRect; Count: LongInt; SX, SY: LongInt;
  var R: TDrag): Boolean;
var
  Idx, WX, WY: LongInt;
begin
  R := D;
  if not PlaceHitScreen(C, Rects, Count, SX, SY, Idx) then
    begin DragBegin := False; Exit; end;
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    begin DragBegin := False; Exit; end;
  R.State := dsDragging;
  R.Index := Idx;
  R.Origin := Rects[Idx];
  R.GrabDX := WX - Rects[Idx].X;
  R.GrabDY := WY - Rects[Idx].Y;
  DragBegin := True;
end;

function DragMoveTo(const C: TCamera; const D: TDrag;
  SX, SY: LongInt; var Moved: TPlaceRect): Boolean;
var
  WX, WY: LongInt;
begin
  Moved := D.Origin;
  if D.State <> dsDragging then
    begin DragMoveTo := False; Exit; end;
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    begin DragMoveTo := False; Exit; end;
  Moved := PlaceMoveTo(D.Origin, WX - D.GrabDX, WY - D.GrabDY);
  DragMoveTo := True;
end;

function DragMoveClamped(const C: TCamera; const D: TDrag;
  const Bounds: TPlaceRect; SX, SY: LongInt; var Moved: TPlaceRect): Boolean;
begin
  Moved := D.Origin;
  if not DragMoveTo(C, D, SX, SY, Moved) then
    begin DragMoveClamped := False; Exit; end;
  Moved := PlaceClamp(Moved, Bounds);
  DragMoveClamped := True;
end;

function DragEnd(const D: TDrag; const Final: TPlaceRect;
  var R: TDrag): TPlaceRect;
begin
  DragEnd := Final;
  R := DragNone;
end;

function DragCancel(const D: TDrag; var R: TDrag): TPlaceRect;
begin
  { Скасування повертає початковий прямокутник, а не останній
    проміжний: інакше "скасувати" лишало б об'єкт зсунутим. }
  DragCancel := D.Origin;
  R := DragNone;
end;

end.
