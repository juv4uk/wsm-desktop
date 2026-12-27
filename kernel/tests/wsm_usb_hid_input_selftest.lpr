{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест мосту «звіт USB HID → черга K1».

  Головне, що тут доводиться: USB-клавіатура дає черзі те саме, що й PS/2 -
  одну подію на натискання, без події на відпускання (у `TWsmInputEvent`
  немає біта «натиснуто/відпущено», а `WsmInputHeldKey` пише лише PS/2-шлях),
  і ту саму «Вишню» та перемикання розкладки на самому модифікаторі.

  Без пристроїв, без QEMU: лише байти звітів у пам'яті й публічні виклики K1. }
program wsm_usb_hid_input_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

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

{ Скільки подій зараз у черзі K1; черга спорожніє. }
function QueueLen: LongInt;
var
  Event: TWsmInputEvent;
begin
  Result := 0;
  while WsmInputPop(Event) do
    Inc(Result);
end;

{ Наступна подія черги, якщо це клавіша з таким кодом. }
function NextIsKey(Key: LongInt): Boolean;
var
  Event: TWsmInputEvent;
begin
  Result := WsmInputPop(Event) and (Event.Kind = WSM_EV_KEY) and (Event.Key = Key);
end;

{ Наступна подія черги - клавіша з таким кодом і такими модифікаторами. }
function NextIsKeyWith(Key, Mods: LongInt): Boolean;
var
  Event: TWsmInputEvent;
begin
  Result := WsmInputPop(Event) and (Event.Kind = WSM_EV_KEY) and
    (Event.Key = Key) and (Event.Mods = Mods);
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

{ --- Клавіші: одна подія на натискання, жодної на відпускання --- }

procedure CheckKeyboard;
var
  Count: LongInt;
begin
  Fresh;

  { Натискання доходить до черги з кодом K1, а не з кодом HID. }
  Count := Feed(Kbd(0, [$04]));
  Check((Count = 1) and (WsmHidInputFed = 1), 'a fresh key press is one change and one fed event');
  Check(NextIsKeyWith(Ord('a'), 0), 'the letter reaches the queue as an ASCII key with no modifiers');
  Check(QueueLen = 0, 'the press leaves nothing else in the queue');

  { Відпускання не є подією черги: інакше текст надрукувався б двічі. }
  Count := Feed(Kbd(0, []));
  Check(Count = 1, 'the decoder reports the release as one change');
  Check(WsmHidInputFed = 1, 'the release is not handed to the queue');
  Check(QueueLen = 0, 'the queue stays empty after the release');

  { Зміна самих модифікаторів теж не подія клавіші. }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the key is pressed');
  QueueLen;
  Check(Feed(Kbd($02, [$04])) = 0, 'holding the same key with Shift is no change');
  Check(QueueLen = 0, 'a modifier change alone leaves the queue empty');
  Check(Feed(Kbd(0, [$04])) = 0, 'dropping Shift with the key held is no change');
  Check(QueueLen = 0, 'and it still leaves the queue empty');

  { Модифікатори беруться зі звіту натискання. }
  Fresh;
  Check(Feed(Kbd($02, [$04])) = 1, 'Shift with a letter is one press');
  Check(NextIsKeyWith(Ord('a'), WSM_MOD_SHIFT), 'the letter carries Shift');
  Check(WsmHidInputFed = 1, 'and only one event reached the queue');

  { Дві клавіші в одному звіті - дві події в порядку слотів. }
  Fresh;
  Check(Feed(Kbd(0, [$04, $05])) = 2, 'two new keys in one report are two changes');
  Check(WsmHidInputFed = 2, 'both presses reach the queue');
  Check(NextIsKey(Ord('a')), 'the first slot comes first');
  Check(NextIsKey(Ord('b')), 'the second slot comes second');
  Check(QueueLen = 0, 'nothing else is queued');

  { Відпускання й натискання в одному звіті: до черги йде лише натискання. }
  Fresh;
  Check(Feed(Kbd(0, [$04, $05])) = 2, 'two keys are held');
  QueueLen;
  Count := Feed(Kbd(0, [$05, $06]));
  Check(Count = 2, 'one release and one new press are two changes');
  Check(WsmHidInputFed = 3, 'only the new press is added to the two earlier ones');
  Check(NextIsKey(Ord('c')), 'the newly pressed key is the only queued event');
  Check(QueueLen = 0, 'the released key gives no queue event and the held key nothing');

  { Службові коди, повторене використання й короткий звіт - відмова. }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the key is pressed before the damaged reports');
  QueueLen;
  Check(Feed(Kbd(0, [$01])) = 0, 'ErrorRollOver is refused');
  Check(Feed(Kbd(0, [$04, $04])) = 0, 'a repeated usage in one report is refused');
  Check(WsmHidInputKeyboard(Kbd(0, [$04]), 7) = 0, 'a short keyboard report is refused');
  Check(WsmHidInputFed = 1, 'a refused report hands nothing to the queue');
  Check(QueueLen = 0, 'a refused report pushes no phantom release');
  Check(Feed(Kbd(0, [])) = 1, 'the still held key is released by the next honest report');
  Check(QueueLen = 0, 'and that release still gives no queue event');

  { Повторення того самого звіту нічого не додає. }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the key is pressed once');
  Check(Feed(Kbd(0, [$04])) = 0, 'the same report again is no change');
  Check(WsmHidInputFed = 1, 'the queue still got exactly one event');
end;

{ --- «Вишня» й розкладка на самому модифікаторі --- }

procedure CheckModifierTaps;
begin
  { Натиснули й відпустили саму Super. Звіт HID мовчить про це, бо коду
    клавіші немає; міст мусить дати ту саму подію, що й PS/2. }
  Fresh;
  Check(Feed(Kbd($08, [])) = 0, 'pressing Super alone is no key change');
  Check(Feed(Kbd(0, [])) = 0, 'releasing it is no key change either');
  Check(WsmHidInputFed = 1, 'an unused Super adds exactly one event of its own');
  Check(NextIsKey(WSM_KEY_SUPER), 'the Super tap reaches the queue as WSM_KEY_SUPER');
  Check(QueueLen = 0, 'and nothing else');

  { Super разом із клавішею - це не «Вишня». }
  Fresh;
  Check(Feed(Kbd($08, [$04])) = 1, 'Super with a letter gives only the letter');
  Check(NextIsKeyWith(Ord('a'), WSM_MOD_SUPER), 'the letter carries the Super modifier');
  Check(Feed(Kbd(0, [])) = 1, 'releasing both is one key change');
  Check(WsmHidInputFed = 1, 'the release adds nothing to the queue');
  Check(QueueLen = 0, 'a used Super adds no tap');

  { Клавішу тримали, потім натиснули й відпустили Super: «Вишні» немає,
    бо Super таки щось натискав. Відпускання клавіші не робить Super
    використаним - ознаку ставить лише натискання. }
  Fresh;
  Check(Feed(Kbd(0, [$04])) = 1, 'the letter is held');
  Check(Feed(Kbd($08, [$04])) = 0, 'pressing Super while the letter is held is no change');
  Check(Feed(Kbd($08, [])) = 1, 'releasing the letter is one change');
  Check(Feed(Kbd(0, [])) = 0, 'releasing Super is no key change');
  Check(WsmHidInputFed = 2, 'the queue got the letter and the Super tap');
  Check(NextIsKey(Ord('a')), 'first comes the letter press');
  Check(NextIsKey(WSM_KEY_SUPER), 'then the Super tap, because Super pressed no key');
  Check(QueueLen = 0, 'the letter release is not queued');

  { Alt+Shift без інших клавіш - перемикання розкладки. }
  Fresh;
  Check(Feed(Kbd($06, [])) = 0, 'Alt and Shift alone are no key change');
  Check(Feed(Kbd(0, [])) = 0, 'releasing them is no key change');
  Check(WsmHidInputFed = 1, 'an unused Alt+Shift adds exactly one event');
  Check(NextIsKey(WSM_KEY_LAYOUT), 'the Alt+Shift tap reaches the queue as WSM_KEY_LAYOUT');

  { Alt+Shift разом із клавішею - не перемикання розкладки. }
  Fresh;
  Check(Feed(Kbd($06, [$04])) = 1, 'Alt+Shift with a letter gives only the letter');
  Check(NextIsKey(Ord('a')), 'the letter is queued');
  Check(Feed(Kbd(0, [])) = 1, 'releasing everything is one key change');
  Check(WsmHidInputFed = 1, 'the release adds nothing');
  Check(QueueLen = 0, 'a used Alt+Shift adds no layout switch');

  { Клавіша без коду в K1 (CapsLock $39) теж робить модифікатор використаним:
    інакше Super+CapsLock давав би зайву «Вишню». }
  Fresh;
  Check(Feed(Kbd($08, [$39])) = 0, 'Super with CapsLock is no key change in K1 terms');
  Check(Feed(Kbd(0, [$39])) = 0, 'releasing Super with CapsLock held is no key change');
  Check(Feed(Kbd(0, [])) = 0, 'releasing CapsLock is no key change');
  Check(WsmHidInputFed = 0, 'CapsLock counts as a pressed key, so no Super tap appears');
  Check(QueueLen = 0, 'and the queue stays empty');
end;

{ --- Миша: зсув від позиції K1, межі кадру, кнопки --- }

procedure CheckMouse;
var
  Event: TWsmInputEvent;
begin
  Fresh;
  Check((WsmInputMouseX = FrameWidth div 2) and (WsmInputMouseY = FrameHeight div 2),
    'K1 starts with the cursor in the centre of the frame');

  { Звіт миші дає зсув; позицію рахує K1, тож черга бачить готові координати. }
  Check(FeedMouse(Mouse(0, 5, 3)), 'a mouse report with a shift is accepted');
  Check((WsmInputMouseX = FrameWidth div 2 + 5) and (WsmInputMouseY = FrameHeight div 2 + 3),
    'the shift moves the cursor right and down');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_MOVE) and
    (Event.X = FrameWidth div 2 + 5) and (Event.Y = FrameHeight div 2 + 3),
    'the queue gets an absolute move event with the new position');

  { Межі кадру тримає K1, а не міст. Додатний Y у звіті - рух униз. }
  Check(FeedMouse(Mouse(0, 120, 120)), 'a shift past the edge is accepted');
  Check((WsmInputMouseX = FrameWidth - 1) and (WsmInputMouseY = FrameHeight - 1),
    'the cursor stops at the right and bottom edges');
  Check(FeedMouse(Mouse(0, -120, -120)), 'a shift past the opposite edge is accepted');
  Check((WsmInputMouseX = 0) and (WsmInputMouseY = 0),
    'the cursor stops at the left and top edges');

  { Кнопки: ліва й середня - натискання, права - меню, як у PS/2-шляху. }
  Fresh;
  Check(FeedMouse(Mouse($01, 0, 0)), 'the left button report is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_DOWN), 'the left button gives a down event');
  Check(FeedMouse(Mouse($01, 0, 0)), 'holding the left button is accepted');
  Check(QueueLen = 0, 'holding a button gives no new event');

  Check(FeedMouse(Mouse($02, 0, 0)), 'switching to the right button is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_UP), 'releasing the left button comes first');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_MENU), 'the right button opens the menu');
  Check(QueueLen = 0, 'the button switch gives exactly two events');

  Check(FeedMouse(Mouse($04, 0, 0)), 'switching to the middle button is accepted');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_UP), 'releasing the right button comes first');
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_DOWN), 'the middle button gives a down event');

  { Невідповідна довжина - відмова: ні руху, ні кнопок. }
  Fresh;
  Check(not WsmHidInputMouse(Mouse(0, 4, 4), 2), 'a short mouse report is refused');
  Check((WsmInputMouseX = FrameWidth div 2) and (WsmInputMouseY = FrameHeight div 2),
    'a refused report does not move the cursor');
  Check(QueueLen = 0, 'a refused report pushes nothing');

  { Старші біти маски Boot-миша не є кнопками. }
  Check(FeedMouse(Mouse($F8, 0, 0)), 'a report with undefined button bits is accepted');
  Check(QueueLen = 0, 'undefined button bits give no event');

  { Скидання відпускає затиснуту кнопку: інакше після від'єднання пристрою
    перший чесний звіт дав би відпускання без натискання. }
  Fresh;
  Check(FeedMouse(Mouse($01, 0, 0)), 'the left button is pressed');
  QueueLen;
  WsmHidInputReset;
  Check(NextEvent(Event) and (Event.Kind = WSM_EV_MOUSE_UP),
    'the reset releases the held button');
  Check(QueueLen = 0, 'and the queue is otherwise empty');
  WsmHidInputReset;
  Check(QueueLen = 0, 'a second reset releases nothing');
end;

{ Повзунок швидкості миші мусить діяти на USB так само, як на PS/2. }
procedure CheckMouseSpeed;
const
  CX = FrameWidth div 2;
  CY = FrameHeight div 2;
var
  Index: LongInt;
begin
  Fresh;
  Check(WsmInputSetMouseScale(2, 1), 'the double speed is accepted');
  Check(FeedMouse(Mouse(0, 5, -3)), 'a shift at double speed is accepted');
  Check((WsmInputMouseX = CX + 10) and (WsmInputMouseY = CY - 6),
    'the double speed doubles the USB shift');

  { Половинна швидкість: дрібні зсуви не губляться, залишок накопичується. }
  Fresh;
  Check(WsmInputSetMouseScale(1, 2), 'the half speed is accepted');
  for Index := 1 to 4 do
    FeedMouse(Mouse(0, 1, -1));
  Check((WsmInputMouseX = CX + 2) and (WsmInputMouseY = CY - 2),
    'four one-step reports at half speed move two pixels');

  { Звіт лише з кнопкою позиції не рухає. }
  Check(FeedMouse(Mouse($01, 0, 0)), 'a button report at half speed is accepted');
  Check((WsmInputMouseX = CX + 2) and (WsmInputMouseY = CY - 2),
    'a button report does not move the cursor');

  Check(WsmInputSetMouseScale(1, 1), 'the normal speed is restored');
end;

{ --- Спільна черга: переповнення рахує K1, а не міст --- }

procedure CheckSharedQueue;
var
  Index: LongInt;
begin
  Fresh;
  for Index := 1 to 300 do
  begin
    Feed(Kbd(0, [$04]));
    Feed(Kbd(0, []));
  end;
  Check(WsmHidInputFed = 300, 'each of 300 keystrokes hands over exactly one event');
  Check(WsmInputDropped > 0, 'overflowing the shared queue is counted by K1');
  Check(WsmInputDropped + QueueLen = 300,
    'every fed event either reached the queue or was counted as dropped');

  { Миша додає події в ту саму чергу, але їх творить K1, тож лічильник мосту
    їх не бачить і не має бачити. }
  Fresh;
  FeedMouse(Mouse(0, 3, 0));
  Check(WsmHidInputFed = 0, 'mouse events are not counted as keyboard feeds');
  Check(QueueLen = 1, 'but the move is in the same queue');
end;

begin
  Failures := 0;
  Checks := 0;
  CheckKeyboard;
  CheckModifierTaps;
  CheckMouse;
  CheckMouseSpeed;
  CheckSharedQueue;
  WriteLn('WSM_USB_HID_INPUT_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_USB_HID_INPUT_SELFTEST_OK');
end.
