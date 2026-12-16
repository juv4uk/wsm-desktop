{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2 freestanding window-interaction core.

  Походження поведінки: juv4uk/wsm-desktop/ui/src/vy_wm.pas,
  commit 2fb23d152ba55956bbd2779c01b6071b36a3e44d:
  WmTopAt, WmPointerDown, WmPointerMove, WmPointerUp, Raise_ and RemoveWindow.
  Перенесено лише базову політику фокусу/заголовка/перетягування/закриття.
  UI services, menus, dialogs, filesystem, heap and SysUtils intentionally excluded.
}
unit wsm.window_manager;

{$mode objfpc}{$J-}

interface

const
  WSM_WINDOW_MAX = 4;
  WSM_WINDOW_TITLE_HEIGHT = 10;
  WSM_WINDOW_MENU_HEIGHT = 11;
  WSM_WINDOW_SHADOW = 2;

  WSM_WINDOW_ACTION_REDRAW = 1;
  WSM_WINDOW_ACTION_FOCUSED = 2;
  WSM_WINDOW_ACTION_DRAG_STARTED = 4;
  WSM_WINDOW_ACTION_MOVED = 8;
  WSM_WINDOW_ACTION_CLOSED = 16;
  WSM_WINDOW_ACTION_KEY = 32;

type
  TWsmWindow = record
    Id: LongInt;
    X, Y, W, H: LongInt;
  end;

  TWsmWindowItems = array[0..WSM_WINDOW_MAX - 1] of TWsmWindow;

  TWsmWindowManager = record
    ScreenW, ScreenH: LongInt;
    Count: LongInt;
    Win: TWsmWindowItems; { back to front; Count-1 is active }
    Dragging: Boolean;
    DragId: LongInt;
    DragDX, DragDY: LongInt;
    KeyCount: LongInt;
    LastActionId: LongInt;
  end;

procedure WsmWindowManagerInit(var Wm: TWsmWindowManager; ScreenW, ScreenH: LongInt);
function WsmWindowAdd(var Wm: TWsmWindowManager; Id, X, Y, W, H: LongInt): Boolean;
function WsmWindowDispatch(var Wm: TWsmWindowManager; const Event: TWsmInputEvent): LongInt;
function WsmWindowGet(const Wm: TWsmWindowManager; Index: LongInt; out Win: TWsmWindow): Boolean;
function WsmWindowActiveId(const Wm: TWsmWindowManager): LongInt;
function WsmWindowLastActionId(const Wm: TWsmWindowManager): LongInt;
function WsmWindowKeyCount(const Wm: TWsmWindowManager): LongInt;

implementation

type
  { ABI-compatible with the kernel decoder's vy_events.TEvent projection. }
  TWsmInputEvent = record
    Kind: LongInt;
    X, Y: LongInt;
    Key, Mods: LongInt;
  end;

const
  WSM_EV_MOUSE_MOVE = 0;
  WSM_EV_MOUSE_DOWN = 1;
  WSM_EV_MOUSE_UP = 2;
  WSM_EV_KEY = 3;

function FindById(const Wm: TWsmWindowManager; Id: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then
      Exit(I);
  Result := -1;
end;

function TopAt(const Wm: TWsmWindowManager; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (X >= Wm.Win[I].X) and (X < Wm.Win[I].X + Wm.Win[I].W) and
       (Y >= Wm.Win[I].Y) and (Y < Wm.Win[I].Y + Wm.Win[I].H) then
      Exit(I);
  Result := -1;
end;

procedure RaiseWindow(var Wm: TWsmWindowManager; Index: LongInt);
var
  Saved: TWsmWindow;
  I: LongInt;
begin
  if (Index < 0) or (Index >= Wm.Count - 1) then Exit;
  Saved := Wm.Win[Index];
  for I := Index to Wm.Count - 2 do
    Wm.Win[I] := Wm.Win[I + 1];
  Wm.Win[Wm.Count - 1] := Saved;
end;

procedure RemoveWindow(var Wm: TWsmWindowManager; Index: LongInt);
var
  I: LongInt;
begin
  if (Index < 0) or (Index >= Wm.Count) then Exit;
  for I := Index to Wm.Count - 2 do
    Wm.Win[I] := Wm.Win[I + 1];
  Dec(Wm.Count);
  Wm.Dragging := False;
  Wm.DragId := 0;
end;

procedure WsmWindowManagerInit(var Wm: TWsmWindowManager; ScreenW, ScreenH: LongInt);
begin
  Wm.ScreenW := ScreenW;
  Wm.ScreenH := ScreenH;
  Wm.Count := 0;
  Wm.Dragging := False;
  Wm.DragId := 0;
  Wm.DragDX := 0;
  Wm.DragDY := 0;
  Wm.KeyCount := 0;
  Wm.LastActionId := 0;
end;

function WsmWindowAdd(var Wm: TWsmWindowManager; Id, X, Y, W, H: LongInt): Boolean;
begin
  Result := False;
  if Wm.Count >= WSM_WINDOW_MAX then Exit;
  if (Id <= 0) or (FindById(Wm, Id) >= 0) then Exit;
  if (W < 64) or (H < 32) or (W > Wm.ScreenW) or (H > Wm.ScreenH - WSM_WINDOW_MENU_HEIGHT) then Exit;
  if X < 0 then X := 0;
  if Y < WSM_WINDOW_MENU_HEIGHT then Y := WSM_WINDOW_MENU_HEIGHT;
  if X > Wm.ScreenW - W - WSM_WINDOW_SHADOW then
    X := Wm.ScreenW - W - WSM_WINDOW_SHADOW;
  if Y > Wm.ScreenH - H - WSM_WINDOW_SHADOW then
    Y := Wm.ScreenH - H - WSM_WINDOW_SHADOW;
  Wm.Win[Wm.Count].Id := Id;
  Wm.Win[Wm.Count].X := X;
  Wm.Win[Wm.Count].Y := Y;
  Wm.Win[Wm.Count].W := W;
  Wm.Win[Wm.Count].H := H;
  Inc(Wm.Count);
  Result := True;
end;

function WsmWindowDispatch(var Wm: TWsmWindowManager; const Event: TWsmInputEvent): LongInt;
var
  Index, Idx, NX, NY, MaxX, MaxY: LongInt;
  Action: LongInt;
begin
  Action := 0;
  Wm.LastActionId := 0;

  case Event.Kind of
    WSM_EV_MOUSE_DOWN:
      begin
        Index := TopAt(Wm, Event.X, Event.Y);
        if Index < 0 then Exit(0);

        Idx := Wm.Win[Index].Id;
        { Close button follows the Vyshnia title-bar geometry. }
        if (Event.X >= Wm.Win[Index].X + Wm.Win[Index].W - 11) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 4) and
           (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + 8) then
        begin
          RemoveWindow(Wm, Index);
          Action := WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_CLOSED;
          Wm.LastActionId := Idx;
          Exit(Action);
        end;

        if Index <> Wm.Count - 1 then
        begin
          RaiseWindow(Wm, Index);
          Action := Action or WSM_WINDOW_ACTION_FOCUSED or WSM_WINDOW_ACTION_REDRAW;
        end;
        Index := Wm.Count - 1;
        Wm.LastActionId := Wm.Win[Index].Id;

        { Drag starts only on the title text area, not over the close control. }
        if (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + WSM_WINDOW_TITLE_HEIGHT) and
           (Event.X >= Wm.Win[Index].X + 1) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 27) then
        begin
          Wm.Dragging := True;
          Wm.DragId := Wm.Win[Index].Id;
          Wm.DragDX := Event.X - Wm.Win[Index].X;
          Wm.DragDY := Event.Y - Wm.Win[Index].Y;
          Action := Action or WSM_WINDOW_ACTION_DRAG_STARTED;
        end;
        Exit(Action);
      end;

    WSM_EV_MOUSE_MOVE:
      begin
        if not Wm.Dragging then Exit(0);
        Index := FindById(Wm, Wm.DragId);
        if Index < 0 then
        begin
          Wm.Dragging := False;
          Wm.DragId := 0;
          Exit(0);
        end;
        NX := Event.X - Wm.DragDX;
        NY := Event.Y - Wm.DragDY;
        MaxX := Wm.ScreenW - Wm.Win[Index].W - WSM_WINDOW_SHADOW;
        MaxY := Wm.ScreenH - Wm.Win[Index].H - WSM_WINDOW_SHADOW;
        if MaxX < 0 then MaxX := 0;
        if MaxY < WSM_WINDOW_MENU_HEIGHT then MaxY := WSM_WINDOW_MENU_HEIGHT;
        if NX < 0 then NX := 0;
        if NX > MaxX then NX := MaxX;
        if NY < WSM_WINDOW_MENU_HEIGHT then NY := WSM_WINDOW_MENU_HEIGHT;
        if NY > MaxY then NY := MaxY;
        if (NX <> Wm.Win[Index].X) or (NY <> Wm.Win[Index].Y) then
        begin
          Wm.Win[Index].X := NX;
          Wm.Win[Index].Y := NY;
          Wm.LastActionId := Wm.Win[Index].Id;
          Action := WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_MOVED;
        end;
        Exit(Action);
      end;

    WSM_EV_MOUSE_UP:
      begin
        Wm.Dragging := False;
        Wm.DragId := 0;
        Exit(0);
      end;

    WSM_EV_KEY:
      begin
        if Wm.Count = 0 then Exit(0);
        if Wm.KeyCount < High(LongInt) then Inc(Wm.KeyCount);
        Wm.LastActionId := Wm.Win[Wm.Count - 1].Id;
        Exit(WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_KEY);
      end;
  end;

  Result := Action;
end;

function WsmWindowGet(const Wm: TWsmWindowManager; Index: LongInt; out Win: TWsmWindow): Boolean;
begin
  Result := (Index >= 0) and (Index < Wm.Count);
  if Result then
    Win := Wm.Win[Index]
  else
  begin
    Win.Id := 0; Win.X := 0; Win.Y := 0; Win.W := 0; Win.H := 0;
  end;
end;

function WsmWindowActiveId(const Wm: TWsmWindowManager): LongInt;
begin
  if Wm.Count = 0 then Exit(0);
  Result := Wm.Win[Wm.Count - 1].Id;
end;

function WsmWindowLastActionId(const Wm: TWsmWindowManager): LongInt;
begin
  Result := Wm.LastActionId;
end;

function WsmWindowKeyCount(const Wm: TWsmWindowManager): LongInt;
begin
  Result := Wm.KeyCount;
end;

end.
