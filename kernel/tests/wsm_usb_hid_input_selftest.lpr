{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест мосту «звіт USB HID → черга K1»: клавіші, «Вишня» й розкладка на
  самому модифікаторі, миша як зсув від позиції K1, межі кадру, кнопки й
  переповнення тієї самої черги. Без пристроїв, без QEMU: лише байти звітів
  у пам'яті й публічні виклики K1. }
program wsm_usb_hid_input_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.input, wsm.usb_hid, wsm.usb_hid_input;

const
  FrameWidth = 80;
  FrameHeight = 25;

var
  Checks, Failures: LongInt;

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

{ Скільки подій зараз у черзі K1. }
function QueueLen: LongInt;
var
  Event: TWsmInputEvent;
begin
  Result := 0;
  while WsmInputPop(Event) do
    Inc(Result);
end;

{ Чи наступна подія черги - клавіша з таким кодом і такими модифікаторами. }
function NextKey(out Key, Mods: LongInt): Boolean;
var
  Event: TWsmInputEvent;
begin
  Result := WsmInputPop(Event);
  Key := -1;
  Mods := -1;
  if Result then
  begin
    Result := Event.Kind = WSM_EV_KEY;
    Key := Event.Key;
    Mods := Event.Mods;
  end;
end;

function NextEvent(out Event: TWsmInputEvent): Boolean;
begin
  Result := WsmInputPop(Event);
end;

{ Свіжий старт: порожня черга K1, курсор у центрі кадру, чистий міст. }
procedure Fresh;
begin
  WsmInputInit(FrameWidth, FrameHeight);
  WsmHidInputReset;
end;

function Feed(const Report: TWsmHidKeyboardReport): LongInt;
begin
  Result := WsmHidInputKeyboard(Report, WSM_HID_KEYBOARD_REPORT_SIZE);
end;

function FeedMouse(const Report: TWsmHidMouseReport): Boolean;
begin
  Result := WsmHidInputMouse(Report, WSM_HID_MOUSE_REPORT_SIZE);
end;

procedure CheckKeyboard;
var
  Key, Mods: LongInt;
  Event: TWsmInputEvent;
  Count: LongInt;
begin
  Fresh;

  { Натискання літери доходить до черги з кодом K1, а не з кодом HID. }
  Count := Feed(Kbd(0, [$04]));
  Check((Count = 1) and (WsmHidInputFed = 1), 'a fresh key press gives one event and one feed');
  Check(NextKey(Key, Mods) and (Key = Ord('a')) and (Mods = 0),
    'the letter reaches the K1 queue as an ASCII key with no modifiers');
  Check(QueueLen = 0, 'the press leaves nothing else in the queue');

  { Зміна самих модифікаторів не є подією клавіші. }
  Check(Feed(Kbd($02, [$04])) = 0, 'holding the same key with Shift gives no key event');
  Check(QueueLen = 0, 'a modifier change alone leaves the queue empty');

  { Відпускання несе модифікатори того звіту, у якому воно сталося. }
  Count := Feed(Kbd(0, []));
  Check((Count = 1) and NextKey(Key, Mods) and (Key = Ord('a')) and (Mods = 0),
    'the release is a key event with the modifiers of its own report');

  { Дві клавіші в одному звіті дають дві події в порядку слотів. }
  Fresh;
  Check(Feed(Kbd(0, [$04, $05])) = 2, 'two new keys in one report give two events');
  Check(NextKey(Key, Mods) and (Key = Ord('a')), 'the first slot comes first');
  Check(NextKey(Key, Mods) and (Key = Ord('b')), 'the second slot comes second');

  { Відпускання перед натисканням: швидке повторне натискання не губиться,
    а клавіша, яку тримають далі, не дає ані натискання, ані відпускання. }
  Count := Feed(Kbd(0, [$05, $06]));
  Check(Count = 2, 'one release and one new press in one report give two events');
  Check(NextKey(Key, Mods) and (Key = Ord('a')), 'the released key comes first');
  Check(NextKey(Key, Mods) and (Key = Ord('c')), 'then the newly pressed key');
  Check(QueueLen = 0, 'the key that is still held gives nothing');

  { Службові коди й повторене використання - відмова, а не «відпустили все». }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the key is pressed before the damaged report');
  QueueLen;
  Check(Feed(Kbd(0, [$01])) = 0, 'ErrorRollOver is refused');
  Check(Feed(Kbd(0, [$04, $04])) = 0, 'a repeated usage in one report is refused');
  Check(QueueLen = 0, 'a refused report pushes no phantom release');
  Check(Feed(Kbd(0, [])) = 1, 'the still held key is released by the next honest report');

  { Невідповідна довжина теж відмова. }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the key is pressed before the short report');
  QueueLen;
  Check(WsmHidInputKeyboard(Kbd(0, []), 7) = 0, 'a short keyboard report is refused');
  Check(QueueLen = 0, 'a short report pushes nothing');
end;

procedure CheckModifierTaps;
var
  Key, Mods: LongInt;
  Count: LongInt;
begin
  { «Вишня»: натиснули й відпустили саму Super. Звіт HID мовчить про це,
    бо коду клавіші немає; міст мусить дати ту саму подію, що й PS/2. }
  Fresh;
  Check(Feed(Kbd($08, [])) = 0, 'pressing Super alone gives no key event');
  Count := Feed(Kbd(0, []));
  Check((Count = 0) and (WsmHidInputFed = 1),
    'releasing an unused Super adds exactly one event of its own');
  Check(NextKey(Key, Mods) and (Key = WSM_KEY_SUPER) and (Mods = 0),
    'the Super tap reaches the queue as WSM_KEY_SUPER');

  { Super разом із клавішею - це не «Вишня». }
  Fresh;
  Check(Feed(Kbd($08, [$04])) = 1, 'Super with a letter gives only the letter');
  Check(NextKey(Key, Mods) and (Key = Ord('a')) and ((Mods and WSM_MOD_SUPER) <> 0),
    'the letter carries the Super modifier');
  Count := Feed(Kbd(0, []));
  Check(Count = 1, 'releasing both gives only the letter release');
  Check(NextKey(Key, Mods) and (Key = Ord('a')), 'the release is the letter');
  Check(QueueLen = 0, 'a used Super adds no tap');

  { Alt+Shift без інших клавіш - перемикання розкладки. }
  Fresh;
  Check(Feed(Kbd($06, [])) = 0, 'Alt and Shift alone give no key event');
  Check(Feed(Kbd(0, [])) = 0, 'releasing them gives no decoder event');
  Check(WsmHidInputFed = 1, 'releasing an unused Alt+Shift adds exactly one event');
  Check(NextKey(Key, Mods) and (Key = WSM_KEY_LAYOUT),
    'the Alt+Shift tap reaches the queue as WSM_KEY_LAYOUT');

  { Alt+Shift разом із клавішею - це не перемикання розкладки. }
  Fresh;
  Check(Feed(Kbd($06, [$04])) = 1, 'Alt+Shift with a letter gives only the letter');
  QueueLen;
  Check(Feed(Kbd(0, [])) = 1, 'releasing everything gives only the letter release');
  Check(NextKey(Key, Mods) and (Key = Ord('a')), 'the only event is the letter release');
  Check(QueueLen = 0, 'a used Alt+Shift adds no layout switch');
end;

procedure CheckMouse;
var
  Event: TWsmInputEvent;
  Count: LongInt;
begin
  Fresh;
  Check((WsmInputMouseX = FrameWidth div 2) and (WsmInputMouseY = FrameHeight div 2),
    'K1 starts with the cursor in the centre of the frame');

  { Звіт миші дає зсув; позицію рахує K1, тож черга бачить готові координати. }
  Check(FeedMouse(Mouse(0, 5, 3)), 'a mouse report with a shift is accepted');
  Check((WsmInputMouseX = FrameWidth div 2 + 5) and (WsmInputMouseY = FrameHeight div 2 - 3),
    'the shift moves the cursor right and up');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_MOVE) and
    (Event.X = FrameWidth div 2 + 5) and (Event.Y = FrameHeight div 2 - 3),
    'the queue gets an absolute move event with the new position');

  { Межі кадру тримає K1, а не міст: за край курсор не виходить.
    Додатний Y у звіті - рух угору, тому він зменшує екранну координату. }
  Check(FeedMouse(Mouse(0, 120, -120)), 'a shift past the edge is accepted');
  Check((WsmInputMouseX = FrameWidth - 1) and (WsmInputMouseY = FrameHeight - 1),
    'the cursor stops at the right and bottom edges');
  Check(FeedMouse(Mouse(0, -120, 120)), 'a shift past the opposite edge is accepted');
  Check((WsmInputMouseX = 0) and (WsmInputMouseY = 0),
    'the cursor stops at the left and top edges');

  { Кнопки: ліва й середня - натискання, права - меню, як у PS/2-шляху. }
  Fresh;
  Check(FeedMouse(Mouse($01, 0, 0)), 'the left button report is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_DOWN),
    'the left button gives a down event');
  Check(FeedMouse(Mouse($01, 0, 0)), 'holding the left button is accepted');
  Check(QueueLen = 0, 'holding a button gives no new event');

  Check(FeedMouse(Mouse($02, 0, 0)), 'switching to the right button is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_UP),
    'releasing the left button comes first');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_MENU),
    'the right button opens the menu');
  Check(QueueLen = 0, 'the button switch gives exactly two events');

  Check(FeedMouse(Mouse($04, 0, 0)), 'switching to the middle button is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_UP),
    'releasing the right button comes first');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_DOWN),
    'the middle button gives a down event');

  { Невідповідна довжина - відмова: ні руху, ні кнопок. }
  Fresh;
  Count := 0;
  Check(not WsmHidInputMouse(Mouse(0, 4, 4), 2), 'a short mouse report is refused');
  Check((WsmInputMouseX = FrameWidth div 2) and (WsmInputMouseY = FrameHeight div 2),
    'a refused report does not move the cursor');
  Check(QueueLen = 0, 'a refused report pushes nothing');
  Check(Count = 0, 'the refused report produced no events');

  { Старші біти маски Boot-миша не є кнопками. }
  Check(FeedMouse(Mouse($F8, 0, 0)), 'a report with undefined button bits is accepted');
  Check(QueueLen = 0, 'undefined button bits give no event');
end;

procedure CheckSharedQueue;
var
  Index: LongInt;
begin
  { Міст не має власної черги: переповнення рахує K1, а не він. }
  Fresh;
  for Index := 1 to 200 do
  begin
    Feed(Kbd(0, [$04]));
    Feed(Kbd(0, []));
  end;
  Check(WsmInputDropped > 0, 'overflowing the shared queue is counted by K1');
  Check(WsmInputDropped + QueueLen = 400,
    'every event either reached the queue or was counted as dropped');
  Check(WsmHidInputFed = 400, 'the bridge reports everything it handed over');
end;

begin
  Failures := 0;
  Checks := 0;
  CheckKeyboard;
  CheckModifierTaps;
  CheckMouse;
  CheckSharedQueue;
  WriteLn('WSM_USB_HID_INPUT_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_USB_HID_INPUT_SELFTEST_OK');
end.
