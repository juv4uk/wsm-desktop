{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ K6: міст між декодером USB HID Boot Protocol і чергою введення K1.

  Навіщо окремий юніт. `wsm.usb_hid` перетворює байти звіту на події, але
  нічого не знає про чергу введення. `wsm.input` тримає чергу, але не знає
  про USB. З'єднати їх треба однаково для клавіатури й миші, і саме тут
  лежить єдина копія цього правила. Драйвер xHCI, коли для нього буде
  погоджено контракт запису, викликає лише функції цього юніта.

  Що береться з K1, а що робиться тут:
    * клавіші - через `WsmInputFeedKey`: черга одна, політика черги одна,
      переповнення рахує `WsmInputDropped`, а не друга черга;
    * миша - через `WsmInputFeedAbsolute`: K1 сам рахує позицію, межі кадру,
      різницю кнопок і порядок подій, тож декодер миші тут не потрібен і
      дублювати його не треба;
    * «натиснув і відпустив саму Super» («Вишня») і «Alt+Shift» (розкладка)
      на PS/2-шляху дають окрему подію, а звіт HID про це мовчить: біт
      модифікатора є, коду клавіші немає. Тому міст тримає ту саму ознаку
      «модифікатор уже щось натискав» і додає подію на відпусканні, інакше
      USB-клавіатура поводилася б інакше за PS/2 при однакових діях.

  Модуль не торкається MMIO, DMA, черг xHCI і переривань: лише байти звітів
  і публічні виклики K1. Тому він збирається й перевіряється на хості. }
unit wsm.usb_hid_input;

{$mode objfpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.input,
  wsm.usb_hid;

{ Скидає стан між звітами й лічильник відданих подій. Чергу K1 скидає
  `WsmInputInit`, а не цей виклик: черга не належить USB-шляху. }
procedure WsmHidInputReset;

{ Розбирає один звіт Boot-клавіатури й віддає його події в чергу K1.
  Повертає кількість подій, які дав декодер (без «Вишні» й розкладки).
  Невідповідна довжина, службовий код або повторене використання в тому
  самому звіті - відмова: нуль подій, стан і черга не змінені. }
function WsmHidInputKeyboard(const Report: TWsmHidKeyboardReport;
  ReportLen: LongInt): LongInt;

{ Розбирає один звіт Boot-миші. Зсув звіту додається до поточної позиції
  курсора K1, межі кадру й різницю кнопок рахує K1. False - звіт відкинуто
  (невідповідна довжина), черга не змінена. }
function WsmHidInputMouse(const Report: TWsmHidMouseReport;
  ReportLen: LongInt): Boolean;

{ Скільки подій міст віддав у чергу від початку або від `WsmHidInputReset`,
  разом із «Вишнею» й розкладкою. }
function WsmHidInputFed: LongInt;

implementation

var
  GKeyboard: TWsmHidKeyboardState;
  GEvents: TWsmHidEventList;
  { Чи модифікатор уже щось натискав у цій спробі. Той самий сенс, що
    GSuperUsed/GChordUsed у PS/2-шляху K1. }
  GSuperUsed: Boolean = False;
  GChordUsed: Boolean = False;
  GFed: LongInt = 0;

procedure WsmHidInputReset;
begin
  WsmHidKeyboardReset(GKeyboard);
  GSuperUsed := False;
  GChordUsed := False;
  GFed := 0;
end;

{ Порядок як у PS/2-шляху K1: спершу натискання модифікатора скидає ознаку
  «уже використано», потім клавіші її ставлять, і лише на відпусканні
  модифікатора без жодної клавіші з'являється окрема подія. Якщо звіт HID
  приніс і модифікатор, і клавішу одночасно, це та сама послідовність:
  модифікатор натиснуто раніше за клавішу. }
procedure ModifierPressed(Before, After: LongInt);
var
  Chord: LongInt;
begin
  if ((Before and WSM_MOD_SUPER) = 0) and ((After and WSM_MOD_SUPER) <> 0) then
    GSuperUsed := False;
  Chord := WSM_MOD_ALT or WSM_MOD_SHIFT;
  if ((Before and Chord) <> Chord) and ((After and Chord) = Chord) then
    GChordUsed := False;
end;

procedure ModifierReleased(Before, After: LongInt);
var
  Chord: LongInt;
begin
  if ((Before and WSM_MOD_SUPER) <> 0) and ((After and WSM_MOD_SUPER) = 0) then
  begin
    if not GSuperUsed then
    begin
      WsmInputFeedKey(WSM_KEY_SUPER, After);
      Inc(GFed);
    end;
    GSuperUsed := False;
  end;

  Chord := WSM_MOD_ALT or WSM_MOD_SHIFT;
  if ((Before and Chord) = Chord) and ((After and Chord) <> Chord) then
  begin
    if not GChordUsed then
    begin
      WsmInputFeedKey(WSM_KEY_LAYOUT, After);
      Inc(GFed);
    end;
    GChordUsed := False;
  end;
end;

function WsmHidInputKeyboard(const Report: TWsmHidKeyboardReport;
  ReportLen: LongInt): LongInt;
var
  Before, After, Index: LongInt;
begin
  Before := WsmHidMods(GKeyboard.Modifiers);
  Result := WsmHidKeyboardDecode(GKeyboard, Report, ReportLen, GEvents);
  After := WsmHidMods(GKeyboard.Modifiers);

  ModifierPressed(Before, After);

  for Index := 0 to Result - 1 do
  begin
    WsmInputFeedKey(GEvents[Index].Key, GEvents[Index].Mods);
    if GEvents[Index].Key <> 0 then
    begin
      GSuperUsed := True;
      GChordUsed := True;
    end;
    Inc(GFed);
  end;

  { Відкинутий звіт не змінює стан, тож Before = After і дії модифікатора
    немає: перевіряти довіру до звіту вдруге не потрібно. }
  ModifierReleased(Before, After);
end;

function WsmHidInputMouse(const Report: TWsmHidMouseReport;
  ReportLen: LongInt): Boolean;
begin
  Result := False;
  if ReportLen <> WSM_HID_MOUSE_REPORT_SIZE then
    Exit;
  { Екранна вісь Y росте вниз, а звіт миші - вгору. Межі кадру й різницю
    кнопок рахує K1: друга копія цього правила розійшлася б із першою. }
  WsmInputFeedAbsolute(WsmInputMouseX + LongInt(Report.X),
    WsmInputMouseY - LongInt(Report.Y), Report.Buttons and $07);
  Result := True;
end;

function WsmHidInputFed: LongInt;
begin
  Result := GFed;
end;

end.
