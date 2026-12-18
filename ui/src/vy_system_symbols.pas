{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Системн╕ п╕ктограми WSM: власн╕ одноб╕тов╕ знаки 32x32.
  Координати локальн╕, початок у верхньому л╕вому кут╕; фон прозорий.
  Малювання використову╓ лише TFrame ╕ ц╕лочислову геометр╕ю.
}
unit vy_system_symbols;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  SystemSymbolSize = 32;
  SystemSymbolCount = 14;

  SystemComputer = 0;
  SystemDisplay = 1;
  SystemSound = 2;
  SystemNetwork = 3;
  SystemPower = 4;
  SystemStorage = 5;
  SystemKeyboard = 6;
  SystemLanguage = 7;
  SystemSecurity = 8;
  SystemUpdates = 9;
  SystemClock = 10;
  SystemUsers = 11;
  SystemMouse = 12;
  SystemSettings = 13;

function SystemSymbolName(Symbol: LongInt): string;
function SystemSymbolInkCount(Symbol: LongInt): LongInt;
procedure DrawSystemSymbol(var F: TFrame; X, Y, Symbol: LongInt; Inverse: Boolean);

implementation

const
  SystemNames: array[0..SystemSymbolCount - 1] of string[31] = (
    #$F3#$C9#$D3#$D4#$C5#$CD#$C1'', #$E5#$CB#$D2#$C1#$CE'', #$FA#$D7#$D5#$CB'', #$ED#$C5#$D2#$C5#$D6#$C1'', #$F6#$C9#$D7#$CC#$C5#$CE#$CE#$D1'', #$F3#$C8#$CF#$D7#$C9#$DD#$C5'',
    #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'', #$ED#$CF#$D7#$C1'', #$E2#$C5#$DA#$D0#$C5#$CB#$C1'', #$EF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'', #$FE#$C1#$D3'', #$EB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$A6'', #$ED#$C9#$DB#$C1'',
    #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1''
  );

procedure Pixel(var F: TFrame; X, Y: LongInt; Inverse: Boolean); inline;
begin
  FrameSet(F, X, Y, not Inverse);
end;

procedure HLine(var F: TFrame; X1, X2, Y: LongInt; Inverse: Boolean);
var
  X: LongInt;
begin
  for X := X1 to X2 do
    Pixel(F, X, Y, Inverse);
end;

procedure VLine(var F: TFrame; X, Y1, Y2: LongInt; Inverse: Boolean);
var
  Y: LongInt;
begin
  for Y := Y1 to Y2 do
    Pixel(F, X, Y, Inverse);
end;

procedure Line(var F: TFrame; X1, Y1, X2, Y2: LongInt; Inverse: Boolean);
var
  DX, DY, SX, SY, Err, E2: LongInt;
begin
  DX := Abs(X2 - X1);
  if X1 < X2 then SX := 1 else SX := -1;
  DY := -Abs(Y2 - Y1);
  if Y1 < Y2 then SY := 1 else SY := -1;
  Err := DX + DY;
  while True do
  begin
    Pixel(F, X1, Y1, Inverse);
    if (X1 = X2) and (Y1 = Y2) then
      Break;
    E2 := 2 * Err;
    if E2 >= DY then
    begin
      Err := Err + DY;
      Inc(X1, SX);
    end;
    if E2 <= DX then
    begin
      Err := Err + DX;
      Inc(Y1, SY);
    end;
  end;
end;

procedure Rect(var F: TFrame; X1, Y1, X2, Y2: LongInt; Inverse: Boolean);
begin
  if (X2 < X1) or (Y2 < Y1) then
    Exit;
  HLine(F, X1, X2, Y1, Inverse);
  HLine(F, X1, X2, Y2, Inverse);
  VLine(F, X1, Y1, Y2, Inverse);
  VLine(F, X2, Y1, Y2, Inverse);
end;

procedure Circle(var F: TFrame; CX, CY, R: LongInt; Inverse: Boolean);
var
  DX, DY, Decision: LongInt;
begin
  if R < 0 then
    Exit;
  DX := R;
  DY := 0;
  Decision := 1 - R;
  while DX >= DY do
  begin
    Pixel(F, CX + DX, CY + DY, Inverse);
    Pixel(F, CX + DY, CY + DX, Inverse);
    Pixel(F, CX - DY, CY + DX, Inverse);
    Pixel(F, CX - DX, CY + DY, Inverse);
    Pixel(F, CX - DX, CY - DY, Inverse);
    Pixel(F, CX - DY, CY - DX, Inverse);
    Pixel(F, CX + DY, CY - DX, Inverse);
    Pixel(F, CX + DX, CY - DY, Inverse);
    Inc(DY);
    if Decision < 0 then
      Inc(Decision, 2 * DY + 1)
    else
    begin
      Dec(DX);
      Inc(Decision, 2 * (DY - DX) + 1);
    end;
  end;
end;

procedure DrawComputer(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  { Мон╕тор ╕ окремий системний блок. }
  Rect(F, X + 2, Y + 5, X + 21, Y + 21, Inverse);
  HLine(F, X + 5, X + 18, Y + 8, Inverse);
  Line(F, X + 6, Y + 16, X + 10, Y + 12, Inverse);
  Line(F, X + 10, Y + 12, X + 14, Y + 16, Inverse);
  Line(F, X + 14, Y + 16, X + 18, Y + 11, Inverse);
  VLine(F, X + 11, Y + 22, Y + 26, Inverse);
  HLine(F, X + 7, X + 16, Y + 27, Inverse);
  Rect(F, X + 24, Y + 7, X + 30, Y + 29, Inverse);
  HLine(F, X + 26, X + 28, Y + 12, Inverse);
  Circle(F, X + 27, Y + 24, 1, Inverse);
end;

procedure DrawDisplay(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Rect(F, X + 3, Y + 4, X + 28, Y + 22, Inverse);
  Rect(F, X + 6, Y + 7, X + 25, Y + 19, Inverse);
  HLine(F, X + 13, X + 18, Y + 24, Inverse);
  VLine(F, X + 15, Y + 22, Y + 26, Inverse);
  HLine(F, X + 10, X + 21, Y + 28, Inverse);
  { Сонце всередин╕ екрана познача╓ яскрав╕сть. }
  Circle(F, X + 16, Y + 13, 3, Inverse);
  VLine(F, X + 16, Y + 8, Y + 9, Inverse);
  VLine(F, X + 16, Y + 17, Y + 18, Inverse);
  HLine(F, X + 10, X + 11, Y + 13, Inverse);
  HLine(F, X + 21, X + 22, Y + 13, Inverse);
end;

procedure DrawSound(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Rect(F, X + 3, Y + 12, X + 9, Y + 21, Inverse);
  Line(F, X + 9, Y + 12, X + 19, Y + 5, Inverse);
  Line(F, X + 9, Y + 21, X + 19, Y + 28, Inverse);
  VLine(F, X + 19, Y + 5, Y + 28, Inverse);
  Line(F, X + 23, Y + 10, X + 26, Y + 13, Inverse);
  Line(F, X + 26, Y + 13, X + 27, Y + 16, Inverse);
  Line(F, X + 27, Y + 16, X + 26, Y + 19, Inverse);
  Line(F, X + 26, Y + 19, X + 23, Y + 22, Inverse);
  Line(F, X + 26, Y + 5, X + 29, Y + 10, Inverse);
  Line(F, X + 29, Y + 10, X + 30, Y + 16, Inverse);
  Line(F, X + 30, Y + 16, X + 29, Y + 22, Inverse);
  Line(F, X + 29, Y + 22, X + 26, Y + 27, Inverse);
end;

procedure DrawNetwork(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Line(F, X + 16, Y + 8, X + 7, Y + 22, Inverse);
  Line(F, X + 16, Y + 8, X + 25, Y + 22, Inverse);
  Line(F, X + 7, Y + 22, X + 25, Y + 22, Inverse);
  Circle(F, X + 16, Y + 6, 4, Inverse);
  Circle(F, X + 7, Y + 25, 4, Inverse);
  Circle(F, X + 25, Y + 25, 4, Inverse);
  Circle(F, X + 16, Y + 17, 2, Inverse);
end;

procedure DrawPower(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Rect(F, X + 3, Y + 7, X + 27, Y + 25, Inverse);
  Rect(F, X + 27, Y + 13, X + 30, Y + 19, Inverse);
  HLine(F, X + 7, X + 11, Y + 11, Inverse);
  VLine(F, X + 7, Y + 11, Y + 21, Inverse);
  HLine(F, X + 7, X + 11, Y + 21, Inverse);
  Line(F, X + 19, Y + 8, X + 14, Y + 17, Inverse);
  Line(F, X + 14, Y + 17, X + 19, Y + 17, Inverse);
  Line(F, X + 19, Y + 17, X + 15, Y + 24, Inverse);
  Line(F, X + 15, Y + 24, X + 24, Y + 13, Inverse);
  Line(F, X + 24, Y + 13, X + 19, Y + 13, Inverse);
  Line(F, X + 19, Y + 13, X + 21, Y + 8, Inverse);
end;

procedure DrawStorage(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Rect(F, X + 4, Y + 5, X + 28, Y + 27, Inverse);
  HLine(F, X + 5, X + 27, Y + 10, Inverse);
  Circle(F, X + 12, Y + 18, 5, Inverse);
  Circle(F, X + 12, Y + 18, 1, Inverse);
  Rect(F, X + 21, Y + 16, X + 25, Y + 20, Inverse);
  HLine(F, X + 21, X + 25, Y + 23, Inverse);
end;

procedure DrawKeyboard(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
var
  Row, Col, KX, KY: LongInt;
begin
  Rect(F, X + 2, Y + 8, X + 29, Y + 24, Inverse);
  for Row := 0 to 2 do
    for Col := 0 to 4 do
    begin
      KX := X + 4 + Col * 5;
      KY := Y + 11 + Row * 4;
      Rect(F, KX, KY, KX + 2, KY + 1, Inverse);
    end;
  HLine(F, X + 9, X + 23, Y + 22, Inverse);
end;

procedure DrawMouse(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  { Симетричний корпус, центральний шов ╕ колесо прокручування. }
  Line(F, X + 16, Y + 3, X + 22, Y + 6, Inverse);
  Line(F, X + 22, Y + 6, X + 25, Y + 12, Inverse);
  Line(F, X + 25, Y + 12, X + 25, Y + 22, Inverse);
  Line(F, X + 25, Y + 22, X + 21, Y + 28, Inverse);
  Line(F, X + 21, Y + 28, X + 11, Y + 28, Inverse);
  Line(F, X + 11, Y + 28, X + 7, Y + 22, Inverse);
  Line(F, X + 7, Y + 22, X + 7, Y + 12, Inverse);
  Line(F, X + 7, Y + 12, X + 10, Y + 6, Inverse);
  Line(F, X + 10, Y + 6, X + 16, Y + 3, Inverse);
  VLine(F, X + 16, Y + 4, Y + 13, Inverse);
  HLine(F, X + 8, X + 24, Y + 13, Inverse);
  VLine(F, X + 16, Y + 7, Y + 10, Inverse);
end;

procedure DrawLanguage(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  { Глобус ╕з мерид╕анами й паралелями - без прив'язки до латинсько╖ л╕тери. }
  Circle(F, X + 16, Y + 16, 12, Inverse);
  VLine(F, X + 16, Y + 4, Y + 28, Inverse);
  HLine(F, X + 5, X + 27, Y + 16, Inverse);
  Line(F, X + 10, Y + 6, X + 7, Y + 11, Inverse);
  Line(F, X + 7, Y + 11, X + 6, Y + 16, Inverse);
  Line(F, X + 6, Y + 16, X + 7, Y + 21, Inverse);
  Line(F, X + 7, Y + 21, X + 10, Y + 26, Inverse);
  Line(F, X + 22, Y + 6, X + 25, Y + 11, Inverse);
  Line(F, X + 25, Y + 11, X + 26, Y + 16, Inverse);
  Line(F, X + 26, Y + 16, X + 25, Y + 21, Inverse);
  Line(F, X + 25, Y + 21, X + 22, Y + 26, Inverse);
  HLine(F, X + 8, X + 24, Y + 10, Inverse);
  HLine(F, X + 8, X + 24, Y + 22, Inverse);
end;

procedure DrawSecurity(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Line(F, X + 16, Y + 3, X + 27, Y + 7, Inverse);
  Line(F, X + 27, Y + 7, X + 26, Y + 18, Inverse);
  Line(F, X + 26, Y + 18, X + 22, Y + 25, Inverse);
  Line(F, X + 22, Y + 25, X + 16, Y + 29, Inverse);
  Line(F, X + 16, Y + 29, X + 10, Y + 25, Inverse);
  Line(F, X + 10, Y + 25, X + 6, Y + 18, Inverse);
  Line(F, X + 6, Y + 18, X + 5, Y + 7, Inverse);
  Line(F, X + 5, Y + 7, X + 16, Y + 3, Inverse);
  Line(F, X + 10, Y + 16, X + 14, Y + 20, Inverse);
  Line(F, X + 14, Y + 20, X + 22, Y + 11, Inverse);
end;

procedure DrawUpdates(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  { Дв╕ зустр╕чн╕ стр╕лки утворюють цикл оновлення. }
  Line(F, X + 7, Y + 11, X + 12, Y + 6, Inverse);
  Line(F, X + 12, Y + 6, X + 21, Y + 6, Inverse);
  Line(F, X + 21, Y + 6, X + 26, Y + 11, Inverse);
  Line(F, X + 26, Y + 11, X + 26, Y + 16, Inverse);
  Line(F, X + 22, Y + 12, X + 26, Y + 16, Inverse);
  Line(F, X + 26, Y + 16, X + 30, Y + 12, Inverse);

  Line(F, X + 25, Y + 21, X + 20, Y + 26, Inverse);
  Line(F, X + 20, Y + 26, X + 11, Y + 26, Inverse);
  Line(F, X + 11, Y + 26, X + 6, Y + 21, Inverse);
  Line(F, X + 6, Y + 21, X + 6, Y + 16, Inverse);
  Line(F, X + 2, Y + 20, X + 6, Y + 16, Inverse);
  Line(F, X + 6, Y + 16, X + 10, Y + 20, Inverse);
end;

procedure DrawClock(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Circle(F, X + 16, Y + 16, 12, Inverse);
  VLine(F, X + 16, Y + 8, Y + 16, Inverse);
  Line(F, X + 16, Y + 16, X + 23, Y + 19, Inverse);
  Circle(F, X + 16, Y + 16, 1, Inverse);
end;

procedure DrawUsers(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  Circle(F, X + 11, Y + 9, 4, Inverse);
  Circle(F, X + 22, Y + 10, 3, Inverse);
  { Плеч╕ двох людей з'╓днан╕ в одну компактну композиц╕ю. }
  Line(F, X + 3, Y + 27, X + 4, Y + 23, Inverse);
  Line(F, X + 4, Y + 23, X + 8, Y + 19, Inverse);
  Line(F, X + 8, Y + 19, X + 14, Y + 19, Inverse);
  Line(F, X + 14, Y + 19, X + 18, Y + 23, Inverse);
  Line(F, X + 18, Y + 23, X + 19, Y + 27, Inverse);
  HLine(F, X + 3, X + 19, Y + 27, Inverse);
  Line(F, X + 17, Y + 19, X + 25, Y + 19, Inverse);
  Line(F, X + 25, Y + 19, X + 29, Y + 23, Inverse);
  Line(F, X + 29, Y + 23, X + 30, Y + 27, Inverse);
  HLine(F, X + 19, X + 30, Y + 27, Inverse);
end;

procedure DrawSettings(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  { Шестерня: зовн╕шн╕й в╕нець, в╕с╕м зубц╕в ╕ в╕дкрита центральна маточина. }
  Circle(F, X + 16, Y + 16, 10, Inverse);
  Circle(F, X + 16, Y + 16, 5, Inverse);
  VLine(F, X + 15, Y + 2, Y + 7, Inverse);
  VLine(F, X + 16, Y + 2, Y + 7, Inverse);
  VLine(F, X + 15, Y + 25, Y + 30, Inverse);
  VLine(F, X + 16, Y + 25, Y + 30, Inverse);
  HLine(F, X + 2, X + 7, Y + 15, Inverse);
  HLine(F, X + 2, X + 7, Y + 16, Inverse);
  HLine(F, X + 25, X + 30, Y + 15, Inverse);
  HLine(F, X + 25, X + 30, Y + 16, Inverse);
  Line(F, X + 5, Y + 5, X + 9, Y + 9, Inverse);
  Line(F, X + 6, Y + 5, X + 10, Y + 9, Inverse);
  Line(F, X + 22, Y + 22, X + 26, Y + 26, Inverse);
  Line(F, X + 21, Y + 22, X + 25, Y + 26, Inverse);
  Line(F, X + 26, Y + 5, X + 22, Y + 9, Inverse);
  Line(F, X + 25, Y + 5, X + 21, Y + 9, Inverse);
  Line(F, X + 9, Y + 22, X + 5, Y + 26, Inverse);
  Line(F, X + 10, Y + 22, X + 6, Y + 26, Inverse);
end;

function SystemSymbolName(Symbol: LongInt): string;
begin
  if (Symbol < 0) or (Symbol >= SystemSymbolCount) then
    Exit('');
  Result := SystemNames[Symbol];
end;

procedure DrawSystemSymbol(var F: TFrame; X, Y, Symbol: LongInt; Inverse: Boolean);
begin
  if (Symbol < 0) or (Symbol >= SystemSymbolCount) then
    Exit;
  case Symbol of
    SystemComputer: DrawComputer(F, X, Y, Inverse);
    SystemDisplay: DrawDisplay(F, X, Y, Inverse);
    SystemSound: DrawSound(F, X, Y, Inverse);
    SystemNetwork: DrawNetwork(F, X, Y, Inverse);
    SystemPower: DrawPower(F, X, Y, Inverse);
    SystemStorage: DrawStorage(F, X, Y, Inverse);
    SystemKeyboard: DrawKeyboard(F, X, Y, Inverse);
    SystemLanguage: DrawLanguage(F, X, Y, Inverse);
    SystemSecurity: DrawSecurity(F, X, Y, Inverse);
    SystemUpdates: DrawUpdates(F, X, Y, Inverse);
    SystemClock: DrawClock(F, X, Y, Inverse);
    SystemUsers: DrawUsers(F, X, Y, Inverse);
    SystemMouse: DrawMouse(F, X, Y, Inverse);
    SystemSettings: DrawSettings(F, X, Y, Inverse);
  end;
end;

function SystemSymbolInkCount(Symbol: LongInt): LongInt;
var
  F: TFrame;
  PX, PY: LongInt;
begin
  Result := 0;
  if (Symbol < 0) or (Symbol >= SystemSymbolCount) then
    Exit;
  FrameInit(F, SystemSymbolSize, SystemSymbolSize);
  DrawSystemSymbol(F, 0, 0, Symbol, False);
  for PY := 0 to SystemSymbolSize - 1 do
    for PX := 0 to SystemSymbolSize - 1 do
      if FrameGet(F, PX, PY) then
        Inc(Result);
end;

end.
