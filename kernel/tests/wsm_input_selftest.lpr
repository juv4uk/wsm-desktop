{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест freestanding PS/2 decoder and vy_events-compatible input queue. }
program wsm_input_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.input, cwstring;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  I, HeldKey, HeldScan, HeldMods: LongInt;
  HeldExtended: Boolean;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('usage: wsm_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Keyboard Set 1 ==');
  WsmInputInit(100, 80);
  WsmInputFeedRaw($1E);  { a make }
  Check('letter make becomes evKey', WsmInputPop(E) and (E.Kind = WSM_EV_KEY) and (E.Key = Ord('a')), '');
  Check('pressed key is exposed to the kernel adapter',
    WsmInputHeldKey(HeldKey, HeldScan, HeldExtended, HeldMods) and
    (HeldKey = Ord('a')) and (HeldScan = $1E) and (not HeldExtended), '');
  WsmInputFeedRaw($9E);  { a break }
  Check('key release clears physical held-key state',
    not WsmInputHeldKey(HeldKey, HeldScan, HeldExtended, HeldMods), '');
  Check('key release does not create duplicate key event', not WsmInputPop(E), '');
  WsmInputFeedKey(Ord('b'), WSM_MOD_SHIFT);
  Check('kernel adapter can enqueue a repeat with current modifiers',
    WsmInputPop(E) and (E.Kind = WSM_EV_KEY) and
    (E.Key = Ord('b')) and (E.Mods = WSM_MOD_SHIFT), '');

  WsmInputFeedRaw($2A);  { left shift down }
  WsmInputFeedRaw($1E);
  Check('modifier state is attached to key event', WsmInputPop(E) and
    (E.Kind = WSM_EV_KEY) and (E.Key = Ord('a')) and (E.Mods = WSM_MOD_SHIFT), '');
  WsmInputFeedRaw($AA);  { left shift up }

  WsmInputFeedRaw($E0);
  WsmInputFeedRaw($4B);
  Check('extended left arrow is decoded', WsmInputPop(E) and
    (E.Kind = WSM_EV_KEY) and (E.Key = WSM_KEY_LEFT), '');

  WriteLn('== Mouse packet ==');
  WsmInputInit(100, 80);
  MousePacket($08, $05, $FD); { dx=+5, dy=-3 }
  Check('relative movement produces event', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 55) and (E.Y = 43), '');
  Check('mouse position tracks decoded coordinates',
    (WsmInputMouseX = 55) and (WsmInputMouseY = 43), '');

  WriteLn('== Fractional relative pointer speed ==');
  WsmInputInit(100, 80);
  Check('half-speed ratio is accepted', WsmInputSetMouseScale(1, 2), '');
  MousePacket($08, $01, $00);
  Check('half-pixel remainder is retained', (not WsmInputPop(E)) and (WsmInputMouseX = 50), '');
  MousePacket($08, $01, $00);
  Check('two half steps produce one pixel',
    WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 51), '');
  Check('one-and-a-half speed ratio is accepted', WsmInputSetMouseScale(3, 2), '');
  MousePacket($08, $01, $00);
  Check('one-and-a-half speed preserves first fractional step',
    WsmInputPop(E) and (E.X = 52), '');
  MousePacket($08, $01, $00);
  Check('one-and-a-half speed carries the remainder',
    WsmInputPop(E) and (E.X = 54), '');
  Check('invalid speed ratio is rejected', not WsmInputSetMouseScale(0, 1), '');
  MousePacket($08, $01, $00);
  Check('invalid ratio leaves previous scale active',
    WsmInputPop(E) and (E.X = 55), '');

  MousePacket($09, $00, $00); { left down }
  Check('left button down becomes evMouseDown', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_DOWN), '');
  MousePacket($08, $00, $00); { left up }
  Check('left button up becomes evMouseUp', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_UP), '');
  MousePacket($0A, $00, $00); { right down }
  Check('right button down becomes evMouseMenu', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MENU), '');
  MousePacket($08, $00, $00); { right up }
  Check('right button up releases the open context gesture', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_UP), '');

  WriteLn('== Absolute pointer ==');
  WsmInputInit(100, 80);
  WsmInputFeedAbsolute(10, 20, 0);
  Check('absolute position produces event', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 10) and (E.Y = 20), '');
  WsmInputFeedAbsolute(10, 20, 1);
  Check('absolute left down', WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_DOWN), '');
  MousePacket($08, $00, $00);
  Check('empty PS/2 packet keeps the absolute button down', not WsmInputPop(E), '');
  WsmInputFeedAbsolute(500, -5, 0);
  Check('absolute position clamps', WsmInputPop(E) and (E.X = 99) and (E.Y = 0), '');
  Check('absolute left up', WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_UP), '');

  WriteLn('== Coalescing ==');
  WsmInputInit(100, 80);
  WsmInputFeedAbsolute(1, 1, 0);
  WsmInputFeedAbsolute(2, 2, 0);
  WsmInputFeedAbsolute(3, 3, 0);
  WsmInputFeedAbsolute(3, 3, 1);
  WsmInputFeedAbsolute(4, 4, 1);
  WsmInputFeedAbsolute(5, 5, 1);
  Check('queued moves collapse to the latest', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 3), '');
  Check('button press keeps its place', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_DOWN) and (E.X = 3), '');
  Check('moves after the press collapse too', WsmInputPop(E) and
    (E.Kind = WSM_EV_MOUSE_MOVE) and (E.X = 5), '');
  Check('nothing left', not WsmInputPop(E), '');

  WriteLn('== Synchronisation and clipping ==');
  WsmInputInit(10, 10);
  WsmInputFeedRaw($100 or $00);  { invalid first byte }
  WsmInputFeedRaw($100 or $08);
  WsmInputFeedRaw($100 or $7F);
  WsmInputFeedRaw($100 or $7F);
  Check('bad packet header is dropped and next packet resynchronises',
    WsmInputPop(E) and (E.Kind = WSM_EV_MOUSE_MOVE), '');
  Check('mouse coordinates clamp to surface',
    (WsmInputMouseX = 9) and (WsmInputMouseY = 0), '');

  WriteLn('== Bounded queue ==');
  WsmInputInit(100, 80);
  for I := 1 to 300 do
    WsmInputFeedRaw($1E);
  Check('event queue stays bounded', WsmInputDropped = 44,
    Format('dropped=%d', [WsmInputDropped]));
  Check('queue remains readable after overflow', WsmInputPop(E) and (E.Key = Ord('a')), '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures <> 0 then Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
