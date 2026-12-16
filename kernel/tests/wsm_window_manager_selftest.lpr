{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted self-test for the freestanding Vyshnia window interaction/state core. }
program wsm_window_manager_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.input, wsm.window_manager;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;
  Wm: TWsmWindowManager;
  E: TWsmInputEvent;
  Win: TWsmWindow;
  Action: LongInt;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name, ' ', Detail);
  end;
end;

function Mouse(Kind, X, Y: LongInt): TWsmInputEvent;
begin
  Result.Kind := Kind;
  Result.X := X;
  Result.Y := Y;
  Result.Key := 0;
  Result.Mods := 0;
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('usage: wsm_window_manager_selftest --selftest');
    Halt(2);
  end;

  WsmWindowManagerInit(Wm, 960, 540);
  Check('first window added', WsmWindowAdd(Wm, 1, 250, 160, 310, 190));
  Check('second window added above the first', WsmWindowAdd(Wm, 2, 410, 250, 310, 190));
  Check('frontmost window is initially active', WsmWindowActiveId(Wm) = 2);

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 300, 165));
  Check('clicking an exposed title raises the back window',
    ((Action and WSM_WINDOW_ACTION_FOCUSED) <> 0) and (WsmWindowActiveId(Wm) = 1));
  Check('title press starts a drag',
    (Action and WSM_WINDOW_ACTION_DRAG_STARTED) <> 0);

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_MOVE, 330, 200));
  Check('drag updates window geometry',
    ((Action and WSM_WINDOW_ACTION_MOVED) <> 0) and
    WsmWindowGet(Wm, 1, Win) and (Win.X = 280) and (Win.Y = 195),
    Format('action=%d x=%d y=%d', [Action, Win.X, Win.Y]));

  WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_UP, 330, 200));
  Check('button release ends drag', Wm.DragMode = 0);

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 620, 260));
  Check('clicking an exposed part of another window raises it',
    ((Action and WSM_WINDOW_ACTION_FOCUSED) <> 0) and (WsmWindowActiveId(Wm) = 2));

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 712, 254));
  Check('close control removes the selected window',
    ((Action and WSM_WINDOW_ACTION_CLOSED) <> 0) and
    (WsmWindowLastActionId(Wm) = 2) and (WsmWindowActiveId(Wm) = 1));

  E.Kind := WSM_EV_KEY;
  E.X := 0;
  E.Y := 0;
  E.Key := Ord('a');
  E.Mods := 0;
  Action := WsmWindowDispatch(Wm, E);
  Check('keyboard event reaches the active window',
    ((Action and WSM_WINDOW_ACTION_KEY) <> 0) and
    (WsmWindowLastActionId(Wm) = 1) and (WsmWindowKeyCount(Wm) = 1));

  { Resize from the bottom-right grip; pointer delta grows both dimensions. }
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 586, 381));
  Check('bottom-right grip starts resize',
    (Action and WSM_WINDOW_ACTION_RESIZE_STARTED) <> 0);
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_MOVE, 626, 411));
  Check('resize changes width and height within bounds',
    ((Action and WSM_WINDOW_ACTION_RESIZED) <> 0) and
    WsmWindowGet(Wm, 0, Win) and (Win.W = 350) and (Win.H = 220),
    Format('action=%d w=%d h=%d', [Action, Win.W, Win.H]));
  WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_UP, 626, 411));

  { Maximize button -> full work area; same button restores saved geometry. }
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 614, 198));
  Check('maximize button expands to the work area',
    ((Action and WSM_WINDOW_ACTION_MAXIMIZED) <> 0) and
    WsmWindowGet(Wm, 0, Win) and Win.Maximized and
    (Win.X = 0) and (Win.Y = 11) and (Win.W = 958) and (Win.H = 527),
    Format('action=%d x=%d y=%d w=%d h=%d', [Action, Win.X, Win.Y, Win.W, Win.H]));

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 943, 15));
  Check('maximize button restores exact saved rectangle',
    ((Action and WSM_WINDOW_ACTION_RESTORED) <> 0) and
    WsmWindowGet(Wm, 0, Win) and not Win.Maximized and
    (Win.X = 280) and (Win.Y = 195) and (Win.W = 350) and (Win.H = 220),
    Format('action=%d x=%d y=%d w=%d h=%d', [Action, Win.X, Win.Y, Win.W, Win.H]));

  { Minimize removes it from hit-testing/focus but keeps it in bounded storage. }
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 606, 198));
  Check('minimize moves the window into the dock',
    ((Action and WSM_WINDOW_ACTION_MINIMIZED) <> 0) and
    (WsmWindowActiveId(Wm) = 0) and (WsmWindowDockCount(Wm) = 1) and
    WsmWindowGet(Wm, 0, Win) and (Win.Minimized = True));

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 20, 530));
  Check('dock click restores and focuses the minimized window',
    ((Action and WSM_WINDOW_ACTION_RESTORED) <> 0) and
    ((Action and WSM_WINDOW_ACTION_FOCUSED) <> 0) and
    (WsmWindowActiveId(Wm) = 1) and (WsmWindowDockCount(Wm) = 0) and
    WsmWindowGet(Wm, 0, Win) and not Win.Minimized);

  Check('duplicate window ids are rejected while the id is live',
    not WsmWindowAdd(Wm, 1, 20, 20, 120, 80));

  WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 300, 204));
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_MOVE, 1200, 900));
  Check('drag remains inside the screen bounds',
    ((Action and WSM_WINDOW_ACTION_MOVED) <> 0) and
    WsmWindowGet(Wm, 0, Win) and
    (Win.X = 608) and (Win.Y = 318),
    Format('x=%d y=%d', [Win.X, Win.Y]));

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 950, 323));
  Check('close action leaves no active window',
    ((Action and WSM_WINDOW_ACTION_CLOSED) <> 0) and
    (WsmWindowActiveId(Wm) = 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures <> 0 then Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
