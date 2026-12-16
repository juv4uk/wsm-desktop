{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест freestanding PS/2 decoder and vy_events-compatible input queue. }
program wsm_input_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.input;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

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

procedure MousePacket(Flags, DX, DY: Byte);
begin
  WsmInputFeedRaw($100 or Flags);
  WsmInputFeedRaw($100 or DX);
  WsmInputFeedRaw($100 or DY);
end;

var
  E: TWsmInputEvent;
  I: LongInt;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('usage: wsm_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Keyboard Set 1 ==');
  WsmInputInit(100, 80);
  WsmInputFeedRaw($1E);  { a make }
  Check('letter make becomes evKey', WsmInputPop(E) and (E.Kind = WSM_EV_KEY) and (E.Key = Ord('a')));
  WsmInputFeedRaw($9E);  { a break }
  Check('key release does not create duplicate key event', not WsmInputPop(E));

  WsmInputFeedRaw($2A);  { left shift down }
  WsmInputFeedRaw($1E);
  Check('modifier state is attached to key event', WsmInputPop(E) and
    (E.Kind = WSM_EV_KEY) and (E.Key = Ord('a')) and (E.Mods = WSM_MOD_SHIFT));
  WsmInputFeedRaw($AA);  { left shift up }

  WsmInputFeedRaw($E0);
  WsmInputFeedRaw($4B);
  Check('extended left arrow is decoded', WsmInputPop(E) and
    (E.Kind = WSM_EV_KEY) and (E.Key = WSM_KEY_LEFT));

  WriteLn('== Independent left/right modifiers ==');

  WsmInputInit(100, 80);
  WsmInputFeedRaw($1D);                       { left Ctrl down }
  WsmInputFeedRaw($E0); WsmInputFeedRaw($1D);  { right Ctrl down }
  WsmInputFeedRaw($9D);                       { left Ctrl up }
  WsmInputFeedRaw($1E);                       { a down }
  Check('releasing left Ctrl preserves right Ctrl state',
    WsmInputPop(E) and (E.Key = Ord('a')) and (E.Mods = WSM_MOD_CTRL));

  WsmInputInit(100, 80);
  WsmInputFeedRaw($38);                       { left Alt down }
  WsmInputFeedRaw($E0); WsmInputFeedRaw($38);  { right Alt down }
  WsmInputFeedRaw($B8);                       { left Alt up }
  WsmInputFeedRaw($1E);                       { a down }
  Check('releasing left Alt preserves right Alt state',
    WsmInputPop(E) and (E.Key = Ord('a')) and (E.Mods = WSM_MOD_ALT));

  WsmInputInit(100, 80);
  WsmInputFeedRaw($E0); WsmInputFeedRaw($5B);  { left Super down }
  WsmInputFeedRaw($E0); WsmInputFeedRaw($5C);  { right Super down }
  WsmInputFeedRaw($E0); WsmInputFeedRaw($DB);  { left Super up }
  Check('releasing one Super side does not emit the Dock action',
    not WsmInputPop(E));
  WsmInputFeedRaw($12);                       { e down }
  Check('remaining right Super is still attached to E',
    WsmInputPop(E) and (E.Key = Ord('e')) and (E.Mods = WSM_MOD_SUPER));
  WsmInputFeedRaw($E0); WsmInputFeedRaw($DC);  { right Super up }
  Check('used Super chord does not emit a synthetic Dock action',
    not WsmInputPop(E));

  WsmInputInit(100, 80);
  WsmInputFeedRaw($E0); WsmInputFeedRaw($5B);  { left Super down }
  WsmInputFeedRaw($E0); WsmInputFeedRaw($DB);  { left Super up }
  Check('a clean Super tap emits kSuper exactly once',
    WsmInputPop(E) and (E.Kind = WSM_EV_KEY) and
    (E.Key = WSM_KEY_SUPER) and (E.Mods = 0));
  Check('clean Super tap leaves no duplicate action', not WsmInputPop(E));

  WsmInputInit(100, 80);
  WsmInputFeedRaw($2A);                       { Shift down }
  WsmInputFeedRaw($38);                       { Alt down }
  WsmInputFeedRaw($B8);                       { Alt up }
  Check('clean Alt+Shift release emits layout action',
    WsmInputPop(E) and (E.Kind = WSM_EV_KEY) and
    (E.Key = WSM_KEY_LAYOUT) and (E.Mods = WSM_MOD_SHIFT));

  WsmInputInit(100, 80);
  WsmInputFeedRaw($2A);                       { Shift down }
  WsmInputFeedRaw($38);                       { Alt down }
  WsmInputFeedRaw($1E);                       { a down during chord }
  WsmInputFeedRaw($9E);                       { a up }
  WsmInputFeedRaw($B8);                       { Alt up }
  Check('Alt+Shift+letter emits the key, not a layout action',
    WsmInputPop(E) and (E.Key = Ord('a')) and
    (E.Mods = (WSM_MOD_SHIFT or WSM_MOD_ALT)));
  Check('used Alt+Shift chord has no synthetic action',
    not WsmInputPop(E));

  WriteLn('== Mouse packet ==');
  WsmInputInit(100, 80);
  MousePacket($08, $05, $FD); { dx=+5, dy=-3 }
  Check('relative movement produces event', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 55) and (E.Y = 43));
  Check('mouse position tracks decoded coordinates',
    (WsmInputMouseX = 55) and (WsmInputMouseY = 43));

  MousePacket($09, $00, $00); { left down }
  Check('left button down becomes evMouseDown', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_DOWN));
  MousePacket($08, $00, $00); { left up }
  Check('left button up becomes evMouseUp', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_UP));
  MousePacket($0A, $00, $00); { right down }
  Check('right button down becomes evMouseMenu', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MENU));

  WriteLn('== Absolute pointer ==');
  WsmInputInit(100, 80);
  WsmInputFeedAbsolute(10, 20, 0);
  Check('absolute position produces event', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 10) and (E.Y = 20));
  WsmInputFeedAbsolute(10, 20, 1);
  Check('absolute left down', WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_DOWN));
  MousePacket($08, $00, $00);
  Check('empty PS/2 packet keeps the absolute button down', not WsmInputPop(E));
  WsmInputFeedAbsolute(500, -5, 0);
  Check('absolute position clamps', WsmInputPop(E) and (E.X = 99) and (E.Y = 0));
  Check('absolute left up', WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_UP));

  WriteLn('== Synchronisation and clipping ==');
  WsmInputInit(10, 10);
  WsmInputFeedRaw($100 or $00);  { invalid first byte }
  WsmInputFeedRaw($100 or $08);
  WsmInputFeedRaw($100 or $7F);
  WsmInputFeedRaw($100 or $7F);
  Check('bad packet header is dropped and next packet resynchronises',
    WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_MOVE));
  Check('mouse coordinates clamp to surface',
    (WsmInputMouseX = 9) and (WsmInputMouseY = 0));

  WriteLn('== Bounded queue ==');
  WsmInputInit(100, 80);
  for I := 1 to 300 do
    WsmInputFeedRaw($1E);
  Check('event queue stays bounded', WsmInputDropped = 44,
    Format('dropped=%d', [WsmInputDropped]));
  Check('queue remains readable after overflow', WsmInputPop(E) and (E.Key = Ord('a')));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures <> 0 then Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
