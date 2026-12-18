{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Под╕╖ й журнал (в╕ха M2, #948, шар L3).

  Усе введення (миша, клав╕атура) перетворю╓ться на однаков╕ под╕╖ TEvent, як╕
  проходять через одну чергу й одну функц╕ю обробки. Тому записаний журнал
  в╕дтворю╓ться до того самого кадру, а стан системи залежить лише в╕д под╕й.

  Формат журналу: по одному рядку, координати в п╕кселях кадру.
    m X Y        вказ╕вник у точку
    d            кнопка миш╕ натиснута (у поточн╕й точц╕)
    u            кнопка миш╕ в╕дпущена
    k alt+f4     натиснуто клав╕шу (модиф╕катори: ctrl, alt, shift, super)
  Порожн╕ рядки й рядки з # ╕гноруються.
}
unit vy_events;

{$mode objfpc}{$H+}

interface

const
  evMouseMove = 0;
  evMouseDown = 1;
  evMouseUp = 2;
  evKey = 3;
  evMouseDouble = 4;   { друге натискання кнопки в межах ╕нтервалу й в╕дстан╕; зам╕ню╓ evMouseDown }
  evMouseMenu = 5;     { права кнопка або довге натискання: в╕дкрити зорю (ADR 0030) }

  modShift = 1;
  modCtrl = 2;
  modAlt = 4;
  modSuper = 8;   { клав╕ша "вишня", коли ╖╖ тримають разом з ╕ншою }

  { ╤дентиф╕катори клав╕ш: л╕тери й цифри це ╖хн╕ коди ASCII (мал╕ л╕тери). }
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
  kSuper = 290;   { клав╕ша "вишня" (Super, Meta) }
  kLayout = 291;  { Alt+Shift, натиснут╕ й в╕дпущен╕ без ╕ншо╖ клав╕ш╕: наступна розкладка }
  { Розд╕лов╕ знаки (розкладка US): 300..310 }
  kMinus = 300; kEqual = 301; kLBracket = 302; kRBracket = 303; kSemicolon = 304;
  kQuote = 305; kGrave = 306; kBackslash = 307; kComma = 308; kDot = 309; kSlash = 310;

  { Стандартн╕ д╕╖ системи; ╖хн╕ клав╕ш╕ зада╓ ре╓стр команд (vy_cmd). }
  cmClose = 0;
  cmZoom = 1;
  cmNextWindow = 2;
  cmMenu = 3;
  cmDock = 4;
  cmQuit = 5;
  cmAttention = 6;   { в╕кно "Увага": Ctrl+Alt+Del }
  cmTaskMgr = 7;     { диспетчер завдань: Ctrl+Shift+Esc }
  cmFiles = 8;       { файловий менеджер Командер: Super+E }
  cmScreen = 9;      { в╕кно "Екран": полотно й масштаб, без клав╕ш╕ }
  cmSettings = 10;   { в╕кно "Налаштування": стор╕нки екрана й клав╕атури, без клав╕ш╕ }
  cmHomeView = 11;   { повернути ст╕л на початкове м╕сце (ADR 0020), без клав╕ш╕ }
  cmDashboard = 12;  { в╕кно "Щиток": зведений стан системи, без клав╕ш╕ }
  cmCount = 13;

  QueueCap = 256;

type
  TEvent = record
    Kind: LongInt;   { -1 = н╕чого (порожн╕й рядок журналу) }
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
{ False, якщо черга повна: под╕ю в╕дкинуто й пораховано в Dropped. }
function QueuePush(var Q: TEventQueue; const E: TEvent): Boolean;
function QueuePop(var Q: TEventQueue; out E: TEvent): Boolean;

function KeyName(Key: LongInt): string;
function ParseKey(const Name: string; out Key: LongInt): Boolean;
function BindingText(Key, Mods: LongInt): string;
{ "ctrl+w", "alt+tab", "f10". Рег╕стр не ма╓ значення, порядок модиф╕катор╕в дов╕льний. }
function ParseBinding(const Spec: string; out Key, Mods: LongInt): Boolean;
{ Чи повторю╓ться клав╕ша, поки ╖╖ тримають (╕дея таблиц╕ повтор╕в ╕з Lisa): л╕тери, цифри, розд╕лов╕
  знаки, пропуск, Backspace, Tab, Enter, стр╕лки й клав╕ш╕ редагування. Не повторюються Esc, F1..F12,
  Super ╕ службова под╕я розкладки: ╖х повтор лише шкодив би. }
function KeyRepeats(Key: LongInt): Boolean;
{ Автоповтор з прискоренням за г╕перболою (╕дея власника): п╕сля затримки RepDelayMs швидк╕сть
  (повтор╕в на секунду) r(t) = RepRateMax - (RepRateMax - RepRateStart) * S / (S + t), де S це
  RepScaleMs: швидко росте на початку й плавно п╕дходить до асимптоти RepRateMax без зламу.
  Ск╕льки повтор╕в уже мало статися, коли клав╕шу тримають HeldMs: 0 до затримки, дал╕
  1 + ц╕ла частина ╕нтеграла r(t): RepRateMax * t - (RepRateMax - RepRateStart) * S * ln(1 + t / S).
  Чиста функц╕я без годинника. }
const
  RepRateStart = 8;
  RepScaleMs = 1000;
  { Виб╕р людини (в╕кно "Клав╕атура"): затримка до першого повтору й найб╕льший темп. }
  RepDelayCount = 4;
  RepDelayTab: array[0..RepDelayCount - 1] of LongInt = (250, 400, 600, 800);
  RepRateCount = 3;
  RepRateTab: array[0..RepRateCount - 1] of LongInt = (20, 40, 60);
var
  RepDelayMs: LongInt = 400;    { за замовчуванням 400 мс ╕ 40 повтор╕в на секунду }
  RepRateMax: LongInt = 40;
  RepDelaySel: LongInt = 1;
  RepRateSel: LongInt = 1;
{ Миша (в╕кно "Налаштування -> Миша"): ╕нтервал подв╕йного клацання й швидк╕сть вказ╕вника. }
const
  DblCount = 4;
  DblTab: array[0..DblCount - 1] of LongInt = (300, 500, 700, 900);
  DblSlop = 4;               { на ск╕льки лог╕чних п╕ксел╕в можна зсунути вказ╕вник м╕ж клацаннями }
  PtrCount = 4;
  PtrNumTab: array[0..PtrCount - 1] of LongInt = (1, 1, 3, 2);   { швидк╕сть вказ╕вника = Num / Den }
  PtrDenTab: array[0..PtrCount - 1] of LongInt = (2, 1, 2, 1);
var
  DblMs: LongInt = 500;
  DblSel: LongInt = 1;
  PtrSel: LongInt = 1;
function MouseApply(DblSelNew, PtrSelNew: LongInt): Boolean;

type
  TClickTracker = record
    Have: Boolean;
    X, Y: LongInt;
    TimeMs: Int64;
  end;

{ Чи це друге клацання з пари: той самий пункт (з допуском DblSlop) ╕ не п╕зн╕ше DblMs. П╕сля пари
  л╕чильник скида╓ться, щоб трет╓ клацання не вважалося другою парою. Час переда╓ викликач. }
function ClickIsDouble(var T: TClickTracker; X, Y: LongInt; NowMs: Int64): Boolean;
{ Застосову╓ виб╕р (номери в RepDelayTab ╕ RepRateTab); поверта╓ False для номера поза межами. }
function RepApply(DelaySel, RateSel: LongInt): Boolean;
function RepeatCount(HeldMs: LongInt): LongInt;

function EventToLine(const E: TEvent): string;
{ '' якщо рядок прийнято (порожн╕й рядок да╓ Kind = -1), ╕накше текст помилки.
  PX, PY це поточна точка вказ╕вника для d ╕ u. }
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
  { масив, а не множина: у множинах Pascal елементи не б╕льш╕ за 255, а kLeft = 256 }
  for K in NamedKeys do
    if KeyName(K) = N then
    begin
      Key := K;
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
    if (Mods and M) <> 0 then Exit(False);   { той самий модиф╕катор дв╕ч╕ }
    Mods := Mods or M;
    if S = '' then Exit(False);              { спека зак╕нчу╓ться на + }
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
var
  T, Sc: Double;
begin
  if HeldMs < RepDelayMs then
    Exit(0);
  T := (HeldMs - RepDelayMs) / 1000.0;       { секунди п╕сля затримки }
  Sc := RepScaleMs / 1000.0;
  Result := 1 + Trunc(RepRateMax * T - (RepRateMax - RepRateStart) * Sc * Ln(1 + T / Sc));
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
      Exit(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D7' '#$D2#$D1#$C4#$CB#$D5': ' + Line);
    A := Copy(S, 1, P - 1);
    B := OsTrim(Copy(S, P + 1, Length(S)));
    X := OsStrToIntDef(A, MaxInt);
    Y := OsStrToIntDef(B, MaxInt);
    if (X = MaxInt) or (Y = MaxInt) then
      Exit(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D7' '#$D2#$D1#$C4#$CB#$D5': ' + Line);
    E := MakeMouse(evMouseMove, X, Y);
  end
  else if (Length(S) > 2) and (S[1] = 'k') and (S[2] = ' ') then
  begin
    Spec := OsTrim(Copy(S, 3, Length(S)));
    if not ParseBinding(Spec, Key, Mods) then
      Exit(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1': ' + Line);
    E := MakeKey(Key, Mods);
  end
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1': ' + Line;
end;

end.
