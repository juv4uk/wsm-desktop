{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted self-test for the freestanding Vyshnia window interaction core. }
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
  Check('button release ends drag', not Wm.Dragging);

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

  WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 300, 204));
  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_MOVE, 1200, 900));
  Check('drag remains inside the screen bounds',
    ((Action and WSM_WINDOW_ACTION_MOVED) <> 0) and
    WsmWindowGet(Wm, 0, Win) and
    (Win.X = 648) and (Win.Y = 348),
    Format('x=%d y=%d', [Win.X, Win.Y]));

  Check('duplicate window ids are rejected while the id is live',
    not WsmWindowAdd(Wm, 1, 20, 20, 120, 80));

  Action := WsmWindowDispatch(Wm, Mouse(WSM_EV_MOUSE_DOWN, 950, 352));
  Check('close action leaves no active window',
    ((Action and WSM_WINDOW_ACTION_CLOSED) <> 0) and
    (WsmWindowActiveId(Wm) = 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures <> 0 then Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
