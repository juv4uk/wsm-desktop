{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ K6: міст між декодером USB HID Boot Protocol і чергою введення K1.

  Навіщо окремий юніт. `wsm.usb_hid` перетворює байти звіту на події, але
  нічого не знає про чергу введення. `wsm.input` тримає чергу, але не знає
  про USB. З'єднати їх треба однаково для клавіатури й миші, і саме тут
  лежить єдина копія цього правила. Драйвер xHCI, коли для нього буде
  погоджено контракт запису, викликає лише функції цього юніта.

  Що береться з K1, а що робиться тут:
    * клавіші - через `WsmInputFeedKey`: черга одна, політика черги одна,
      переповнення рахує `WsmInputDropped`, а не друга черга;
    * миша - через `WsmInputFeedRelative`: K1 сам масштабує зсув за вибраною
      швидкістю, рахує позицію, межі кадру, різницю кнопок і порядок подій,
      тож декодер миші тут не потрібен і дублювати його не треба;
    * «натиснув і відпустив саму Super» («Вишня») і «Alt+Shift» (розкладка)
      на PS/2-шляху дають окрему подію, а звіт HID про це мовчить: біт
      модифікатора є, коду клавіші немає. Тому міст тримає ту саму ознаку
      «модифікатор уже щось натискав» і додає подію на відпусканні, інакше
      USB-клавіатура поводилася б інакше за PS/2 при однакових діях.

  Два правила, які легко зробити неправильно, і які тут узяті з K1:

  1. Черга K1 отримує подію клавіші лише на натискання. Розрив у PS/2-шляху
     не породжує події: він лише скидає `WsmInputHeldKey`, а `TWsmInputEvent`
     узагалі не має біта «натиснуто/відпущено». Декодер HID віддає і
     відпускання, і натискання в одному списку, тож міст віддає K1 лише
     натискання - інакше одне фізичне натискання дало б дві події й текст
     надрукувався б двічі.

  2. Ознаку «модифікатор уже щось натискав» ставить натискання будь-якого
     нового коду, навіть такого, що не має коду клавіші в `wsm.input`
     (CapsLock, NumLock, PrintScreen). У PS/2-шляху ознака ставиться до
     перекладу скан-коду, тобто теж для будь-якого натискання. Інакше
     Super+CapsLock давав би зайву «Вишню», а Alt+Shift+CapsLock - зайве
     перемикання розкладки.

  Модуль не торкається MMIO, DMA, черг xHCI і переривань: лише байти звітів
  і публічні виклики K1. Тому він збирається й перевіряється на хості. }
unit wsm.usb_hid_input;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

{ Що треба знати тому, хто під'єднає xHCI. Це межі, а не вада юніта.

  * Автоповтору тут немає. PS/2-контролер повторює байт натискання, а звіт
    HID - це знімок стану, тож утримувана клавіша дає рівно одну подію.
    Повтор - справа столу, а не розбору звітів.
  * Натискання, коротше за інтервал опитування, у звіті не видно взагалі:
    знімок його не містить. Для Super це означає, що дуже короткий дотик не
    дасть «Вишні» - так само, як не дав би жодного байта на PS/2-шляху.
  * Швидкість вказівника з налаштувань (`WsmInputSetMouseScale`) діє на
    USB-мишу так само, як на PS/2: масштабує K1, міст віддає сирий зсув.
  * `WsmInputHeldKey` і `CurrentMods` пише лише PS/2-шлях. Поки USB-клавіатура
    не має власної точки публікації в K1, ці функції про неї не знають.
  * `Mods` у події «Вишні» й розкладки може відрізнятися від PS/2. PS/2 бачить
    кожен байт окремо, тому на першому розриві Alt+Shift ще тримає Alt і подія
    несе `WSM_MOD_ALT`; звіт HID - знімок, у якому обидва модифікатори вже
    відпущені, тож подія несе 0. Покладатися на `Mods` цієї події не можна -
    так само, як і на `Mods` у PS/2-шляху, де воно залежить від порядку
    розривів. }

interface

uses
  wsm.input,
  wsm.usb_hid;

{ Скидає стан між звітами й лічильник відданих подій клавіатури. Затиснуту
  кнопку миші відпускає: інакше після від'єднання пристрою перший чесний
  звіт дав би відпускання без натискання. Чергу не чистить - це справа
  `WsmInputInit`. }
procedure WsmHidInputReset;

{ Розбирає один звіт Boot-клавіатури й віддає в чергу K1 натискання з нього.
  Повертає кількість подій, які дав декодер (натискання й відпускання разом,
  без «Вишні» й розкладки): це відповідь на питання «скільки змін у звіті»,
  а не «скільки дійшло до черги».
  Невідповідна довжина, службовий код або повторене використання в тому
  самому звіті - відмова: нуль подій, стан і черга не змінені. }
function WsmHidInputKeyboard(const Report: TWsmHidKeyboardReport;
  ReportLen: LongInt): LongInt;

{ Розбирає один звіт Boot-миші. Зсув звіту додається до поточної позиції
  курсора K1, межі кадру й різницю кнопок рахує K1. False - звіт відкинуто
  (невідповідна довжина), черга не змінена. }
function WsmHidInputMouse(const Report: TWsmHidMouseReport;
  ReportLen: LongInt): Boolean;

{ Скільки подій клавіатури міст віддав K1 від початку або від
  `WsmHidInputReset`, разом із «Вишнею» й розкладкою. Події миші не
  рахуються: їх творить K1, а не міст. Кожна віддана подія або потрапила в
  чергу, або потрапила в `WsmInputDropped`. }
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
  { Кнопки USB-миші живуть у K1 як абсолютний стан. Порожня маска при тій
    самій позиції не рухає курсор і не дає події, якщо кнопки й не було. }
  WsmInputFeedAbsolute(WsmInputMouseX, WsmInputMouseY, 0);
end;

function SameKeys(const Left, Right: array of Byte): Boolean;
var
  Slot: LongInt;
begin
  SameKeys := False;
  if High(Left) <> High(Right) then
    Exit;
  for Slot := 0 to High(Left) do
    if Left[Slot] <> Right[Slot] then
      Exit;
  SameKeys := True;
end;

{ Чи був цей код затиснутий у попередньому стані. }
function WasHeld(const Previous: TWsmHidKeyboardState; Usage: Byte): Boolean;
var
  Slot: LongInt;
begin
  WasHeld := False;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
    if Previous.Keys[Slot] = Usage then
      WasHeld := True;
end;

{ Скільки в звіті кодів, яких не було в попередньому стані. Рахуємо всі, а не
  лише ті, що мають код клавіші в K1: ознаку «модифікатор використано»
  ставить будь-яке натискання. }
function NewUsages(const Previous: TWsmHidKeyboardState;
  const Report: TWsmHidKeyboardReport): LongInt;
var
  Slot: LongInt;
begin
  NewUsages := 0;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
  begin
    if Report.Keys[Slot] = WSM_HID_USAGE_NONE then
      Continue;
    if WasHeld(Previous, Report.Keys[Slot]) then
      Continue;
    Inc(NewUsages);
  end;
end;

{ Скільки з натиснутих кодів дадуть подію: декодер мовчить про коди, яких
  немає в словнику `wsm.input` (CapsLock, NumLock тощо). }
function NewPressEvents(const Previous: TWsmHidKeyboardState;
  const Report: TWsmHidKeyboardReport): LongInt;
var
  Slot: LongInt;
begin
  NewPressEvents := 0;
  for Slot := 0 to WSM_HID_BOOT_KEYS - 1 do
  begin
    if Report.Keys[Slot] = WSM_HID_USAGE_NONE then
      Continue;
    if WsmHidKeyFromUsage(Report.Keys[Slot]) = 0 then
      Continue;
    if WasHeld(Previous, Report.Keys[Slot]) then
      Continue;
    Inc(NewPressEvents);
  end;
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
  Previous: TWsmHidKeyboardState;
  Before, After, Presses, Index, First: LongInt;
begin
  Previous := GKeyboard;
  Before := WsmHidMods(GKeyboard.Modifiers);
  WsmHidInputKeyboard := WsmHidKeyboardDecode(GKeyboard, Report, ReportLen, GEvents);
  After := WsmHidMods(GKeyboard.Modifiers);

  { Звіт прийнято, якщо стан тепер дорівнює звітові. Відкинутий звіт стану
    не змінює, тож натискань у ньому немає: перевіряти довіру вдруге не
    потрібно. }
  if not SameKeys(GKeyboard.Keys, Report.Keys) then
    Presses := 0
  else
    Presses := NewPressEvents(Previous, Report);

  ModifierPressed(Before, After);

  if Presses > 0 then
  begin
    { Декодер ставить відпускання перед натисканнями, тож натискання - це
      останні події списку. }
    First := WsmHidInputKeyboard - Presses;
    if First < 0 then
      First := 0;
    for Index := First to WsmHidInputKeyboard - 1 do
    begin
      WsmInputFeedKey(GEvents[Index].Key, GEvents[Index].Mods);
      Inc(GFed);
    end;
  end;

  { Ознаку ставить будь-яке натискання, навіть без коду клавіші в K1. }
  if NewUsages(Previous, Report) > 0 then
  begin
    GSuperUsed := True;
    GChordUsed := True;
  end;

  ModifierReleased(Before, After);
end;

function WsmHidInputMouse(const Report: TWsmHidMouseReport;
  ReportLen: LongInt): Boolean;
begin
  WsmHidInputMouse := False;
  if ReportLen <> WSM_HID_MOUSE_REPORT_SIZE then
    Exit;
  { У HID додатний Y це вниз по екрану (HID 1.11, 5.9). Межі кадру й різницю
    кнопок рахує K1: друга копія цього правила розійшлася б із першою. }
  WsmInputFeedRelative(LongInt(Report.X), LongInt(Report.Y),
    Report.Buttons and $07);
  WsmHidInputMouse := True;
end;

function WsmHidInputFed: LongInt;
begin
  WsmHidInputFed := GFed;
end;

end.
