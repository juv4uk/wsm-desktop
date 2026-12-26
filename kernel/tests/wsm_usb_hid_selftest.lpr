{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест декодера USB HID Boot Protocol: словник клавіш, переходи
  натискання/відпускання, відмови на зіпсованих звітах і рух миші.
  Без пристроїв, без QEMU: лише байти звітів у пам'яті. }
program wsm_usb_hid_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.input, wsm.usb_hid;

var
  Checks, Failures: LongInt;
  { Останні події декодера: тести читають їх одразу після виклику. }
  Events: TWsmHidEventList;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if Cond then
    WriteLn('PASS ', What)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

{ Звіт клавіатури: модифікатори, резервний байт і шість слотів. }
function Kbd(Modifiers: Byte; const Keys: array of Byte): TWsmHidKeyboardReport;
var
  Slot: LongInt;
begin
  Result.Modifiers := Modifiers;
  Result.Reserved := 0;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
    Result.Keys[Slot] := WSM_HID_USAGE_NONE;
  for Slot := 0 to High(Keys) do
    if Slot <= WSM_HID_BOOT_KEYS - 1 then
      Result.Keys[Slot] := Keys[Slot];
end;

function Mouse(Buttons: Byte; X, Y: ShortInt): TWsmHidMouseReport;
begin
  Result.Buttons := Buttons;
  Result.X := X;
  Result.Y := Y;
end;

{ Один звіт у стан, що вже є; повертає кількість подій. }
function FeedKey(var State: TWsmHidKeyboardState;
  const Report: TWsmHidKeyboardReport): LongInt;
begin
  Result := WsmHidKeyboardDecode(State, Report, WSM_HID_KEYBOARD_REPORT_SIZE, Events);
end;

function FeedMouseReport(var State: TWsmHidMouseState;
  const Report: TWsmHidMouseReport): LongInt;
begin
  Result := WsmHidMouseDecode(State, Report, WSM_HID_MOUSE_REPORT_SIZE, Events);
end;

procedure CheckKeyMapping;
begin
  Check(WsmHidKeyFromUsage($04) = Ord('a'), 'usage 0x04 is the a key');
  Check(WsmHidKeyFromUsage($1D) = Ord('z'), 'usage 0x1D is the z key');
  Check(WsmHidKeyFromUsage($1E) = Ord('1'), 'usage 0x1E is the 1 key');
  Check(WsmHidKeyFromUsage($26) = Ord('9'), 'usage 0x26 is the 9 key');
  Check(WsmHidKeyFromUsage($27) = Ord('0'), 'usage 0x27 is the 0 key');
  Check(WsmHidKeyFromUsage($28) = WSM_KEY_ENTER, 'usage 0x28 is Enter');
  Check(WsmHidKeyFromUsage($29) = WSM_KEY_ESCAPE, 'usage 0x29 is Escape');
  Check(WsmHidKeyFromUsage($2A) = WSM_KEY_BACKSPACE, 'usage 0x2A is Backspace');
  Check(WsmHidKeyFromUsage($2B) = WSM_KEY_TAB, 'usage 0x2B is Tab');
  Check(WsmHidKeyFromUsage($2C) = WSM_KEY_SPACE, 'usage 0x2C is Space');
  Check(WsmHidKeyFromUsage($2D) = WSM_KEY_MINUS, 'usage 0x2D is minus');
  Check(WsmHidKeyFromUsage($2E) = WSM_KEY_EQUAL, 'usage 0x2E is equal');
  Check(WsmHidKeyFromUsage($2F) = WSM_KEY_LBRACKET, 'usage 0x2F is [');
  Check(WsmHidKeyFromUsage($30) = WSM_KEY_RBRACKET, 'usage 0x30 is ]');
  Check(WsmHidKeyFromUsage($31) = WSM_KEY_BACKSLASH, 'usage 0x31 is backslash');
  Check(WsmHidKeyFromUsage($33) = WSM_KEY_SEMICOLON, 'usage 0x33 is ;');
  Check(WsmHidKeyFromUsage($34) = WSM_KEY_QUOTE, 'usage 0x34 is quote');
  Check(WsmHidKeyFromUsage($35) = WSM_KEY_GRAVE, 'usage 0x35 is grave');
  Check(WsmHidKeyFromUsage($36) = WSM_KEY_COMMA, 'usage 0x36 is comma');
  Check(WsmHidKeyFromUsage($37) = WSM_KEY_DOT, 'usage 0x37 is dot');
  Check(WsmHidKeyFromUsage($38) = WSM_KEY_SLASH, 'usage 0x38 is slash');
  Check(WsmHidKeyFromUsage($3A) = WSM_KEY_F1, 'usage 0x3A is F1');
  Check(WsmHidKeyFromUsage($45) = WSM_KEY_F1 + 11, 'usage 0x45 is F12');
  Check(WsmHidKeyFromUsage($49) = WSM_KEY_INS, 'usage 0x49 is Insert');
  Check(WsmHidKeyFromUsage($4A) = WSM_KEY_HOME, 'usage 0x4A is Home');
  Check(WsmHidKeyFromUsage($4B) = WSM_KEY_PGUP, 'usage 0x4B is PageUp');
  Check(WsmHidKeyFromUsage($4C) = WSM_KEY_DEL, 'usage 0x4C is Delete');
  Check(WsmHidKeyFromUsage($4D) = WSM_KEY_END, 'usage 0x4D is End');
  Check(WsmHidKeyFromUsage($4E) = WSM_KEY_PGDN, 'usage 0x4E is PageDown');
  Check(WsmHidKeyFromUsage($4F) = WSM_KEY_RIGHT, 'usage 0x4F is Right');
  Check(WsmHidKeyFromUsage($50) = WSM_KEY_LEFT, 'usage 0x50 is Left');
  Check(WsmHidKeyFromUsage($51) = WSM_KEY_DOWN, 'usage 0x51 is Down');
  Check(WsmHidKeyFromUsage($52) = WSM_KEY_UP, 'usage 0x52 is Up');
  { CapsLock, порожній слот і сторінка модифікаторів не є клавішами K1. }
  Check(WsmHidKeyFromUsage($39) = 0, 'usage 0x39 (CapsLock) is not a key event');
  Check(WsmHidKeyFromUsage($00) = 0, 'usage 0x00 is not a key event');
  Check(WsmHidKeyFromUsage($E0) = 0, 'usage 0xE0 is not a key event');
end;

procedure CheckModifiers;
begin
  Check(WsmHidMods(0) = 0, 'no modifiers means no mod bits');
  Check(WsmHidMods($02) = WSM_MOD_SHIFT, 'left Shift is the shift bit');
  Check(WsmHidMods($20) = WSM_MOD_SHIFT, 'right Shift is the same shift bit');
  Check(WsmHidMods($22) = WSM_MOD_SHIFT, 'both Shifts give one shift bit');
  Check(WsmHidMods($01) = WSM_MOD_CTRL, 'left Ctrl is the ctrl bit');
  Check(WsmHidMods($10) = WSM_MOD_CTRL, 'right Ctrl is the same ctrl bit');
  Check(WsmHidMods($04) = WSM_MOD_ALT, 'left Alt is the alt bit');
  Check(WsmHidMods($40) = WSM_MOD_ALT, 'right Alt is the same alt bit');
  Check(WsmHidMods($08) = WSM_MOD_SUPER, 'left GUI is the super bit');
  Check(WsmHidMods($80) = WSM_MOD_SUPER, 'right GUI is the same super bit');
  Check(WsmHidMods($FF) = WSM_MOD_SHIFT or WSM_MOD_CTRL or WSM_MOD_ALT or
    WSM_MOD_SUPER, 'all modifier bits together');
end;

procedure CheckKeyboardTransitions;
var
  State: TWsmHidKeyboardState;
  Count: LongInt;
begin
  WsmHidKeyboardReset(State);

  Count := FeedKey(State, Kbd(0, [$04]));
  Check(Count = 1, 'pressing a key gives exactly one event');
  Check((Count = 1) and (Events[0].Kind = WSM_EV_KEY), 'the event is a key event');
  Check((Count = 1) and (Events[0].Key = Ord('a')), 'the event carries the a key code');
  Check((Count = 1) and (Events[0].X = 0) and (Events[0].Y = 0),
    'a key event carries no coordinates');

  Check(FeedKey(State, Kbd(0, [$04])) = 0, 'holding the same key gives no events');

  WsmHidKeyboardReset(State);
  Count := WsmHidKeyboardDecode(State, Kbd(0, [$04]), WSM_HID_KEYBOARD_REPORT_SIZE, Events);
  Check(Count = 1, 'shift+a reports one press');
  Check((Count = 1) and (Events[0].Mods = 0), 'no modifier bits when Shift is not pressed');
  Count := WsmHidKeyboardDecode(State, Kbd($02, [$04]), WSM_HID_KEYBOARD_REPORT_SIZE, Events);
  Check(Count = 0, 'changing only the modifier byte gives no key events');
  Check(State.Modifiers = $02, 'the modifier state is remembered');

  WsmHidKeyboardReset(State);
  Count := FeedKey(State, Kbd($02, [$04]));
  Check((Count = 1) and (Events[0].Mods = WSM_MOD_SHIFT), 'the shift bit reaches the event');

  WsmHidKeyboardReset(State);
  FeedKey(State, Kbd(0, [$04]));
  Count := FeedKey(State, Kbd(0, []));
  Check((Count = 1) and (Events[0].Key = Ord('a')), 'releasing gives the same key code');

  WsmHidKeyboardReset(State);
  FeedKey(State, Kbd(0, [$04, $05]));
  Count := FeedKey(State, Kbd(0, [$05]));
  Check(Count = 1, 'one released key of two gives one event');
  Check((Count = 1) and (Events[0].Key = Ord('a')), 'the released key is reported');

  WsmHidKeyboardReset(State);
  FeedKey(State, Kbd(0, [$04]));
  Count := FeedKey(State, Kbd(0, [$05]));
  Check(Count = 2, 'a swap of keys gives a release and a press');
  Check((Count = 2) and (Events[0].Key = Ord('a')) and (Events[1].Key = Ord('b')),
    'the release comes before the press');

  WsmHidKeyboardReset(State);
  Count := FeedKey(State, Kbd(0, [$04, $05, $06, $07, $08, $09]));
  Check(Count = 6, 'six pressed keys give six events');

  { CapsLock не має коду K1: натискання не дає події, але стан його пам'ятає,
    інакше відпускання дало б подію для клавіші, якої ніхто не натискав. }
  WsmHidKeyboardReset(State);
  Count := FeedKey(State, Kbd(0, [$39]));
  Check(Count = 0, 'an unmapped usage gives no event');
  Check(State.Keys[0] = $39, 'an unmapped usage is still remembered');
  Check(FeedKey(State, Kbd(0, [])) = 0, 'releasing an unmapped usage gives no event');
end;

procedure CheckKeyboardRefusals;
var
  State: TWsmHidKeyboardState;
  Count: LongInt;
begin
  WsmHidKeyboardReset(State);
  FeedKey(State, Kbd(0, [$04]));

  Count := WsmHidKeyboardDecode(State, Kbd(0, []), 7, Events);
  Check(Count = 0, 'a short report is refused');
  Check(State.Keys[0] = $04, 'a short report leaves the held key alone');
  Count := WsmHidKeyboardDecode(State, Kbd(0, []), 9, Events);
  Check(Count = 0, 'an oversized report is refused');
  Check(State.Keys[0] = $04, 'an oversized report leaves the held key alone');

  Count := FeedKey(State, Kbd(0, [WSM_HID_USAGE_ROLLOVER]));
  Check(Count = 0, 'a rollover report gives no events');
  Check(State.Keys[0] = $04,
    'a rollover report is not mistaken for a release of every key');

  WsmHidKeyboardReset(State);
  Count := FeedKey(State, Kbd(0, [$05, $05]));
  Check(Count = 0, 'a duplicated usage in one report is refused');
  Check(State.Keys[0] = 0, 'a refused report does not change the state');

  WsmHidKeyboardReset(State);
  Check(State.Modifiers = 0, 'reset clears the modifiers');
  Check(State.Keys[0] = 0, 'reset clears the key slots');

  { Ненульовий резервний байт не робить звіт зіпсованим. }
  WsmHidKeyboardReset(State);
  Count := WsmHidKeyboardDecode(State, Kbd(0, [$04]), WSM_HID_KEYBOARD_REPORT_SIZE, Events);
  Check(Count = 1, 'a clean press is accepted before the reserved byte test');
  WsmHidKeyboardReset(State);
  Count := FeedKey(State, Kbd(0, [$04]));
  Check(Count = 1, 'the reserved byte does not reject a real report');
end;

procedure CheckMouse;
var
  State: TWsmHidMouseState;
  Count: LongInt;
begin
  WsmHidMouseReset(State);

  Count := WsmHidMouseDecode(State, Mouse(0, 5, -3), WSM_HID_MOUSE_REPORT_SIZE, Events);
  Check(Count = 1, 'a move gives one event');
  Check((Count = 1) and (Events[0].Kind = WSM_EV_MOUSE_MOVE), 'the event is a move');
  Check((Count = 1) and (Events[0].X = 5) and (Events[0].Y = -3),
    'the move carries the delta unchanged: HID Y already points down the screen');

  Check(FeedMouseReport(State, Mouse(0, 0, 0)) = 0, 'no motion and no buttons give no events');

  Count := FeedMouseReport(State, Mouse($01, 0, 0));
  Check((Count = 1) and (Events[0].Kind = WSM_EV_MOUSE_DOWN), 'left button press gives a down event');
  Check((Count = 1) and (Events[0].Key = 0) and (Events[0].Mods = 0),
    'a button event carries no key or modifiers');
  Check(FeedMouseReport(State, Mouse($01, 0, 0)) = 0, 'holding the button gives no events');

  Count := FeedMouseReport(State, Mouse($02, 0, 0));
  Check((Count = 2) and (Events[0].Kind = WSM_EV_MOUSE_UP),
    'releasing the left button while pressing the right gives an up first');
  Check((Count = 2) and (Events[1].Kind = WSM_EV_MOUSE_MENU),
    'the right button opens the menu');

  Count := FeedMouseReport(State, Mouse(0, 0, 0));
  Check((Count = 1) and (Events[0].Kind = WSM_EV_MOUSE_UP), 'releasing the right button gives an up');

  Count := FeedMouseReport(State, Mouse($04, 0, 0));
  Check((Count = 1) and (Events[0].Kind = WSM_EV_MOUSE_DOWN), 'the middle button gives a down event');

  Count := WsmHidMouseDecode(State, Mouse(0, 1, 1), 2, Events);
  Check(Count = 0, 'a short mouse report is refused');
  Check(State.Buttons = $04, 'a refused mouse report leaves the buttons alone');

  { Старші біти маски Boot-миша не визначає: вони не мають ставати кнопками. }
  WsmHidMouseReset(State);
  Count := FeedMouseReport(State, Mouse($F8, 0, 0));
  Check(Count = 0, 'undefined button bits are ignored');
  Check(State.Buttons = 0, 'undefined button bits are not remembered as a button');

  Count := WsmHidMouseDecode(State, Mouse($08, 7, 0), WSM_HID_MOUSE_REPORT_SIZE, Events);
  Check((Count = 1) and (Events[0].Kind = WSM_EV_MOUSE_MOVE) and (Events[0].X = 7),
    'a move with an undefined button bit gives only the move');

  WsmHidMouseReset(State);
  Check(State.Buttons = 0, 'mouse reset clears the buttons');
end;

begin
  Failures := 0;
  Checks := 0;
  CheckKeyMapping;
  CheckModifiers;
  CheckKeyboardTransitions;
  CheckKeyboardRefusals;
  CheckMouse;
  WriteLn('WSM_USB_HID_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_USB_HID_SELFTEST_OK');
end.
