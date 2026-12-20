{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Журнал введення й "мавпа" для самотест╕в Вишн╕.

  ╤дея з вивчення Lisa (docs/UI-LISA-NOTES.md, розд╕л про под╕╖): записувати
  введення стисло - лише те, що зм╕нилося, час р╕зницею, - а пот╕м в╕дтворювати
  у QEMU й пор╕внювати екран. Поруч сто╖ть випадковий випробувач ╕з ф╕ксованим
  зерном: той самий запуск повторю╓ться, тож зб╕й можна показати й виправити.

  Усе без купи й без винятк╕в: журнал це масив байт╕в ф╕ксованого розм╕ру;
  переповнення не пише н╕чого й пов╕домля╓ про це, а не обр╕за╓ запис навп╕л.

  Формат запису (перший байт: верхн╕й н╕блл - вид, нижн╕й - параметр):
    $1f  код   - клав╕ша: f = 1 натиснуто, 0 в╕дпущено; дал╕ байт коду
    $2_  d     - миша на малий крок: байт d = (dx+8) shl 4 or (dy+8), кроки -8..7
    $3_  xx yy - миша в абсолютних координатах: два слова, старший байт першим
    $4b        - кнопка миш╕: b = 1 натиснуто, 0 в╕дпущено
    $5n  ...   - час: n = 1 -> один байт, n = 2 -> два байти (старший першим);
                 одиниця 50 мс, як ╕ в Lisa (менший журнал)

  В╕дтворення в╕дновлю╓ повний стан миш╕ з початку: перша позиц╕я запису╓ться
  абсолютно, дал╕ лише зм╕ни. }
unit vy_journal;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  JOURNAL_CAPACITY = 16384;
  JOURNAL_TIME_UNIT_MS = 50;
  MONKEY_MAX_SKIP = 16;

type
  TJournalKind = (jkEnd, jkKey, jkMouse, jkButton, jkTime);

  TJournalEvent = record
    Kind: TJournalKind;
    Key: LongInt;        { jkKey: код }
    Down: Boolean;       { jkKey, jkButton }
    X, Y: LongInt;       { jkMouse: абсолютн╕ координати }
    Units: LongInt;      { jkTime: к╕льк╕сть по 50 мс }
  end;

  TJournal = record
    Data: array[0..JOURNAL_CAPACITY - 1] of Byte;
    Count: LongInt;      { ск╕льки байт╕в записано }
    Cursor: LongInt;     { зв╕дки чита╓мо }
    Overflow: Boolean;   { запис не пом╕стився }
    LastX, LastY: LongInt;
    HaveMouse: Boolean;
    PendingMs: LongInt;  { час, що ще не потрапив у журнал (залишок до одиниц╕) }
  end;

procedure JournalInit(out J: TJournal);

{ Запис. Повертають False ╕ ставлять Overflow, якщо м╕сця не стало; тод╕
  жодного нап╕взапису не лиша╓ться. }
function JournalKey(var J: TJournal; Code: LongInt; Down: Boolean): Boolean;
function JournalMouse(var J: TJournal; X, Y: LongInt): Boolean;
function JournalButton(var J: TJournal; Down: Boolean): Boolean;
{ Ск╕льки м╕л╕секунд минуло в╕д попередньо╖ под╕╖. Кратн╕ 50 мс складаються,
  залишок переходить до наступного виклику. }
function JournalElapsed(var J: TJournal; Ms: LongInt): Boolean;

{ Читання з початку. }
procedure JournalRewind(var J: TJournal);
function JournalNext(var J: TJournal; out Event: TJournalEvent): Boolean;

{ ---- Мавпа ---- }

type
  TMonkey = record
    State: LongWord;
    Width, Height: LongInt;
    X, Y: LongInt;
    ButtonDown: Boolean;
    SkipCount: LongInt;
    Skip: array[0..MONKEY_MAX_SKIP - 1] of LongInt;
  end;

procedure MonkeyInit(out M: TMonkey; Seed: LongWord; Width, Height: LongInt);

{ Код клав╕ш╕, яко╖ мавпа н╕коли не натиска╓ (руйн╕вн╕ д╕╖: видалення,
  форматування). Поверта╓ False, якщо список уже повний. }
function MonkeySkipKey(var M: TMonkey; Code: LongInt): Boolean;

{ Наступна випадкова под╕я. Н╕коли не поверта╓ jkEnd. Клав╕ш╕ беруться з
  д╕апазону 1..127 без заборонених. }
procedure MonkeyNext(var M: TMonkey; out Event: TJournalEvent);

{ Записати у журнал под╕ю (будь-якого виду); False при переповненн╕. }
function JournalAdd(var J: TJournal; const Event: TJournalEvent): Boolean;

implementation

procedure JournalInit(out J: TJournal);
begin
  J.Count := 0;
  J.Cursor := 0;
  J.Overflow := False;
  J.LastX := 0;
  J.LastY := 0;
  J.HaveMouse := False;
  J.PendingMs := 0;
end;

function Reserve(var J: TJournal; Bytes: LongInt): Boolean;
begin
  if J.Count + Bytes > JOURNAL_CAPACITY then
  begin
    J.Overflow := True;
    Exit(False);
  end;
  Result := True;
end;

procedure Put(var J: TJournal; B: LongInt);
begin
  J.Data[J.Count] := Byte(B and $FF);
  Inc(J.Count);
end;

function JournalKey(var J: TJournal; Code: LongInt; Down: Boolean): Boolean;
begin
  if (Code < 0) or (Code > 255) or not Reserve(J, 2) then
    Exit(False);
  if Down then Put(J, $11) else Put(J, $10);
  Put(J, Code);
  Result := True;
end;

function JournalMouse(var J: TJournal; X, Y: LongInt): Boolean;
var
  Dx, Dy: LongInt;
begin
  if (X < 0) or (X > 65535) or (Y < 0) or (Y > 65535) then
    Exit(False);
  if J.HaveMouse and (X = J.LastX) and (Y = J.LastY) then
    Exit(True);                       { н╕чого не зм╕нилося - н╕чого не пишемо }
  Dx := X - J.LastX;
  Dy := Y - J.LastY;
  if J.HaveMouse and (Dx >= -8) and (Dx <= 7) and (Dy >= -8) and (Dy <= 7) then
  begin
    if not Reserve(J, 2) then Exit(False);
    Put(J, $20);
    Put(J, ((Dx + 8) shl 4) or (Dy + 8));
  end
  else
  begin
    if not Reserve(J, 5) then Exit(False);
    Put(J, $30);
    Put(J, X shr 8); Put(J, X);
    Put(J, Y shr 8); Put(J, Y);
  end;
  J.LastX := X;
  J.LastY := Y;
  J.HaveMouse := True;
  Result := True;
end;

function JournalButton(var J: TJournal; Down: Boolean): Boolean;
begin
  if not Reserve(J, 1) then Exit(False);
  if Down then Put(J, $41) else Put(J, $40);
  Result := True;
end;

function JournalElapsed(var J: TJournal; Ms: LongInt): Boolean;
var
  Units, Chunk: LongInt;
begin
  if Ms < 0 then Exit(False);
  J.PendingMs := J.PendingMs + Ms;
  Units := J.PendingMs div JOURNAL_TIME_UNIT_MS;
  if Units = 0 then Exit(True);
  while Units > 0 do
  begin
    if Units > 65535 then Chunk := 65535 else Chunk := Units;
    if Chunk <= 255 then
    begin
      if not Reserve(J, 2) then Exit(False);
      Put(J, $51); Put(J, Chunk);
    end
    else
    begin
      if not Reserve(J, 3) then Exit(False);
      Put(J, $52); Put(J, Chunk shr 8); Put(J, Chunk);
    end;
    Dec(Units, Chunk);
    J.PendingMs := J.PendingMs - Chunk * JOURNAL_TIME_UNIT_MS;
  end;
  Result := True;
end;

function JournalAdd(var J: TJournal; const Event: TJournalEvent): Boolean;
begin
  case Event.Kind of
    jkKey: Result := JournalKey(J, Event.Key, Event.Down);
    jkMouse: Result := JournalMouse(J, Event.X, Event.Y);
    jkButton: Result := JournalButton(J, Event.Down);
    jkTime: Result := JournalElapsed(J, Event.Units * JOURNAL_TIME_UNIT_MS);
  else
    Result := False;
  end;
end;

procedure JournalRewind(var J: TJournal);
begin
  J.Cursor := 0;
  J.HaveMouse := False;
  J.LastX := 0;
  J.LastY := 0;
end;

function JournalNext(var J: TJournal; out Event: TJournalEvent): Boolean;
var
  Op, Kind, Param: LongInt;
  Have: LongInt;
begin
  Event.Kind := jkEnd;
  Event.Key := 0;
  Event.Down := False;
  Event.X := 0;
  Event.Y := 0;
  Event.Units := 0;
  Result := False;
  if J.Cursor >= J.Count then Exit;
  Op := J.Data[J.Cursor];
  Kind := Op shr 4;
  Param := Op and $F;
  Have := J.Count - J.Cursor;
  case Kind of
    1:
      begin
        if Have < 2 then Exit;
        Event.Kind := jkKey;
        Event.Down := Param <> 0;
        Event.Key := J.Data[J.Cursor + 1];
        Inc(J.Cursor, 2);
      end;
    2:
      begin
        if Have < 2 then Exit;
        Event.Kind := jkMouse;
        J.LastX := J.LastX + LongInt(J.Data[J.Cursor + 1] shr 4) - 8;
        J.LastY := J.LastY + LongInt(J.Data[J.Cursor + 1] and $F) - 8;
        Event.X := J.LastX;
        Event.Y := J.LastY;
        Inc(J.Cursor, 2);
      end;
    3:
      begin
        if Have < 5 then Exit;
        Event.Kind := jkMouse;
        J.LastX := (J.Data[J.Cursor + 1] shl 8) or J.Data[J.Cursor + 2];
        J.LastY := (J.Data[J.Cursor + 3] shl 8) or J.Data[J.Cursor + 4];
        Event.X := J.LastX;
        Event.Y := J.LastY;
        J.HaveMouse := True;
        Inc(J.Cursor, 5);
      end;
    4:
      begin
        Event.Kind := jkButton;
        Event.Down := Param <> 0;
        Inc(J.Cursor);
      end;
    5:
      begin
        if Param = 1 then
        begin
          if Have < 2 then Exit;
          Event.Units := J.Data[J.Cursor + 1];
          Inc(J.Cursor, 2);
        end
        else if Param = 2 then
        begin
          if Have < 3 then Exit;
          Event.Units := (J.Data[J.Cursor + 1] shl 8) or J.Data[J.Cursor + 2];
          Inc(J.Cursor, 3);
        end
        else
          Exit;
        Event.Kind := jkTime;
      end;
  else
    Exit;                              { нев╕домий код: журнал пошкоджено }
  end;
  Result := True;
end;

{ ---- Мавпа ---- }

function MonkeyRandom(var M: TMonkey; Limit: LongInt): LongInt;
begin
  { Л╕н╕йний конгруентний генератор: просто, повторюваний, без залежностей. }
  M.State := M.State * 1664525 + 1013904223;
  Result := LongInt((M.State shr 8) mod LongWord(Limit));
end;

procedure MonkeyInit(out M: TMonkey; Seed: LongWord; Width, Height: LongInt);
begin
  M.State := Seed;
  if Width < 1 then Width := 1;
  if Height < 1 then Height := 1;
  M.Width := Width;
  M.Height := Height;
  M.X := Width div 2;
  M.Y := Height div 2;
  M.ButtonDown := False;
  M.SkipCount := 0;
end;

function MonkeySkipKey(var M: TMonkey; Code: LongInt): Boolean;
begin
  if M.SkipCount >= MONKEY_MAX_SKIP then Exit(False);
  M.Skip[M.SkipCount] := Code;
  Inc(M.SkipCount);
  Result := True;
end;

function Skipped(const M: TMonkey; Code: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to M.SkipCount - 1 do
    if M.Skip[I] = Code then
      Exit(True);
end;

procedure MonkeyNext(var M: TMonkey; out Event: TJournalEvent);
var
  Roll, Code, Tries: LongInt;
begin
  Event.Kind := jkTime;
  Event.Key := 0;
  Event.Down := False;
  Event.X := M.X;
  Event.Y := M.Y;
  Event.Units := 1;
  Roll := MonkeyRandom(M, 100);
  if Roll < 55 then
  begin
    { Рух: найчаст╕ше - малий крок, ╕нод╕ - стрибок. П╕д час перетягування
      (кнопка натиснута) рух╕в б╕льше, як у "мавпи" Lisa. }
    Event.Kind := jkMouse;
    if MonkeyRandom(M, 10) < 8 then
    begin
      M.X := M.X + MonkeyRandom(M, 15) - 7;
      M.Y := M.Y + MonkeyRandom(M, 15) - 7;
    end
    else
    begin
      M.X := MonkeyRandom(M, M.Width);
      M.Y := MonkeyRandom(M, M.Height);
    end;
    if M.X < 0 then M.X := 0;
    if M.Y < 0 then M.Y := 0;
    if M.X >= M.Width then M.X := M.Width - 1;
    if M.Y >= M.Height then M.Y := M.Height - 1;
    Event.X := M.X;
    Event.Y := M.Y;
  end
  else if Roll < 75 then
  begin
    Event.Kind := jkButton;
    M.ButtonDown := not M.ButtonDown;
    Event.Down := M.ButtonDown;
  end
  else if Roll < 90 then
  begin
    Event.Kind := jkKey;
    Tries := 0;
    repeat
      Code := 1 + MonkeyRandom(M, 127);
      Inc(Tries);
    until (not Skipped(M, Code)) or (Tries >= 64);
    if Skipped(M, Code) then
    begin
      { Ус╕ спроби влучили в заборонене: краще час, н╕ж заборонена клав╕ша. }
      Event.Kind := jkTime;
      Event.Units := 1;
    end
    else
    begin
      Event.Key := Code;
      Event.Down := MonkeyRandom(M, 2) = 0;
    end;
  end
  else
    Event.Units := 1 + MonkeyRandom(M, 6);
end;

end.
