{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Вишня на торті": приємні сюрпризи для людей.

  Правило власника: вони добрі й нешкідливі. Нічого не змінюють у даних і доступі, не
  перехоплюють клавіш чи клацань, минають самі. Модуль лише дивиться на події й дату та малює
  поверх кадру. Час і дату дає викликач, тому все перевіряється без годинника.

    цвітіння   10 квітня - 10 травня, раз на день: кілька секунд летять пелюстки;
    кісточка   сім клацань поспіль по вишні у стрічці меню: кісточка проростає в деревце;
    садок      9 березня: рядок Шевченка під годинником увесь день;
    абетка     набрана підряд уся українська абетка: великі літери й присвята Чебанику;
    торт       річниця першого запуску: вишня сідає на торт.
}
unit vy_easter;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame;

const
  eeNone = 0;
  eeBlossom = 1;
  eeSprout = 2;
  eeLetters = 3;
  eeCake = 4;

  EggTickMs = 100;          { крок анімації }
  CherryClicksNeeded = 7;
  CherryClickGapMs = 1000;  { довша пауза починає лічбу спочатку }
  AlphabetCount = 33;

type
  TEgg = record
    Kind: LongInt;          { eeNone, якщо нічого не грає }
    Frame: LongInt;
    Years: LongInt;         { для торта: скільки років }
    Clicks: LongInt;
    LastClickMs: Int64;
    AlphaPos: LongInt;      { скільки літер абетки вже набрано підряд }
  end;

var
  { Зберігаються в налаштуваннях: дата першого запуску й день останнього сюрпризу (РРРРММДД). }
  EggFirstRun: LongInt = 0;
  EggSeenDay: LongInt = 0;

procedure EggInit(var E: TEgg);
{ Клацання по вишні у стрічці меню; True, якщо сьомим запустився сюрприз. }
function EggCherryClick(var E: TEgg; NowMs: Int64): Boolean;
{ Набраний символ (UTF-8, '' для клавіш без тексту); True, коли абетку набрано до кінця. }
function EggType(var E: TEgg; const Ch: UTF8String): Boolean;
{ Дата сьогодні. Запам'ятовує перший запуск і запускає цвітіння чи торт раз на день.
  True, якщо треба зберегти налаштування. }
function EggDate(var E: TEgg; Year, Month, Day: LongInt): Boolean;
function EggSeasonBlossom(Month, Day: LongInt): Boolean;
function EggSeasonGarden(Month, Day: LongInt): Boolean;
function EggLength(Kind: LongInt): LongInt;
{ Наступний кадр; після останнього сюрприз закінчується. }
procedure EggTick(var E: TEgg);
{ Малює поточний сюрприз поверх кадру. Top це перший рядок під стрічкою меню. }
procedure EggDraw(var F: TFrame; const E: TEgg; Top: LongInt);
{ Рядок під годинником 9 березня. }
procedure EggDrawGarden(var F: TFrame; Top: LongInt);
{ Літера абетки за номером 0..32, мала. }
function EggLetter(I: LongInt): UTF8String;

implementation

uses
  vy_os, vy_text;

const
  { Усі українські літери тут двобайтові в UTF-8: спершу малі, потім великі.
    Один рядок замінює 66 окремих рядкових елементів і їхні fixup-и. }
  UkrainianAlphabet: UTF8String =
    'абвгґдеєжзиіїйклмнопрстуфхцчшщьюяАБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ';

function EggLetter(I: LongInt): UTF8String;
begin
  if (I < 0) or (I >= AlphabetCount) then
    Exit('');
  EggLetter := Copy(UkrainianAlphabet, I * 2 + 1, 2);
end;

procedure EggInit(var E: TEgg);
begin
  E.Kind := eeNone;
  E.Frame := 0;
  E.Years := 0;
  E.Clicks := 0;
  E.LastClickMs := 0;
  E.AlphaPos := 0;
end;

procedure Start(var E: TEgg; Kind: LongInt);
begin
  E.Kind := Kind;
  E.Frame := 0;
end;

function EggCherryClick(var E: TEgg; NowMs: Int64): Boolean;
begin
  if (E.Clicks > 0) and ((NowMs < E.LastClickMs) or (NowMs - E.LastClickMs > CherryClickGapMs)) then
    E.Clicks := 0;
  E.LastClickMs := NowMs;
  Inc(E.Clicks);
  EggCherryClick := E.Clicks >= CherryClicksNeeded;
  if EggCherryClick then
  begin
    E.Clicks := 0;
    Start(E, eeSprout);
  end;
end;

function EggType(var E: TEgg; const Ch: UTF8String): Boolean;
var
  P, LetterIndex: LongInt;
begin
  EggType := False;
  if Ch = '' then
    Exit;               { Shift, стрілки й перемикання розкладки набору не перебивають }
  if Length(Ch) <> 2 then
  begin
    E.AlphaPos := 0;
    Exit;
  end;
  P := Pos(Ch, UkrainianAlphabet);
  if (P > 0) and ((P mod 2) = 1) then
  begin
    { Позиція непарна: початок двобайтової літери, не середина UTF-8 символу. }
    LetterIndex := ((P - 1) div 2) mod AlphabetCount;
    if LetterIndex = E.AlphaPos then
      Inc(E.AlphaPos)
    else if LetterIndex = 0 then
      E.AlphaPos := 1
    else
      E.AlphaPos := 0;
  end
  else
    E.AlphaPos := 0;
  if E.AlphaPos = AlphabetCount then
  begin
    E.AlphaPos := 0;
    Start(E, eeLetters);
    EggType := True;
  end;
end;

function EggSeasonBlossom(Month, Day: LongInt): Boolean;
begin
  EggSeasonBlossom := ((Month = 4) and (Day >= 10) and (Day <= 30)) or
    ((Month = 5) and (Day >= 1) and (Day <= 10));
end;

function EggSeasonGarden(Month, Day: LongInt): Boolean;
begin
  EggSeasonGarden := (Month = 3) and (Day = 9);
end;

function EggDate(var E: TEgg; Year, Month, Day: LongInt): Boolean;
var
  Today: LongInt;
begin
  EggDate := False;
  { Годинник без батарейки показує давнину: такій даті не віримо. }
  if (Year < 2026) or (Year > 9999) or (Month < 1) or (Month > 12) or (Day < 1) or (Day > 31) then
    Exit;
  Today := Year * 10000 + Month * 100 + Day;
  if EggFirstRun = 0 then
  begin
    EggFirstRun := Today;
    EggDate := True;
  end;
  if EggSeenDay = Today then
    Exit;
  if (Year > EggFirstRun div 10000) and (Today mod 10000 = EggFirstRun mod 10000) then
  begin
    E.Years := Year - EggFirstRun div 10000;
    Start(E, eeCake);
  end
  else if EggSeasonBlossom(Month, Day) then
    Start(E, eeBlossom)
  else
    Exit;
  EggSeenDay := Today;
  EggDate := True;
end;

function EggLength(Kind: LongInt): LongInt;
begin
  case Kind of
    eeBlossom: EggLength := 90;
    eeSprout: EggLength := 60;
    eeLetters: EggLength := 70;
    eeCake: EggLength := 70;
  else
    EggLength := 0;
  end;
end;

procedure EggTick(var E: TEgg);
begin
  if E.Kind = eeNone then
    Exit;
  Inc(E.Frame);
  if E.Frame >= EggLength(E.Kind) then
  begin
    E.Kind := eeNone;
    E.Frame := 0;
  end;
end;

{ ---- малювання ---- }

procedure Dot(var F: TFrame; X, Y: LongInt; Black: Boolean);
begin
  if (X >= 0) and (Y >= 0) and (X < FrameW(F)) and (Y < FrameH(F)) then
    FrameSet(F, X, Y, Black);
end;

procedure Disc(var F: TFrame; CX, CY, R: LongInt; Black: Boolean);
var
  DX, DY: LongInt;
begin
  for DY := -R to R do
    for DX := -R to R do
      if DX * DX + DY * DY <= R * R + R then
        Dot(F, CX + DX, CY + DY, Black);
end;

{ Пелюстка з чорним обрисом: видно і на світлому, і на темному тлі. }
procedure Petal(var F: TFrame; X, Y, Turn: LongInt);
const
  Flat: array[0..4] of string = ('.###..', '#ooo#.', '#oooo#', '.#oo#.', '..##..');
  Tall: array[0..4] of string = ('..##..', '.#oo#.', '#ooo#.', '#oo#..', '.##...');
var
  R, C: LongInt;
  Ch: Char;
begin
  for R := 0 to 4 do
    for C := 1 to 6 do
    begin
      if Turn = 0 then Ch := Flat[R][C] else Ch := Tall[R][C];
      if Ch = '#' then Dot(F, X + C - 1, Y + R, True)
      else if Ch = 'o' then Dot(F, X + C - 1, Y + R, False);
    end;
end;

{ Вишнева квітка: п'ять білих пелюсток з обрисом і серединка. }
procedure Flower(var F: TFrame; X, Y: LongInt);
const
  Rows: array[0..10] of string = (
    '....###....', '...#ooo#...', '.###ooo###.', '#ooo#o#ooo#', '#oooo#oooo#', '.##o###o##.',
    '..#oo#oo#..', '.#ooo#ooo#.', '.#oo#.#oo#.', '..##...##..', '...........');
var
  R, C: LongInt;
begin
  for R := 0 to High(Rows) do
    for C := 1 to Length(Rows[R]) do
      if Rows[R][C] = '#' then Dot(F, X + C - 1, Y + R, True)
      else if Rows[R][C] = 'o' then Dot(F, X + C - 1, Y + R, False);
end;

procedure DrawBlossom(var F: TFrame; Frame, Top: LongInt);
var
  I, X, Y, W, H, Sway: LongInt;
begin
  W := FrameW(F);
  H := FrameH(F) - Top;
  if (W < 16) or (H < 16) then
    Exit;
  for I := 0 to 27 do
  begin
    { Початок над екраном і різна швидкість: без випадковості, кадр відтворюваний. }
    Y := Frame * (3 + I mod 4) - (I * 37) mod H;
    if (Y < 0) or (Y >= H) then
      Continue;
    Sway := ((Frame + I * 3) div 4) mod 8;
    if Sway > 4 then Sway := 8 - Sway;
    X := ((I * 131) mod W + Frame * (I mod 3) div 2 + Sway * 2) mod W;
    if I mod 4 = 0 then
      Flower(F, X, Top + Y)
    else
      Petal(F, X, Top + Y, ((Frame + I) div 3) mod 2);
  end;
end;

{ Біла картка з рамкою й тінню по середині кадру; повертає лівий верхній кут. }
procedure Card(var F: TFrame; W, H, Top: LongInt; var X, Y: LongInt);
begin
  X := (FrameW(F) - W) div 2;
  if X < 0 then X := 0;
  Y := Top + (FrameH(F) - Top - H) div 2;
  if Y < Top then Y := Top;
  FillRect(F, X + 3, Y + 3, X + W + 3, Y + H + 3, PatBlack);
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
end;

procedure Centered(var F: TFrame; CX, Y: LongInt; const S: string);
begin
  DrawTextUtf8(F, CX - TextWidthUtf8(S) div 2, Y, S, True);
end;

{ Кісточка в землі тріскає, росте пагін, з'являються листки й вишня. }
procedure DrawSprout(var F: TFrame; Frame, Top: LongInt);
var
  X, Y, CX, Ground, H, I, L: LongInt;
begin
  Card(F, 108, 84, Top, X, Y);
  CX := X + 54;
  Ground := Y + 68;
  HLine(F, X + 14, X + 93, Ground, True);
  Disc(F, CX, Ground + 4, 3, True);
  Dot(F, CX - 1, Ground + 3, False);
  if Frame > 8 then
  begin
    H := Frame - 8;
    if H > 34 then H := 34;
    for I := 0 to H do
    begin
      Dot(F, CX + (I div 12) mod 2, Ground - I, True);
      Dot(F, CX + 1 + (I div 12) mod 2, Ground - I, True);
    end;
    { листки розкриваються на двох висотах }
    if H > 14 then
    begin
      L := H - 14;
      if L > 9 then L := 9;
      for I := 1 to L do
      begin
        Dot(F, CX - I, Ground - 14 - I div 2, True);
        Dot(F, CX - I, Ground - 14 - I div 2 - 1 - (I * (L - I)) div 8, True);
      end;
    end;
    if H > 24 then
    begin
      L := H - 24;
      if L > 9 then L := 9;
      for I := 1 to L do
      begin
        Dot(F, CX + 1 + I, Ground - 24 - I div 2, True);
        Dot(F, CX + 1 + I, Ground - 24 - I div 2 - 1 - (I * (L - I)) div 8, True);
      end;
    end;
  end;
  if Frame > 44 then
  begin
    L := Frame - 44;
    if L > 6 then L := 6;
    Disc(F, CX + 1, Ground - 40, L, True);
    if L > 3 then
      Disc(F, CX - 1, Ground - 42, 1, False);
  end;
  Centered(F, CX, Y + 5, 'Вишня росте');
end;

{ Рядок літер удвічі більшими пікселями: спершу в окремий кадр, потім переносимо крапки. }
procedure BigText(var F: TFrame; CX, Y: LongInt; const S: UTF8String);
var
  T: TFrame;
  W, PX, PY, DX, DY: LongInt;
begin
  W := TextWidthUtf8(S);
  if W <= 0 then
    Exit;
  FrameInit(T, W + 1, 10);
  DrawTextUtf8(T, 0, 0, S, True);
  for PY := 0 to 9 do
    for PX := 0 to W do
      if FrameGet(T, PX, PY) then
        for DY := 0 to 1 do
          for DX := 0 to 1 do
            Dot(F, CX - W + PX * 2 + DX, Y + PY * 2 + DY, True);
end;

procedure DrawLetters(var F: TFrame; Frame, Top: LongInt);
var
  X, Y, CX, I, Shown: LongInt;
  Row: array[0..2] of UTF8String;
begin
  Card(F, 186, 100, Top, X, Y);
  CX := X + 93;
  Shown := Frame;
  if Shown > AlphabetCount then Shown := AlphabetCount;
  for I := 0 to 2 do
    Row[I] := '';
  for I := 0 to Shown - 1 do
    Row[I div 11] := Row[I div 11] + Copy(UkrainianAlphabet, (AlphabetCount + I) * 2 + 1, 2);
  for I := 0 to 2 do
    BigText(F, CX, Y + 6 + I * 22, Row[I]);
  if Frame > AlphabetCount then
  begin
    Centered(F, CX, Y + 74, 'Шрифт "Вишнева"');
    Centered(F, CX, Y + 86, 'пам''яті Василя Чебаника');
  end;
end;

procedure DrawCakeEgg(var F: TFrame; Frame, Years, Top: LongInt);
var
  X, Y, CX, Fall, CY, I: LongInt;
begin
  Card(F, 132, 92, Top, X, Y);
  CX := X + 66;
  FrameRect(F, CX - 30, Y + 46, CX + 30, Y + 68, True);
  FillRect(F, CX - 29, Y + 47, CX + 29, Y + 52, PatGray50);
  FrameRect(F, CX - 20, Y + 34, CX + 20, Y + 47, True);
  FillRect(F, CX - 19, Y + 35, CX + 19, Y + 39, PatGray50);
  HLine(F, CX - 38, CX + 37, Y + 68, True);
  { вишня падає зверху й лишається на торті }
  Fall := Frame * 3;
  if Fall > 21 then Fall := 21;
  CY := Y + 7 + Fall;
  Disc(F, CX, CY, 5, True);
  Disc(F, CX - 2, CY - 2, 1, False);
  for I := 1 to 6 do
    Dot(F, CX + I div 2, CY - 5 - I, True);
  if Years = 1 then
    Centered(F, CX, Y + 76, 'Нам рік. Дякуємо!')
  else
    Centered(F, CX, Y + 76, 'Разом років: ' + OsIntToStr(Years));
end;

procedure EggDraw(var F: TFrame; const E: TEgg; Top: LongInt);
begin
  case E.Kind of
    eeBlossom: DrawBlossom(F, E.Frame, Top);
    eeSprout: DrawSprout(F, E.Frame, Top);
    eeLetters: DrawLetters(F, E.Frame, Top);
    eeCake: DrawCakeEgg(F, E.Frame, E.Years, Top);
  end;
end;

procedure EggDrawGarden(var F: TFrame; Top: LongInt);
const
  Line = 'Садок вишневий коло хати';
var
  W, X: LongInt;
begin
  W := TextWidthUtf8(Line) + 10;
  X := FrameW(F) - W - 4;
  if X < 0 then X := 0;
  FillRect(F, X, Top + 2, X + W, Top + 15, PatWhite);
  FrameRect(F, X, Top + 2, X + W, Top + 15, True);
  DrawTextUtf8(F, X + 5, Top + 4, Line, True);
end;

end.
