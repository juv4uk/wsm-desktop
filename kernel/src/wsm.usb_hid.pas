{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K6: декодер звітів USB HID Boot Protocol для клавіатури й миші.
  Це лише розбір байтів: жодного MMIO, DMA, черг xHCI чи переривань. Тому
  модуль вільно збирається й перевіряється на хості, а той, хто під'єднає
  xHCI, отримує вже перевірене ядро логіки.

  Події мають ту саму форму, що й черга K1 (TWsmInputEvent із wsm.input),
  тож декодер не вигадує власного словника клавіш: коди й модифікатори
  беруться з wsm.input. Рух миші подається як зсув: X — праворуч, Y —
  униз, у тих самих одиницях, що й PS/2-шлях. }

unit wsm.usb_hid;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.input;

const
  WSM_HID_KEYBOARD_REPORT_SIZE = 8;
  WSM_HID_MOUSE_REPORT_SIZE = 3;
  { Boot-клавіатура передає рівно шість слотів під затиснуті клавіші. }
  WSM_HID_BOOT_KEYS = 6;
  { Найбільше подій з одного звіту: шість відпускань і шість натискань. }
  WSM_HID_MAX_EVENTS = 12;
  { Службові коди сторінки Keyboard/Keypad, які не є клавішами:
    0x01 ErrorRollOver, 0x02 POSTFail, 0x03 ErrorUndefined. Уже 0x04 — це «a»,
    тому ширший діапазон зіпсував би половину літер. }
  WSM_HID_USAGE_NONE = $00;
  WSM_HID_USAGE_ROLLOVER = $01;
  WSM_HID_USAGE_LAST_ERROR = $03;

type
  { Рівно вісім байтів звіту Boot-клавіатури: модифікатори, резерв, шість
    слотів. Резервний байт не перевіряється: частина пристроїв кладе туди
    сміття, і відкидати через нього справжній звіт було б гірше. }
  TWsmHidKeyboardReport = record
    Modifiers: Byte;
    Reserved: Byte;
    Keys: array[0..WSM_HID_BOOT_KEYS - 1] of Byte;
  end;

  { Три байти звіту Boot-миші: бітова маска кнопок і два знакові зсуви. }
  TWsmHidMouseReport = packed record
    Buttons: Byte;
    X: ShortInt;
    Y: ShortInt;
  end;

  { Стан клавіатури між звітами: без нього неможливо відрізнити натискання
    від утримання, а отже й не порахувати відпускання. }
  TWsmHidKeyboardState = record
    Modifiers: Byte;
    Keys: array[0..WSM_HID_BOOT_KEYS - 1] of Byte;
  end;

  { Стан миші між звітами: подія кнопки виникає лише зі зміни маски. }
  TWsmHidMouseState = record
    Buttons: Byte;
  end;

  TWsmHidEventList = array[0..WSM_HID_MAX_EVENTS - 1] of TWsmInputEvent;

{ Байт модифікаторів HID → біти WSM_MOD_*. Ліва й права клавіші дають один біт. }
function WsmHidMods(Modifiers: Byte): LongInt;

{ Код використання HID → код клавіші WSM_KEY_* / ASCII. 0 — не наша клавіша. }
function WsmHidKeyFromUsage(Usage: Byte): LongInt;

{ Чи це службовий код, а не клавіша (0 — порожній слот, 1..7 — помилки). }
function WsmHidUsageIsSpecial(Usage: Byte): Boolean;

procedure WsmHidKeyboardReset(var State: TWsmHidKeyboardState);

{ Розбирає один звіт клавіатури й додає події в Events. Повертає кількість
  подій. Невідповідна довжина, службовий код або повторене використання в
  тому самому звіті — відмова: нуль подій і незмінений стан. }
function WsmHidKeyboardDecode(var State: TWsmHidKeyboardState;
  const Report: TWsmHidKeyboardReport; ReportLen: LongInt;
  var Events: TWsmHidEventList): LongInt;

procedure WsmHidMouseReset(var State: TWsmHidMouseState);

{ Розбирає один звіт миші. Рух дає WSM_EV_MOUSE_MOVE із зсувом у X/Y,
  кнопки — WSM_EV_MOUSE_DOWN/UP/MENU з нулями в X/Y: позицію курсора
  знає черга K1, а не декодер. }
function WsmHidMouseDecode(var State: TWsmHidMouseState;
  const Report: TWsmHidMouseReport; ReportLen: LongInt;
  var Events: TWsmHidEventList): LongInt;

implementation

function WsmHidMods(Modifiers: Byte): LongInt;
begin
  WsmHidMods := 0;
  { Біти 1 і 5 — лівий і правий Shift; біти 0 і 4 — Ctrl; 2 і 6 — Alt;
    3 і 7 — Super. }
  if (Modifiers and $22) <> 0 then WsmHidMods := WsmHidMods or WSM_MOD_SHIFT;
  if (Modifiers and $11) <> 0 then WsmHidMods := WsmHidMods or WSM_MOD_CTRL;
  if (Modifiers and $44) <> 0 then WsmHidMods := WsmHidMods or WSM_MOD_ALT;
  if (Modifiers and $88) <> 0 then WsmHidMods := WsmHidMods or WSM_MOD_SUPER;
end;

function WsmHidKeyFromUsage(Usage: Byte): LongInt;
begin
  WsmHidKeyFromUsage := 0;
  case Usage of
    $04..$1D: WsmHidKeyFromUsage := Ord('a') + LongInt(Usage) - $04;
    $1E..$26: WsmHidKeyFromUsage := Ord('1') + LongInt(Usage) - $1E;
    $27: WsmHidKeyFromUsage := Ord('0');
    $28: WsmHidKeyFromUsage := WSM_KEY_ENTER;
    $29: WsmHidKeyFromUsage := WSM_KEY_ESCAPE;
    $2A: WsmHidKeyFromUsage := WSM_KEY_BACKSPACE;
    $2B: WsmHidKeyFromUsage := WSM_KEY_TAB;
    $2C: WsmHidKeyFromUsage := WSM_KEY_SPACE;
    $2D: WsmHidKeyFromUsage := WSM_KEY_MINUS;
    $2E: WsmHidKeyFromUsage := WSM_KEY_EQUAL;
    $2F: WsmHidKeyFromUsage := WSM_KEY_LBRACKET;
    $30: WsmHidKeyFromUsage := WSM_KEY_RBRACKET;
    $31: WsmHidKeyFromUsage := WSM_KEY_BACKSLASH;
    $33: WsmHidKeyFromUsage := WSM_KEY_SEMICOLON;
    $34: WsmHidKeyFromUsage := WSM_KEY_QUOTE;
    $35: WsmHidKeyFromUsage := WSM_KEY_GRAVE;
    $36: WsmHidKeyFromUsage := WSM_KEY_COMMA;
    $37: WsmHidKeyFromUsage := WSM_KEY_DOT;
    $38: WsmHidKeyFromUsage := WSM_KEY_SLASH;
    $3A..$45: WsmHidKeyFromUsage := WSM_KEY_F1 + LongInt(Usage) - $3A;
    $49: WsmHidKeyFromUsage := WSM_KEY_INS;
    $4A: WsmHidKeyFromUsage := WSM_KEY_HOME;
    $4B: WsmHidKeyFromUsage := WSM_KEY_PGUP;
    $4C: WsmHidKeyFromUsage := WSM_KEY_DEL;
    $4D: WsmHidKeyFromUsage := WSM_KEY_END;
    $4E: WsmHidKeyFromUsage := WSM_KEY_PGDN;
    $4F: WsmHidKeyFromUsage := WSM_KEY_RIGHT;
    $50: WsmHidKeyFromUsage := WSM_KEY_LEFT;
    $51: WsmHidKeyFromUsage := WSM_KEY_DOWN;
    $52: WsmHidKeyFromUsage := WSM_KEY_UP;
  end;
end;

function WsmHidUsageIsSpecial(Usage: Byte): Boolean;
begin
  WsmHidUsageIsSpecial := (Usage >= WSM_HID_USAGE_ROLLOVER) and (Usage <= WSM_HID_USAGE_LAST_ERROR);
end;

procedure WsmHidKeyboardReset(var State: TWsmHidKeyboardState);
var
  Slot: LongInt;
begin
  State.Modifiers := 0;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
    State.Keys[Slot] := WSM_HID_USAGE_NONE;
end;

function HoldsUsage(const Keys: array of Byte; Usage: Byte): Boolean;
var
  Slot: LongInt;
begin
  HoldsUsage := False;
  for Slot := 0 to High(Keys) do
    if Keys[Slot] = Usage then
      HoldsUsage := True;
end;

{ Звіт, у якому пристрій не повідомив, які клавіші затиснуті, не можна
  застосовувати до стану: інакше переповнення виглядало б як відпускання
  всіх клавіш. }
function ReportIsTrustworthy(const Report: TWsmHidKeyboardReport): Boolean;
var
  Slot, Other: LongInt;
begin
  ReportIsTrustworthy := False;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
    if WsmHidUsageIsSpecial(Report.Keys[Slot]) then
      Exit;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
  begin
    if Report.Keys[Slot] = WSM_HID_USAGE_NONE then
      Continue;
    for Other := Slot + 1 to WSM_HID_BOOT_KEYS - 1 do
      if Report.Keys[Other] = Report.Keys[Slot] then
        Exit;
  end;
  ReportIsTrustworthy := True;
end;

function WsmHidKeyboardDecode(var State: TWsmHidKeyboardState;
  const Report: TWsmHidKeyboardReport; ReportLen: LongInt;
  var Events: TWsmHidEventList): LongInt;
var
  Slot, Key: LongInt;
  Mods: LongInt;
begin
  WsmHidKeyboardDecode := 0;
  if ReportLen <> WSM_HID_KEYBOARD_REPORT_SIZE then
    Exit;
  if not ReportIsTrustworthy(Report) then
    Exit;

  Mods := WsmHidMods(Report.Modifiers);

  { Спершу відпускання: інакше швидке повторне натискання тієї самої клавіші
    в тому самому звіті зникло б. }
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
  begin
    if State.Keys[Slot] = WSM_HID_USAGE_NONE then
      Continue;
    if HoldsUsage(Report.Keys, State.Keys[Slot]) then
      Continue;
    Key := WsmHidKeyFromUsage(State.Keys[Slot]);
    if Key = 0 then
      Continue;
    Events[WsmHidKeyboardDecode].Kind := WSM_EV_KEY;
    Events[WsmHidKeyboardDecode].X := 0;
    Events[WsmHidKeyboardDecode].Y := 0;
    Events[WsmHidKeyboardDecode].Key := Key;
    Events[WsmHidKeyboardDecode].Mods := Mods;
    Inc(WsmHidKeyboardDecode);
  end;

  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
  begin
    if Report.Keys[Slot] = WSM_HID_USAGE_NONE then
      Continue;
    if HoldsUsage(State.Keys, Report.Keys[Slot]) then
      Continue;
    Key := WsmHidKeyFromUsage(Report.Keys[Slot]);
    if Key = 0 then
      Continue;
    Events[WsmHidKeyboardDecode].Kind := WSM_EV_KEY;
    Events[WsmHidKeyboardDecode].X := 0;
    Events[WsmHidKeyboardDecode].Y := 0;
    Events[WsmHidKeyboardDecode].Key := Key;
    Events[WsmHidKeyboardDecode].Mods := Mods;
    Inc(WsmHidKeyboardDecode);
  end;

  State.Modifiers := Report.Modifiers;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
    State.Keys[Slot] := Report.Keys[Slot];
end;

procedure WsmHidMouseReset(var State: TWsmHidMouseState);
begin
  State.Buttons := 0;
end;

procedure PushMouse(Kind: LongInt; var Events: TWsmHidEventList;
  var Count: LongInt);
begin
  Events[Count].Kind := Kind;
  Events[Count].X := 0;
  Events[Count].Y := 0;
  { Так само, як у PS/2-шляху K1: подія кнопки не несе ні клавіші, ні
    модифікаторів, а права кнопка дає WSM_EV_MOUSE_MENU. }
  Events[Count].Key := 0;
  Events[Count].Mods := 0;
  Inc(Count);
end;

function WsmHidMouseDecode(var State: TWsmHidMouseState;
  const Report: TWsmHidMouseReport; ReportLen: LongInt;
  var Events: TWsmHidEventList): LongInt;
var
  Buttons, Button: LongInt;
begin
  WsmHidMouseDecode := 0;
  if ReportLen <> WSM_HID_MOUSE_REPORT_SIZE then
    Exit;

  if (Report.X <> 0) or (Report.Y <> 0) then
  begin
    Events[WsmHidMouseDecode].Kind := WSM_EV_MOUSE_MOVE;
    Events[WsmHidMouseDecode].X := LongInt(Report.X);
    { У HID додатний Y це рух до себе, тобто вниз по екрану (HID 1.11, 5.9). }
    Events[WsmHidMouseDecode].Y := LongInt(Report.Y);
    Events[WsmHidMouseDecode].Key := 0;
    Events[WsmHidMouseDecode].Mods := 0;
    Inc(WsmHidMouseDecode);
  end;

  { Старші біти маски Boot-миша не визначає, тож беруться лише три кнопки. }
  Buttons := Report.Buttons and $07;
  for Button := 0 to 2 do
    if (Buttons and (1 shl Button)) <> (State.Buttons and (1 shl Button)) then
    begin
      if (Buttons and (1 shl Button)) <> 0 then
      begin
        if Button = 1 then
          PushMouse(WSM_EV_MOUSE_MENU, Events, WsmHidMouseDecode)
        else
          PushMouse(WSM_EV_MOUSE_DOWN, Events, WsmHidMouseDecode);
      end
      else
        PushMouse(WSM_EV_MOUSE_UP, Events, WsmHidMouseDecode);
    end;
  State.Buttons := Buttons;
end;

end.
