{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K3 freestanding window-state core.

  K2 input/focus/drag/close semantics are retained. K3 adds bounded resize,
  maximize/restore, minimize and dock restore. Fixed storage only: no heap,
  SysUtils, filesystem or UI services.
}
unit wsm.window_manager;

{$mode objfpc}{$J-}

interface

uses
  wsm.input;

const
  WSM_WINDOW_MAX = 4;
  WSM_WINDOW_TITLE_HEIGHT = 10;
  WSM_WINDOW_MENU_HEIGHT = 11;
  WSM_WINDOW_SHADOW = 2;
  WSM_WINDOW_DOCK_HEIGHT = 20;
  WSM_WINDOW_MIN_WIDTH = 96;
  WSM_WINDOW_MIN_HEIGHT = 64;
  WSM_WINDOW_RESIZE_GRIP = 8;

  WSM_WINDOW_ACTION_REDRAW = 1;
  WSM_WINDOW_ACTION_FOCUSED = 2;
  WSM_WINDOW_ACTION_DRAG_STARTED = 4;
  WSM_WINDOW_ACTION_MOVED = 8;
  WSM_WINDOW_ACTION_CLOSED = 16;
  WSM_WINDOW_ACTION_KEY = 32;
  WSM_WINDOW_ACTION_MINIMIZED = 64;
  WSM_WINDOW_ACTION_RESTORED = 128;
  WSM_WINDOW_ACTION_MAXIMIZED = 256;
  WSM_WINDOW_ACTION_RESIZED = 512;
  WSM_WINDOW_ACTION_RESIZE_STARTED = 1024;

type
  TWsmWindow = record
    Id: LongInt;
    X, Y, W, H: LongInt;
    Minimized: Boolean;
    Maximized: Boolean;
    NormalX, NormalY, NormalW, NormalH: LongInt;
  end;

  TWsmWindowItems = array[0..WSM_WINDOW_MAX - 1] of TWsmWindow;

  TWsmWindowManager = record
    ScreenW, ScreenH: LongInt;
    Count: LongInt;
    Win: TWsmWindowItems; { z-order; active window is last non-minimized }
    DragMode: LongInt;    { 0=none, 1=move, 2=resize }
    DragId: LongInt;
    DragDX, DragDY: LongInt;
    DragW, DragH: LongInt;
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
function WsmWindowDockCount(const Wm: TWsmWindowManager): LongInt;

implementation

function FindById(const Wm: TWsmWindowManager; Id: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then Exit(I);
  Result := -1;
end;

function ActiveIndex(const Wm: TWsmWindowManager): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if not Wm.Win[I].Minimized then Exit(I);
  Result := -1;
end;

function TopAt(const Wm: TWsmWindowManager; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (not Wm.Win[I].Minimized) and
       (X >= Wm.Win[I].X) and (X < Wm.Win[I].X + Wm.Win[I].W) and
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
  Wm.DragMode := 0;
  Wm.DragId := 0;
end;

procedure ClampWindow(var Wm: TWsmWindowManager; Index: LongInt);
var
  MaxX, MaxY, MaxW, MaxH: LongInt;
begin
  MaxW := Wm.ScreenW - WSM_WINDOW_SHADOW;
  MaxH := Wm.ScreenH - WSM_WINDOW_MENU_HEIGHT - WSM_WINDOW_SHADOW;
  if Wm.Win[Index].W > MaxW then Wm.Win[Index].W := MaxW;
  if Wm.Win[Index].H > MaxH then Wm.Win[Index].H := MaxH;
  if Wm.Win[Index].X < 0 then Wm.Win[Index].X := 0;
  if Wm.Win[Index].Y < WSM_WINDOW_MENU_HEIGHT then
    Wm.Win[Index].Y := WSM_WINDOW_MENU_HEIGHT;
  MaxX := Wm.ScreenW - Wm.Win[Index].W - WSM_WINDOW_SHADOW;
  MaxY := Wm.ScreenH - Wm.Win[Index].H - WSM_WINDOW_SHADOW;
  if MaxX < 0 then MaxX := 0;
  if MaxY < WSM_WINDOW_MENU_HEIGHT then MaxY := WSM_WINDOW_MENU_HEIGHT;
  if Wm.Win[Index].X > MaxX then Wm.Win[Index].X := MaxX;
  if Wm.Win[Index].Y > MaxY then Wm.Win[Index].Y := MaxY;
end;

function DockHit(const Wm: TWsmWindowManager; X, Y: LongInt): LongInt;
var
  I, Slot, Left: LongInt;
begin
  Result := -1;
  if Y < Wm.ScreenH - WSM_WINDOW_DOCK_HEIGHT then Exit;
  Slot := 0;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Minimized then
    begin
      Left := 8 + Slot * 28;
      if (X >= Left) and (X < Left + 24) then Exit(I);
      Inc(Slot);
    end;
end;

procedure RestoreDockWindow(var Wm: TWsmWindowManager; Index: LongInt);
begin
  if (Index < 0) or (Index >= Wm.Count) then Exit;
  Wm.Win[Index].Minimized := False;
  RaiseWindow(Wm, Index);
end;

procedure MaximizeWindow(var Wm: TWsmWindowManager; Index: LongInt);
begin
  Wm.Win[Index].NormalX := Wm.Win[Index].X;
  Wm.Win[Index].NormalY := Wm.Win[Index].Y;
  Wm.Win[Index].NormalW := Wm.Win[Index].W;
  Wm.Win[Index].NormalH := Wm.Win[Index].H;
  Wm.Win[Index].X := 0;
  Wm.Win[Index].Y := WSM_WINDOW_MENU_HEIGHT;
  Wm.Win[Index].W := Wm.ScreenW - WSM_WINDOW_SHADOW;
  Wm.Win[Index].H := Wm.ScreenH - WSM_WINDOW_MENU_HEIGHT - WSM_WINDOW_SHADOW;
  Wm.Win[Index].Maximized := True;
end;

procedure RestoreWindowGeometry(var Wm: TWsmWindowManager; Index: LongInt);
begin
  Wm.Win[Index].X := Wm.Win[Index].NormalX;
  Wm.Win[Index].Y := Wm.Win[Index].NormalY;
  Wm.Win[Index].W := Wm.Win[Index].NormalW;
  Wm.Win[Index].H := Wm.Win[Index].NormalH;
  Wm.Win[Index].Maximized := False;
  ClampWindow(Wm, Index);
end;

procedure WsmWindowManagerInit(var Wm: TWsmWindowManager; ScreenW, ScreenH: LongInt);
begin
  if ScreenW < WSM_WINDOW_MIN_WIDTH + WSM_WINDOW_SHADOW then
    ScreenW := WSM_WINDOW_MIN_WIDTH + WSM_WINDOW_SHADOW;
  if ScreenH < WSM_WINDOW_MIN_HEIGHT + WSM_WINDOW_MENU_HEIGHT + WSM_WINDOW_SHADOW then
    ScreenH := WSM_WINDOW_MIN_HEIGHT + WSM_WINDOW_MENU_HEIGHT + WSM_WINDOW_SHADOW;
  Wm.ScreenW := ScreenW;
  Wm.ScreenH := ScreenH;
  Wm.Count := 0;
  Wm.DragMode := 0;
  Wm.DragId := 0;
  Wm.DragDX := 0;
  Wm.DragDY := 0;
  Wm.DragW := 0;
  Wm.DragH := 0;
  Wm.KeyCount := 0;
  Wm.LastActionId := 0;
end;

function WsmWindowAdd(var Wm: TWsmWindowManager; Id, X, Y, W, H: LongInt): Boolean;
var
  Index: LongInt;
begin
  Result := False;
  if Wm.Count >= WSM_WINDOW_MAX then Exit;
  if (Id <= 0) or (FindById(Wm, Id) >= 0) then Exit;
  if (W < WSM_WINDOW_MIN_WIDTH) or (H < WSM_WINDOW_MIN_HEIGHT) then Exit;
  if (W > Wm.ScreenW - WSM_WINDOW_SHADOW) or
     (H > Wm.ScreenH - WSM_WINDOW_MENU_HEIGHT - WSM_WINDOW_SHADOW) then Exit;

  Index := Wm.Count;
  Wm.Win[Index].Id := Id;
  Wm.Win[Index].X := X;
  Wm.Win[Index].Y := Y;
  Wm.Win[Index].W := W;
  Wm.Win[Index].H := H;
  Wm.Win[Index].Minimized := False;
  Wm.Win[Index].Maximized := False;
  Wm.Win[Index].NormalX := X;
  Wm.Win[Index].NormalY := Y;
  Wm.Win[Index].NormalW := W;
  Wm.Win[Index].NormalH := H;
  ClampWindow(Wm, Index);
  Inc(Wm.Count);
  Result := True;
end;

function WsmWindowDispatch(var Wm: TWsmWindowManager; const Event: TWsmInputEvent): LongInt;
var
  Index, Idx, NX, NY, NW, NH, MaxW, MaxH, BeforeActive: LongInt;
  OldX, OldY: LongInt;
  Action: LongInt;
begin
  Action := 0;
  Wm.LastActionId := 0;

  case Event.Kind of
    WSM_EV_MOUSE_DOWN:
      begin
        Index := DockHit(Wm, Event.X, Event.Y);
        if Index >= 0 then
        begin
          BeforeActive := WsmWindowActiveId(Wm);
          Idx := Wm.Win[Index].Id;
          RestoreDockWindow(Wm, Index);
          Wm.LastActionId := Idx;
          Action := WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_RESTORED;
          if BeforeActive <> Idx then Action := Action or WSM_WINDOW_ACTION_FOCUSED;
          Exit(Action);
        end;

        Index := TopAt(Wm, Event.X, Event.Y);
        if Index < 0 then Exit(0);
        Idx := Wm.Win[Index].Id;
        if Index <> ActiveIndex(Wm) then
        begin
          RaiseWindow(Wm, Index);
          Action := Action or WSM_WINDOW_ACTION_FOCUSED or WSM_WINDOW_ACTION_REDRAW;
        end;
        Index := ActiveIndex(Wm);
        if Index < 0 then Exit(Action);
        Wm.LastActionId := Wm.Win[Index].Id;

        if (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + 8) and
           (Event.X >= Wm.Win[Index].X + Wm.Win[Index].W - 11) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 4) then
        begin
          Idx := Wm.Win[Index].Id;
          RemoveWindow(Wm, Index);
          Wm.LastActionId := Idx;
          Exit(Action or WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_CLOSED);
        end;

        if (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + 8) and
           (Event.X >= Wm.Win[Index].X + Wm.Win[Index].W - 19) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 12) then
        begin
          if Wm.Win[Index].Maximized then
          begin
            RestoreWindowGeometry(Wm, Index);
            Action := Action or WSM_WINDOW_ACTION_RESTORED;
          end
          else
          begin
            MaximizeWindow(Wm, Index);
            Action := Action or WSM_WINDOW_ACTION_MAXIMIZED;
          end;
          Exit(Action or WSM_WINDOW_ACTION_REDRAW);
        end;

        if (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + 8) and
           (Event.X >= Wm.Win[Index].X + Wm.Win[Index].W - 27) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 20) then
        begin
          Wm.Win[Index].Minimized := True;
          Wm.DragMode := 0;
          Wm.DragId := 0;
          Exit(Action or WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_MINIMIZED);
        end;

        if (Event.X >= Wm.Win[Index].X + Wm.Win[Index].W - WSM_WINDOW_RESIZE_GRIP) and
           (Event.Y >= Wm.Win[Index].Y + Wm.Win[Index].H - WSM_WINDOW_RESIZE_GRIP) then
        begin
          Wm.DragMode := 2;
          Wm.DragId := Wm.Win[Index].Id;
          Wm.DragDX := Event.X;
          Wm.DragDY := Event.Y;
          Wm.DragW := Wm.Win[Index].W;
          Wm.DragH := Wm.Win[Index].H;
          Exit(Action or WSM_WINDOW_ACTION_RESIZE_STARTED);
        end;

        if (Event.Y >= Wm.Win[Index].Y + 1) and
           (Event.Y < Wm.Win[Index].Y + WSM_WINDOW_TITLE_HEIGHT) and
           (Event.X >= Wm.Win[Index].X + 1) and
           (Event.X < Wm.Win[Index].X + Wm.Win[Index].W - 27) then
        begin
          Wm.DragMode := 1;
          Wm.DragId := Wm.Win[Index].Id;
          Wm.DragDX := Event.X - Wm.Win[Index].X;
          Wm.DragDY := Event.Y - Wm.Win[Index].Y;
          Action := Action or WSM_WINDOW_ACTION_DRAG_STARTED;
        end;
        Exit(Action);
      end;

    WSM_EV_MOUSE_MOVE:
      begin
        if Wm.DragMode = 0 then Exit(0);
        Index := FindById(Wm, Wm.DragId);
        if (Index < 0) or Wm.Win[Index].Minimized then
        begin
          Wm.DragMode := 0;
          Wm.DragId := 0;
          Exit(0);
        end;

        if Wm.DragMode = 1 then
        begin
          OldX := Wm.Win[Index].X;
          OldY := Wm.Win[Index].Y;
          NX := Event.X - Wm.DragDX;
          NY := Event.Y - Wm.DragDY;
          Wm.Win[Index].X := NX;
          Wm.Win[Index].Y := NY;
          ClampWindow(Wm, Index);
          if (OldX <> Wm.Win[Index].X) or (OldY <> Wm.Win[Index].Y) then
          begin
            Wm.LastActionId := Wm.Win[Index].Id;
            Action := WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_MOVED;
          end;
        end
        else
        begin
          NW := Wm.DragW + Event.X - Wm.DragDX;
          NH := Wm.DragH + Event.Y - Wm.DragDY;
          MaxW := Wm.ScreenW - Wm.Win[Index].X - WSM_WINDOW_SHADOW;
          MaxH := Wm.ScreenH - Wm.Win[Index].Y - WSM_WINDOW_SHADOW;
          if NW < WSM_WINDOW_MIN_WIDTH then NW := WSM_WINDOW_MIN_WIDTH;
          if NH < WSM_WINDOW_MIN_HEIGHT then NH := WSM_WINDOW_MIN_HEIGHT;
          if NW > MaxW then NW := MaxW;
          if NH > MaxH then NH := MaxH;
          if (NW <> Wm.Win[Index].W) or (NH <> Wm.Win[Index].H) then
          begin
            Wm.Win[Index].W := NW;
            Wm.Win[Index].H := NH;
            Wm.Win[Index].NormalW := NW;
            Wm.Win[Index].NormalH := NH;
            Wm.LastActionId := Wm.Win[Index].Id;
            Action := WSM_WINDOW_ACTION_REDRAW or WSM_WINDOW_ACTION_RESIZED;
          end;
        end;
        Exit(Action);
      end;

    WSM_EV_MOUSE_UP:
      begin
        Wm.DragMode := 0;
        Wm.DragId := 0;
        Exit(0);
      end;

    WSM_EV_KEY:
      begin
        Index := ActiveIndex(Wm);
        if Index < 0 then Exit(0);
        if Wm.KeyCount < High(LongInt) then Inc(Wm.KeyCount);
        Wm.LastActionId := Wm.Win[Index].Id;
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
    Win.Id := 0;
    Win.X := 0; Win.Y := 0; Win.W := 0; Win.H := 0;
    Win.Minimized := False;
    Win.Maximized := False;
    Win.NormalX := 0; Win.NormalY := 0;
    Win.NormalW := 0; Win.NormalH := 0;
  end;
end;

function WsmWindowActiveId(const Wm: TWsmWindowManager): LongInt;
var
  Index: LongInt;
begin
  Index := ActiveIndex(Wm);
  if Index < 0 then Exit(0);
  Result := Wm.Win[Index].Id;
end;

function WsmWindowLastActionId(const Wm: TWsmWindowManager): LongInt;
begin
  Result := Wm.LastActionId;
end;

function WsmWindowKeyCount(const Wm: TWsmWindowManager): LongInt;
begin
  Result := Wm.KeyCount;
end;

function WsmWindowDockCount(const Wm: TWsmWindowManager): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Minimized then Inc(Result);
end;

end.
