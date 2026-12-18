{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Вишня на торт╕": при╓мн╕ сюрпризи для людей.

  Правило власника: вони добр╕ й нешк╕длив╕. Н╕чого не зм╕нюють у даних ╕ доступ╕, не
  перехоплюють клав╕ш чи клацань, минають сам╕. Модуль лише дивиться на под╕╖ й дату та малю╓
  поверх кадру. Час ╕ дату да╓ викликач, тому все перев╕ря╓ться без годинника.

    цв╕т╕ння   10 кв╕тня - 10 травня, раз на день: к╕лька секунд летять пелюстки;
    к╕сточка   с╕м клацань посп╕ль по вишн╕ у стр╕чц╕ меню: к╕сточка пророста╓ в деревце;
    садок      9 березня: рядок Шевченка п╕д годинником увесь день;
    абетка     набрана п╕дряд уся укра╖нська абетка: велик╕ л╕тери й присвята Чебанику;
    торт       р╕чниця першого запуску: вишня с╕да╓ на торт.
}
unit vy_easter;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  eeNone = 0;
  eeBlossom = 1;
  eeSprout = 2;
  eeLetters = 3;
  eeCake = 4;

  EggTickMs = 100;          { крок ан╕мац╕╖ }
  CherryClicksNeeded = 7;
  CherryClickGapMs = 1000;  { довша пауза почина╓ л╕чбу спочатку }
  AlphabetCount = 33;

type
  TEgg = record
    Kind: LongInt;          { eeNone, якщо н╕чого не гра╓ }
    Frame: LongInt;
    Years: LongInt;         { для торта: ск╕льки рок╕в }
    Clicks: LongInt;
    LastClickMs: Int64;
    AlphaPos: LongInt;      { ск╕льки л╕тер абетки вже набрано п╕дряд }
  end;

var
  { Збер╕гаються в налаштуваннях: дата першого запуску й день останнього сюрпризу (РРРРММДД). }
  EggFirstRun: LongInt = 0;
  EggSeenDay: LongInt = 0;

procedure EggInit(var E: TEgg);
{ Клацання по вишн╕ у стр╕чц╕ меню; True, якщо сьомим запустився сюрприз. }
function EggCherryClick(var E: TEgg; NowMs: Int64): Boolean;
{ Набраний символ (UTF-8, '' для клав╕ш без тексту); True, коли абетку набрано до к╕нця. }
function EggType(var E: TEgg; const Ch: string): Boolean;
{ Дата сьогодн╕. Запам'ятову╓ перший запуск ╕ запуска╓ цв╕т╕ння чи торт раз на день.
  True, якщо треба зберегти налаштування. }
function EggDate(var E: TEgg; Year, Month, Day: LongInt): Boolean;
function EggSeasonBlossom(Month, Day: LongInt): Boolean;
function EggSeasonGarden(Month, Day: LongInt): Boolean;
function EggLength(Kind: LongInt): LongInt;
{ Наступний кадр; п╕сля останнього сюрприз зак╕нчу╓ться. }
procedure EggTick(var E: TEgg);
{ Малю╓ поточний сюрприз поверх кадру. Top це перший рядок п╕д стр╕чкою меню. }
procedure EggDraw(var F: TFrame; const E: TEgg; Top: LongInt);
{ Рядок п╕д годинником 9 березня. }
procedure EggDrawGarden(var F: TFrame; Top: LongInt);
{ Л╕тера абетки за номером 0..32, мала. }
function EggLetter(I: LongInt): string;

implementation

uses
  vy_os, vy_text;

const
  Lower: array[0..AlphabetCount - 1] of string = (#$C1'', #$C2'', #$D7'', #$C7'', #$AD'', #$C4'', #$C5'', #$A4'', #$D6'', #$DA'',
    #$C9'', #$A6'', #$A7'', #$CA'', #$CB'', #$CC'', #$CD'', #$CE'', #$CF'', #$D0'', #$D2'', #$D3'', #$D4'', #$D5'', #$C6'', #$C8'', #$C3'', #$DE'', #$DB'',
    #$DD'', #$D8'', #$C0'', #$D1'');
  Upper: array[0..AlphabetCount - 1] of string = (#$E1'', #$E2'', #$F7'', #$E7'', #$BD'', #$E4'', #$E5'', #$B4'', #$F6'', #$FA'',
    #$E9'', #$B6'', #$B7'', #$EA'', #$EB'', #$EC'', #$ED'', #$EE'', #$EF'', #$F0'', #$F2'', #$F3'', #$F4'', #$F5'', #$E6'', #$E8'', #$E3'', #$FE'', #$FB'',
    #$FD'', #$F8'', #$E0'', #$F1'');

function EggLetter(I: LongInt): string;
begin
  if (I < 0) or (I >= AlphabetCount) then
    Exit('');
  Result := Lower[I];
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
  Result := E.Clicks >= CherryClicksNeeded;
  if Result then
  begin
    E.Clicks := 0;
    Start(E, eeSprout);
  end;
end;

function EggType(var E: TEgg; const Ch: string): Boolean;
begin
  Result := False;
  if Ch = '' then
    Exit;               { Shift, стр╕лки й перемикання розкладки набору не перебивають }
  if (Ch = Lower[E.AlphaPos]) or (Ch = Upper[E.AlphaPos]) then
    Inc(E.AlphaPos)
  else if (Ch = Lower[0]) or (Ch = Upper[0]) then
    E.AlphaPos := 1
  else
    E.AlphaPos := 0;
  if E.AlphaPos = AlphabetCount then
  begin
    E.AlphaPos := 0;
    Start(E, eeLetters);
    Result := True;
  end;
end;

function EggSeasonBlossom(Month, Day: LongInt): Boolean;
begin
  Result := ((Month = 4) and (Day >= 10) and (Day <= 30)) or
    ((Month = 5) and (Day >= 1) and (Day <= 10));
end;

function EggSeasonGarden(Month, Day: LongInt): Boolean;
begin
  Result := (Month = 3) and (Day = 9);
end;

function EggDate(var E: TEgg; Year, Month, Day: LongInt): Boolean;
var
  Today: LongInt;
begin
  Result := False;
  { Годинник без батарейки показу╓ давнину: так╕й дат╕ не в╕римо. }
  if (Year < 2026) or (Year > 9999) or (Month < 1) or (Month > 12) or (Day < 1) or (Day > 31) then
    Exit;
  Today := Year * 10000 + Month * 100 + Day;
  if EggFirstRun = 0 then
  begin
    EggFirstRun := Today;
    Result := True;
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
  Result := True;
end;

function EggLength(Kind: LongInt): LongInt;
begin
  case Kind of
    eeBlossom: Result := 90;
    eeSprout: Result := 60;
    eeLetters: Result := 70;
    eeCake: Result := 70;
  else
    Result := 0;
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

{ Пелюстка з чорним обрисом: видно ╕ на св╕тлому, ╕ на темному тл╕. }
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

{ Вишнева кв╕тка: п'ять б╕лих пелюсток з обрисом ╕ серединка. }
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
    { Початок над екраном ╕ р╕зна швидк╕сть: без випадковост╕, кадр в╕дтворюваний. }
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

{ Б╕ла картка з рамкою й т╕нню по середин╕ кадру; поверта╓ л╕вий верхн╕й кут. }
procedure Card(var F: TFrame; W, H, Top: LongInt; out X, Y: LongInt);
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
  DrawText(F, CX - TextWidth(S) div 2, Y, S, True);
end;

{ К╕сточка в земл╕ тр╕ска╓, росте паг╕н, з'являються листки й вишня. }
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
  Centered(F, CX, Y + 5, #$F7#$C9#$DB#$CE#$D1' '#$D2#$CF#$D3#$D4#$C5'');
end;

{ Рядок л╕тер удв╕ч╕ б╕льшими п╕кселями: спершу в окремий кадр, пот╕м переносимо крапки. }
procedure BigText(var F: TFrame; CX, Y: LongInt; const S: string);
var
  T: TFrame;
  W, PX, PY, DX, DY: LongInt;
begin
  W := TextWidth(S);
  if W <= 0 then
    Exit;
  FrameInit(T, W + 1, 10);
  DrawText(T, 0, 0, S, True);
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
  Row: array[0..2] of string;
begin
  Card(F, 186, 100, Top, X, Y);
  CX := X + 93;
  Shown := Frame;
  if Shown > AlphabetCount then Shown := AlphabetCount;
  for I := 0 to 2 do
    Row[I] := '';
  for I := 0 to Shown - 1 do
    Row[I div 11] := Row[I div 11] + Upper[I];
  for I := 0 to 2 do
    BigText(F, CX, Y + 6 + I * 22, Row[I]);
  if Frame > AlphabetCount then
  begin
    Centered(F, CX, Y + 74, #$FB#$D2#$C9#$C6#$D4' "'#$F7#$C9#$DB#$CE#$C5#$D7#$C1'"');
    Centered(F, CX, Y + 86, #$D0#$C1#$CD''''#$D1#$D4#$A6' '#$F7#$C1#$D3#$C9#$CC#$D1' '#$FE#$C5#$C2#$C1#$CE#$C9#$CB#$C1'');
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
  { вишня пада╓ зверху й лиша╓ться на торт╕ }
  Fall := Frame * 3;
  if Fall > 21 then Fall := 21;
  CY := Y + 7 + Fall;
  Disc(F, CX, CY, 5, True);
  Disc(F, CX - 2, CY - 2, 1, False);
  for I := 1 to 6 do
    Dot(F, CX + I div 2, CY - 5 - I, True);
  if Years = 1 then
    Centered(F, CX, Y + 76, #$EE#$C1#$CD' '#$D2#$A6#$CB'. '#$E4#$D1#$CB#$D5#$A4#$CD#$CF'!')
  else
    Centered(F, CX, Y + 76, #$F2#$C1#$DA#$CF#$CD' '#$D2#$CF#$CB#$A6#$D7': ' + OsIntToStr(Years));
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
  Line = #$F3#$C1#$C4#$CF#$CB' '#$D7#$C9#$DB#$CE#$C5#$D7#$C9#$CA' '#$CB#$CF#$CC#$CF' '#$C8#$C1#$D4#$C9'';
var
  W, X: LongInt;
begin
  W := TextWidth(Line) + 10;
  X := FrameW(F) - W - 4;
  if X < 0 then X := 0;
  FillRect(F, X, Top + 2, X + W, Top + 15, PatWhite);
  FrameRect(F, X, Top + 2, X + W, Top + 15, True);
  DrawText(F, X + 5, Top + 4, Line, True);
end;

end.
