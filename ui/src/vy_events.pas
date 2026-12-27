{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Події й журнал (віха M2, #948, шар L3).

  Усе введення (миша, клавіатура) перетворюється на однакові події TEvent, які
  проходять через одну чергу й одну функцію обробки. Тому записаний журнал
  відтворюється до того самого кадру, а стан системи залежить лише від подій.

  Формат журналу: по одному рядку, координати в пікселях кадру.
    m X Y        вказівник у точку
    d            кнопка миші натиснута (у поточній точці)
    u            кнопка миші відпущена
    k alt+f4     натиснуто клавішу (модифікатори: ctrl, alt, shift, super)
  Порожні рядки й рядки з # ігноруються.
}
unit vy_events;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

const
  evMouseMove = 0;
  evMouseDown = 1;
  evMouseUp = 2;
  evKey = 3;
  evMouseDouble = 4;   { друге натискання кнопки в межах інтервалу й відстані; замінює evMouseDown }
  evMouseMenu = 5;     { права кнопка або довге натискання: відкрити зорю (ADR 0030) }

  modShift = 1;
  modCtrl = 2;
  modAlt = 4;
  modSuper = 8;   { клавіша "вишня", коли її тримають разом з іншою }

  { Ідентифікатори клавіш: літери й цифри це їхні коди ASCII (малі літери). }
  kBackspace = 8;
  kTab = 9;
  kEnter = 13;
  kEsc = 27;
  kSpace = 32;
  kLeft = 256;
  kRight = 257;
  kUp = 258;
  kDown = 259;
  kHome = 260; kEnd = 261; kPgUp = 262; kPgDn = 263; kDel = 264; kIns = 265;
  kF1 = 270;   { kF1..kF12 = 270..281 }
  kSuper = 290;   { клавіша "вишня" (Super, Meta) }
  kLayout = 291;  { Alt+Shift, натиснуті й відпущені без іншої клавіші: наступна розкладка }
  { Розділові знаки (розкладка US): 300..310 }
  kMinus = 300; kEqual = 301; kLBracket = 302; kRBracket = 303; kSemicolon = 304;
  kQuote = 305; kGrave = 306; kBackslash = 307; kComma = 308; kDot = 309; kSlash = 310;

  { Стандартні дії системи; їхні клавіші задає реєстр команд (vy_cmd). }
  cmClose = 0;
  cmZoom = 1;
  cmNextWindow = 2;
  cmMenu = 3;
  cmDock = 4;
  cmQuit = 5;
  cmAttention = 6;   { вікно "Увага": Ctrl+Alt+Del }
  cmTaskMgr = 7;     { диспетчер завдань: Ctrl+Shift+Esc }
  cmFiles = 8;       { файловий менеджер Командер: Super+E }
  cmScreen = 9;      { вікно "Екран": полотно й масштаб, без клавіші }
  cmSettings = 10;   { вікно "Налаштування": сторінки екрана й клавіатури, без клавіші }
  cmHomeView = 11;   { повернути стіл на початкове місце (ADR 0020), без клавіші }
  cmDashboard = 12;  { вікно "Щиток": зведений стан системи, без клавіші }
  cmActionSearch = 13;  { пошук дій: Ctrl+Shift+P, реєстр команд задає клавішу }
  cmCount = 14;

  QueueCap = 256;

type
  TEvent = record
    Kind: LongInt;   { -1 = нічого (порожній рядок журналу) }
    X, Y: LongInt;
    Key, Mods: LongInt;
  end;

  TEventQueue = record
    Head, Count, Dropped: LongInt;
    Items: array[0..QueueCap - 1] of TEvent;
  end;

function MakeMouse(AKind, AX, AY: LongInt): TEvent;
function MakeKey(AKey, AMods: LongInt): TEvent;

procedure QueueInit(var Q: TEventQueue);
{ False, якщо черга повна: подію відкинуто й пораховано в Dropped. }
function QueuePush(var Q: TEventQueue; const E: TEvent): Boolean;
function QueuePop(var Q: TEventQueue; out E: TEvent): Boolean;

function KeyName(Key: LongInt): string;
function ParseKey(const Name: string; out Key: LongInt): Boolean;
function BindingText(Key, Mods: LongInt): string;
{ "ctrl+w", "alt+tab", "f10". Регістр не має значення, порядок модифікаторів довільний. }
function ParseBinding(const Spec: string; out Key, Mods: LongInt): Boolean;
{ Чи повторюється клавіша, поки її тримають (ідея таблиці повторів із Lisa): літери, цифри, розділові
  знаки, пропуск, Backspace, Tab, Enter, стрілки й клавіші редагування. Не повторюються Esc, F1..F12,
  Super і службова подія розкладки: їх повтор лише шкодив би. }
function KeyRepeats(Key: LongInt): Boolean;
{ Автоповтор з прискоренням за гіперболою (ідея власника): після затримки RepDelayMs швидкість
  (повторів на секунду) r(t) = RepRateMax - (RepRateMax - RepRateStart) * S / (S + t), де S це
  RepScaleMs: швидко росте на початку й плавно підходить до асимптоти RepRateMax без зламу.
  Скільки повторів уже мало статися, коли клавішу тримають HeldMs: 0 до затримки, далі
  1 + ціла частина інтеграла r(t): RepRateMax * t - (RepRateMax - RepRateStart) * S * ln(1 + t / S).
  Дробових чисел немає (Кісточка їх не розбирає): ln(1 + t / S) рахується в сталій комі 2^20.
  Аргумент зводиться діленням на 2 до [1, 2) (кожне ділення додає ln 2), далі йде ряд
  ln(z) = 2 * (u + u^3/3 + u^5/5 + ...), u = (z - 1) / (z + 1), де u <= 1/3 і ряд швидко сходиться.
  Чиста функція без годинника. }
const
  RepRateStart = 8;
  RepScaleMs = 1000;
  { Вибір людини (вікно "Клавіатура"): затримка до першого повтору й найбільший темп. }
  RepDelayCount = 4;
  RepDelayTab: array[0..RepDelayCount - 1] of LongInt = (250, 400, 600, 800);
  RepRateCount = 3;
  RepRateTab: array[0..RepRateCount - 1] of LongInt = (20, 40, 60);
var
  RepDelayMs: LongInt = 400;    { за замовчуванням 400 мс і 40 повторів на секунду }
  RepRateMax: LongInt = 40;
  RepDelaySel: LongInt = 1;
  RepRateSel: LongInt = 1;
{ Миша (вікно "Налаштування -> Миша"): інтервал подвійного клацання й швидкість вказівника. }
const
  DblCount = 4;
  DblTab: array[0..DblCount - 1] of LongInt = (300, 500, 700, 900);
  DblSlop = 4;               { на скільки логічних пікселів можна зсунути вказівник між клацаннями }
  PtrCount = 4;
  PtrNumTab: array[0..PtrCount - 1] of LongInt = (1, 1, 3, 2);   { швидкість вказівника = Num / Den }
  PtrDenTab: array[0..PtrCount - 1] of LongInt = (2, 1, 2, 1);
var
  DblMs: LongInt = 500;
  DblSel: LongInt = 1;
  PtrSel: LongInt = 1;
  { Режим миші у віртуальній машині: 0 вільна (точно за мишею хоста), 1 захоплена
    (відносні рухи, тоді діє швидкість). PtrModeSettable ставить власне ядро, коли
    є з чого вибирати. }
  PtrCaptured: LongInt = 0;
  PtrModeSettable: Boolean = False;
function MouseApply(DblSelNew, PtrSelNew: LongInt): Boolean;

type
  TClickTracker = record
    Have: Boolean;
    X, Y: LongInt;
    TimeMs: Int64;
  end;

{ Чи це друге клацання з пари: той самий пункт (з допуском DblSlop) і не пізніше DblMs. Після пари
  лічильник скидається, щоб третє клацання не вважалося другою парою. Час передає викликач. }
function ClickIsDouble(var T: TClickTracker; X, Y: LongInt; NowMs: Int64): Boolean;
{ Застосовує вибір (номери в RepDelayTab і RepRateTab); повертає False для номера поза межами. }
function RepApply(DelaySel, RateSel: LongInt): Boolean;
function RepeatCount(HeldMs: LongInt): LongInt;

function EventToLine(const E: TEvent): string;
{ '' якщо рядок прийнято (порожній рядок дає Kind = -1), інакше текст помилки.
  PX, PY це поточна точка вказівника для d і u. }
function LineToEvent(const Line: string; PX, PY: LongInt; out E: TEvent): string;

implementation

uses
  vy_os;

function MakeMouse(AKind, AX, AY: LongInt): TEvent;
begin
  Result.Kind := AKind; Result.X := AX; Result.Y := AY;
  Result.Key := 0; Result.Mods := 0;
end;

function MakeKey(AKey, AMods: LongInt): TEvent;
begin
  Result.Kind := evKey; Result.X := 0; Result.Y := 0;
  Result.Key := AKey; Result.Mods := AMods;
end;

procedure QueueInit(var Q: TEventQueue);
begin
  Q.Head := 0;
  Q.Count := 0;
  Q.Dropped := 0;
end;

function QueuePush(var Q: TEventQueue; const E: TEvent): Boolean;
begin
  if Q.Count >= QueueCap then
  begin
    Inc(Q.Dropped);
    Exit(False);
  end;
  Q.Items[(Q.Head + Q.Count) mod QueueCap] := E;
  Inc(Q.Count);
  Result := True;
end;

function QueuePop(var Q: TEventQueue; out E: TEvent): Boolean;
begin
  if Q.Count = 0 then
  begin
    E := MakeMouse(-1, 0, 0);
    Exit(False);
  end;
  E := Q.Items[Q.Head];
  Q.Head := (Q.Head + 1) mod QueueCap;
  Dec(Q.Count);
  Result := True;
end;

const
  NamedKeys: array[0..27] of LongInt =
    (kBackspace, kTab, kEnter, kEsc, kSpace, kLeft, kRight, kUp, kDown, kSuper, kLayout,
     kHome, kEnd, kPgUp, kPgDn, kDel, kIns,
     kMinus, kEqual, kLBracket, kRBracket, kSemicolon, kQuote, kGrave, kBackslash,
     kComma, kDot, kSlash);

function KeyName(Key: LongInt): string;
begin
  if ((Key >= Ord('a')) and (Key <= Ord('z'))) or ((Key >= Ord('0')) and (Key <= Ord('9'))) then
    Exit(Chr(Key));
  case Key of
    kBackspace: Result := 'backspace';
    kTab: Result := 'tab';
    kEnter: Result := 'enter';
    kEsc: Result := 'esc';
    kSpace: Result := 'space';
    kLeft: Result := 'left';
    kRight: Result := 'right';
    kUp: Result := 'up';
    kDown: Result := 'down';
    kSuper: Result := 'super';
    kLayout: Result := 'layout';
    kHome: Result := 'home';
    kEnd: Result := 'end';
    kPgUp: Result := 'pgup';
    kPgDn: Result := 'pgdn';
    kDel: Result := 'del';
    kIns: Result := 'ins';
    kMinus: Result := 'minus';
    kEqual: Result := 'equal';
    kLBracket: Result := 'lbracket';
    kRBracket: Result := 'rbracket';
    kSemicolon: Result := 'semicolon';
    kQuote: Result := 'quote';
    kGrave: Result := 'grave';
    kBackslash: Result := 'backslash';
    kComma: Result := 'comma';
    kDot: Result := 'dot';
    kSlash: Result := 'slash';
  else
    if (Key >= kF1) and (Key <= kF1 + 11) then
      Result := 'f' + OsIntToStr(Key - kF1 + 1)
    else
      Result := '';
  end;
end;

function ParseKey(const Name: string; out Key: LongInt): Boolean;
var
  N: string;
  K, F, Code: LongInt;
begin
  Key := 0;
  Result := False;
  N := OsLowerCase(Name);
  if Length(N) = 1 then
  begin
    if ((N[1] >= 'a') and (N[1] <= 'z')) or ((N[1] >= '0') and (N[1] <= '9')) then
    begin
      Key := Ord(N[1]);
      Exit(True);
    end;
    Exit;
  end;
  if (Length(N) >= 2) and (N[1] = 'f') then
  begin
    Val(Copy(N, 2, Length(N)), F, Code);
    if (Code = 0) and (F >= 1) and (F <= 12) then
    begin
      Key := kF1 + F - 1;
      Exit(True);
    end;
    Exit;
  end;
  { масив, а не множина: у множинах Pascal елементи не більші за 255, а kLeft = 256 }
  { Простий лічильний цикл: for..in у підмножині Кісточки немає, а
    NamedKeys - звичайний сталий масив. Поведінка та сама: перебираємо
    всі 28 елементів у тому самому порядку. }
  for K := 0 to High(NamedKeys) do
    if KeyName(NamedKeys[K]) = N then
    begin
      Key := NamedKeys[K];
      Exit(True);
    end;
end;

function BindingText(Key, Mods: LongInt): string;
begin
  Result := '';
  if (Mods and modSuper) <> 0 then Result := Result + 'super+';
  if (Mods and modCtrl) <> 0 then Result := Result + 'ctrl+';
  if (Mods and modAlt) <> 0 then Result := Result + 'alt+';
  if (Mods and modShift) <> 0 then Result := Result + 'shift+';
  Result := Result + KeyName(Key);
end;

function ParseBinding(const Spec: string; out Key, Mods: LongInt): Boolean;
var
  S, Tok: string;
  P, M: LongInt;
begin
  Key := 0; Mods := 0;
  Result := False;
  S := OsLowerCase(OsTrim(Spec));
  if S = '' then Exit;
  while True do
  begin
    P := Pos('+', S);
    if P = 0 then
    begin
      Result := ParseKey(S, Key);
      Exit;
    end;
    Tok := Copy(S, 1, P - 1);
    S := Copy(S, P + 1, Length(S));
    if Tok = 'ctrl' then M := modCtrl
    else if Tok = 'alt' then M := modAlt
    else if Tok = 'shift' then M := modShift
    else if Tok = 'super' then M := modSuper
    else Exit(False);
    if (Mods and M) <> 0 then Exit(False);   { той самий модифікатор двічі }
    Mods := Mods or M;
    if S = '' then Exit(False);              { спека закінчується на + }
  end;
end;

function KeyRepeats(Key: LongInt): Boolean;
begin
  Result := ((Key >= Ord('a')) and (Key <= Ord('z'))) or ((Key >= Ord('0')) and (Key <= Ord('9'))) or
    (Key = kBackspace) or (Key = kTab) or (Key = kEnter) or (Key = kSpace) or
    ((Key >= kLeft) and (Key <= kIns)) or ((Key >= kMinus) and (Key <= kSlash));
end;

function MouseApply(DblSelNew, PtrSelNew: LongInt): Boolean;
begin
  Result := (DblSelNew >= 0) and (DblSelNew < DblCount) and (PtrSelNew >= 0) and (PtrSelNew < PtrCount);
  if not Result then
    Exit;
  DblSel := DblSelNew;
  PtrSel := PtrSelNew;
  DblMs := DblTab[DblSelNew];
end;

function ClickIsDouble(var T: TClickTracker; X, Y: LongInt; NowMs: Int64): Boolean;
begin
  Result := T.Have and (NowMs - T.TimeMs <= DblMs) and (NowMs >= T.TimeMs) and
    (Abs(X - T.X) <= DblSlop) and (Abs(Y - T.Y) <= DblSlop);
  if Result then
    T.Have := False
  else
  begin
    T.Have := True;
    T.X := X;
    T.Y := Y;
    T.TimeMs := NowMs;
  end;
end;

function RepApply(DelaySel, RateSel: LongInt): Boolean;
begin
  Result := (DelaySel >= 0) and (DelaySel < RepDelayCount) and (RateSel >= 0) and (RateSel < RepRateCount);
  if not Result then
    Exit;
  RepDelaySel := DelaySel;
  RepRateSel := RateSel;
  RepDelayMs := RepDelayTab[DelaySel];
  RepRateMax := RepRateTab[RateSel];
end;

function RepeatCount(HeldMs: LongInt): LongInt;
const
  FxOne = 1 shl 20;   { одиниця сталої коми для ln }
  FxLn2 = 726817;     { ln 2 у сталій комі 2^20 }
var
  M, Y, U, U2, Sum, Term, Fx: Int64;
  K, I: LongInt;
begin
  if HeldMs < RepDelayMs then
    Exit(0);
  M := HeldMs - RepDelayMs;                  { мілісекунди після затримки }
  { ln(1 + M / RepScaleMs) у сталій комі 2^20 }
  Y := FxOne + (M * FxOne) div RepScaleMs;
  K := 0;
  while Y >= 2 * FxOne do
  begin
    Y := Y div 2;
    Inc(K);
  end;
  U := ((Y - FxOne) * FxOne) div (Y + FxOne);
  U2 := (U * U) div FxOne;
  Sum := U;
  Term := U;
  I := 3;
  while I <= 25 do
  begin
    Term := (Term * U2) div FxOne;
    Sum := Sum + Term div I;
    Inc(I, 2);
  end;
  Y := 2 * Sum + (K * FxLn2);                { ln 1 + M/RepScaleMs у сталій комі }
  Fx := (RepRateMax * M * FxOne) div RepScaleMs - (RepRateMax - RepRateStart) * Y;
  if Fx < 0 then
    Fx := 0;
  Result := 1 + Fx div FxOne;
end;

function EventToLine(const E: TEvent): string;
begin
  case E.Kind of
    evMouseMove: Result := 'm ' + OsIntToStr(E.X) + ' ' + OsIntToStr(E.Y);
    evMouseDown: Result := 'd';
    evMouseDouble: Result := 'dd';
    evMouseUp: Result := 'u';
    evMouseMenu: Result := 'r';
    evKey: Result := 'k ' + BindingText(E.Key, E.Mods);
  else
    Result := '';
  end;
end;

function LineToEvent(const Line: string; PX, PY: LongInt; out E: TEvent): string;
var
  S, A, B, Spec: string;
  P, X, Y, Key, Mods: LongInt;
begin
  Result := '';
  E := MakeMouse(-1, 0, 0);
  S := OsTrim(Line);
  if (S = '') or (S[1] = '#') then
    Exit;
  if S = 'd' then
    E := MakeMouse(evMouseDown, PX, PY)
  else if S = 'dd' then
    E := MakeMouse(evMouseDouble, PX, PY)
  else if S = 'u' then
    E := MakeMouse(evMouseUp, PX, PY)
  else if S = 'r' then
    E := MakeMouse(evMouseMenu, PX, PY)
  else if (Length(S) > 2) and (S[1] = 'm') and (S[2] = ' ') then
  begin
    S := OsTrim(Copy(S, 3, Length(S)));
    P := Pos(' ', S);
    if P = 0 then
      Exit('помилка в рядку: ' + Line);
    A := Copy(S, 1, P - 1);
    B := OsTrim(Copy(S, P + 1, Length(S)));
    X := OsStrToIntDef(A, MaxInt);
    Y := OsStrToIntDef(B, MaxInt);
    if (X = MaxInt) or (Y = MaxInt) then
      Exit('помилка в рядку: ' + Line);
    E := MakeMouse(evMouseMove, X, Y);
  end
  else if (Length(S) > 2) and (S[1] = 'k') and (S[2] = ' ') then
  begin
    Spec := OsTrim(Copy(S, 3, Length(S)));
    if not ParseBinding(Spec, Key, Mods) then
      Exit('невідома клавіша: ' + Line);
    E := MakeKey(Key, Mods);
  end
  else
    Result := 'невідома команда: ' + Line;
end;

end.
