{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетягування об'╓кта в масштабованому простор╕.

  Стан, а не под╕╖: тут нема╓ н╕ черги пов╕домлень, н╕ в╕кон. Лише
  машина стан╕в, яку можна прогнати селфтестом.

  ГОЛОВНЕ: при захопленн╕ запам'ятову╓ться зсув м╕ж курсором ╕ кутом
  об'╓кта. Без нього об'╓кт "стрибнув" би п╕д курсор у момент
  захоплення - ╕ саме це найпом╕тн╕ша вада перетягування.
}
unit vy_drag;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_space, vy_place;

type
  TDragState = (
    dsIdle,      { н╕чого не тягнемо }
    dsDragging   { тягнемо об'╓кт Index }
  );

  TDrag = record
    State: TDragState;
    Index: LongInt;      { який об'╓кт тягнемо }
    GrabDX, GrabDY: LongInt;  { зсув курсора в╕д кута об'╓кта, у св╕т╕ }
    Origin: TPlaceRect;  { початковий прямокутник - для скасування }
  end;

{ Порожн╕й стан. }
function DragNone: TDrag;

{ Почати перетягування з екранно╖ точки.

  False - якщо п╕д точкою н╕чого нема╓ або камера не да╓ перетворити
  координати. Стан тод╕ лиша╓ться dsIdle. }
function DragBegin(const C: TCamera; const D: TDrag;
  Rects: PPlaceRect; Count: LongInt; SX, SY: LongInt;
  out R: TDrag): Boolean;

{ Куди об'╓кт ма╓ перем╕ститись при курсор╕ в (SX, SY).

  Зсув захоплення збер╕га╓ться: кут об'╓кта лиша╓ться там, де його
  взяли, а не стриба╓ п╕д курсор. }
function DragMoveTo(const C: TCamera; const D: TDrag;
  SX, SY: LongInt; out Moved: TPlaceRect): Boolean;

{ Те саме, але з утриманням у межах. }
function DragMoveClamped(const C: TCamera; const D: TDrag;
  const Bounds: TPlaceRect; SX, SY: LongInt; out Moved: TPlaceRect): Boolean;

{ Завершити. Поверта╓ к╕нцевий прямокутник ╕ скида╓ стан. }
function DragEnd(const D: TDrag; const Final: TPlaceRect;
  out R: TDrag): TPlaceRect;

{ Скасувати: поверта╓ ПОЧАТКОВИЙ прямокутник, не поточний. }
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
  { Скасування поверта╓ початковий прямокутник, а не останн╕й
    пром╕жний: ╕накше "скасувати" лишало б об'╓кт зсунутим. }
  Result := D.Origin;
  R := DragNone;
end;

end.
