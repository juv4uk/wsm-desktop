{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетягування обʼєкта в масштабованому просторі.

  Стан, а не події: тут немає ні черги повідомлень, ні вікон. Лише
  машина станів, яку можна прогнати селфтестом.

  ГОЛОВНЕ: при захопленні запамʼятовується зсув між курсором і кутом
  обʼєкта. Без нього обʼєкт «стрибнув» би під курсор у момент
  захоплення — і саме це найпомітніша вада перетягування.
}
unit vy_drag;
{$mode objfpc}{$H+}

{$mode objfpc}{$H+}

{$mode objfpc}{$H-}

interface

uses
  vy_space, vy_place;

type
  TDragState = (
    dsIdle,      { нічого не тягнемо }
    dsDragging   { тягнемо обʼєкт Index }
  );

  TDrag = record
    State: TDragState;
    Index: LongInt;      { який обʼєкт тягнемо }
    GrabDX, GrabDY: LongInt;  { зсув курсора від кута обʼєкта, у світі }
    Origin: TPlaceRect;  { початковий прямокутник — для скасування }
  end;

{ Порожній стан. }
function DragNone: TDrag;

{ Почати перетягування з екранної точки.

  False — якщо під точкою нічого немає або камера не дає перетворити
  координати. Стан тоді лишається dsIdle. }
function DragBegin(const C: TCamera; const D: TDrag;
  Rects: PPlaceRect; Count: LongInt; SX, SY: LongInt;
  out R: TDrag): Boolean;

{ Куди обʼєкт має переміститись при курсорі в (SX, SY).

  Зсув захоплення зберігається: кут обʼєкта лишається там, де його
  взяли, а не стрибає під курсор. }
function DragMoveTo(const C: TCamera; const D: TDrag;
  SX, SY: LongInt; out Moved: TPlaceRect): Boolean;

{ Те саме, але з утриманням у межах. }
function DragMoveClamped(const C: TCamera; const D: TDrag;
  const Bounds: TPlaceRect; SX, SY: LongInt; out Moved: TPlaceRect): Boolean;

{ Завершити. Повертає кінцевий прямокутник і скидає стан. }
function DragEnd(const D: TDrag; const Final: TPlaceRect;
  out R: TDrag): TPlaceRect;

{ Скасувати: повертає ПОЧАТКОВИЙ прямокутник, не поточний. }
function DragCancel(const D: TDrag; out R: TDrag): TPlaceRect;

implementation

function DragNone: TDrag;
begin
  Result.State := dsIdle;
  Result.Index := -1;
  Result.GrabDX := 0;
  Result.GrabDY := 0;
  FillChar(Result.Origin, SizeOf(Result.Origin), 0);
end;

function DragBegin(const C: TCamera; const D: TDrag;
  Rects: PPlaceRect; Count: LongInt; SX, SY: LongInt;
  out R: TDrag): Boolean;
var
  Idx, WX, WY: LongInt;
begin
  R := D;
  if not PlaceHitScreen(C, Rects, Count, SX, SY, Idx) then
    Exit(False);
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    Exit(False);
  R.State := dsDragging;
  R.Index := Idx;
  R.Origin := Rects[Idx];
  R.GrabDX := WX - Rects[Idx].X;
  R.GrabDY := WY - Rects[Idx].Y;
  Result := True;
end;

function DragMoveTo(const C: TCamera; const D: TDrag;
  SX, SY: LongInt; out Moved: TPlaceRect): Boolean;
var
  WX, WY: LongInt;
begin
  Moved := D.Origin;
  if D.State <> dsDragging then
    Exit(False);
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    Exit(False);
  Moved := PlaceMoveTo(D.Origin, WX - D.GrabDX, WY - D.GrabDY);
  Result := True;
end;

function DragMoveClamped(const C: TCamera; const D: TDrag;
  const Bounds: TPlaceRect; SX, SY: LongInt; out Moved: TPlaceRect): Boolean;
begin
  Moved := D.Origin;
  if not DragMoveTo(C, D, SX, SY, Moved) then
    Exit(False);
  Moved := PlaceClamp(Moved, Bounds);
  Result := True;
end;

function DragEnd(const D: TDrag; const Final: TPlaceRect;
  out R: TDrag): TPlaceRect;
begin
  Result := Final;
  R := DragNone;
end;

function DragCancel(const D: TDrag; out R: TDrag): TPlaceRect;
begin
  { Скасування повертає початковий прямокутник, а не останній
    проміжний: інакше «скасувати» лишало б обʼєкт зсунутим. }
  Result := D.Origin;
  R := DragNone;
end;

end.
