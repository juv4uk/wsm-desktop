{ SPDX-License-Identifier: LicenseRef-Volnist }
program vy_settings_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_settings, vy_screen, vy_events, vy_clock, vy_galaxy, vy_icons;

var
  Checks: LongInt;

procedure Check(Condition: Boolean; const Description: string);
begin
  Inc(Checks);
  if not Condition then
  begin
    WriteLn(StdErr, 'FAIL: ', Description);
    Halt(1);
  end;
end;

procedure FillPrefs(out P: TPrefs);
var
  I: LongInt;
begin
  P.Screen.Canvas := 2;
  P.Screen.ScaleSel := 1;
  P.KeyDelay := 3;
  P.KeyRate := 1;
  P.MouseDouble := 2;
  P.MouseSpeed := 1;
  P.ClockFmt := 1;
  P.DeskBg := 0;
  P.DeskNeg := 0;
  P.Seed := 123456;
  for I := 0 to IconCount - 1 do
  begin
    P.IconX[I] := -1;
    P.IconY[I] := -1;
  end;
end;

function SamePrefs(const A, B: TPrefs): Boolean;
var
  I: LongInt;
begin
  Result :=
    (A.Screen.Canvas = B.Screen.Canvas) and
    (A.Screen.ScaleSel = B.Screen.ScaleSel) and
    (A.KeyDelay = B.KeyDelay) and
    (A.KeyRate = B.KeyRate) and
    (A.MouseDouble = B.MouseDouble) and
    (A.MouseSpeed = B.MouseSpeed) and
    (A.ClockFmt = B.ClockFmt) and
    (A.DeskBg = B.DeskBg) and
    (A.DeskNeg = B.DeskNeg) and
    (A.Seed = B.Seed);
  if not Result then
    Exit;
  for I := 0 to IconCount - 1 do
    if (A.IconX[I] <> B.IconX[I]) or (A.IconY[I] <> B.IconY[I]) then
      Exit(False);
end;

function BoundarySettings: string;
begin
  Result :=
    '# Граничні значення' + LineEnding +
    'version=1' + LineEnding +
    'screen.canvas=0' + LineEnding +
    'screen.scale=4' + LineEnding +
    'keyboard.delay=3' + LineEnding +
    'keyboard.rate=2' + LineEnding +
    'mouse.double=3' + LineEnding +
    'mouse.speed=3' + LineEnding +
    'clock.format=2' + LineEnding +
    'desk.background=1' + LineEnding +
    'desk.negative=1' + LineEnding +
    'seed.value=2147483647' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=100000' + LineEnding +
    'icon.' + IntToStr(IconCount - 1) + '.x=100000' + LineEnding +
    'icon.' + IntToStr(IconCount - 1) + '.y=0' + LineEnding;
end;

procedure CheckRejected(const CaseName, InputText: string);
var
  Before, Actual: TPrefs;
  ErrorText: string;
begin
  FillPrefs(Before);
  Actual := Before;
  ErrorText := SettingsParse(InputText, Actual);
  Check(ErrorText <> '', CaseName + ': хибний ввід має бути відхилено');
  Check(SamePrefs(Actual, Before),
    CaseName + ': помилка не повинна частково змінювати налаштування');
end;

function MinimumSettings: string;
begin
  Result :=
    'version=1' + LineEnding +
    'screen.canvas=0' + LineEnding +
    'screen.scale=0' + LineEnding +
    'keyboard.delay=0' + LineEnding +
    'keyboard.rate=0' + LineEnding +
    'mouse.double=0' + LineEnding +
    'mouse.speed=0' + LineEnding +
    'clock.format=0' + LineEnding +
    'desk.background=0' + LineEnding +
    'desk.negative=0' + LineEnding +
    'seed.value=0' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=0' + LineEnding +
    'icon.' + IntToStr(IconCount - 1) + '.x=0' + LineEnding +
    'icon.' + IntToStr(IconCount - 1) + '.y=0' + LineEnding;
end;

procedure TestValidBoundaries;
var
  P, Expected: TPrefs;
  ErrorText: string;
begin
  FillPrefs(P);
  FillPrefs(Expected);
  ErrorText := SettingsParse(BoundarySettings, P);
  Check(ErrorText = '', 'усі допустимі граничні значення приймаються');

  Expected.Screen.Canvas := 0;
  Expected.Screen.ScaleSel := 4;
  Expected.KeyDelay := RepDelayCount - 1;
  Expected.KeyRate := RepRateCount - 1;
  Expected.MouseDouble := DblCount - 1;
  Expected.MouseSpeed := PtrCount - 1;
  Expected.ClockFmt := ClockFmtCount - 1;
  Expected.DeskBg := BgModeCount - 1;
  Expected.DeskNeg := 1;
  Expected.Seed := 2147483647;
  Expected.IconX[0] := 0;
  Expected.IconY[0] := 100000;
  Expected.IconX[IconCount - 1] := 100000;
  Expected.IconY[IconCount - 1] := 0;
  Check(SamePrefs(P, Expected), 'межі записано в правильні поля');

  Check(SettingsParse('# лише коментар' + LineEnding +
    'future.setting=значення' + LineEnding, P) = '',
    'коментарі й невідомі ключі ігноруються');
  Check(SamePrefs(P, Expected), 'невідомі ключі не змінюють відомі поля');
end;

procedure TestLowerBounds;
var
  P, Expected: TPrefs;
  ErrorText: string;
begin
  FillPrefs(P);
  FillPrefs(Expected);
  ErrorText := SettingsParse(MinimumSettings, P);
  Check(ErrorText = '', 'усі нульові нижні межі приймаються');
  Expected.Screen.Canvas := 0;
  Expected.Screen.ScaleSel := 0;
  Expected.KeyDelay := 0;
  Expected.KeyRate := 0;
  Expected.MouseDouble := 0;
  Expected.MouseSpeed := 0;
  Expected.ClockFmt := 0;
  Expected.DeskBg := 0;
  Expected.DeskNeg := 0;
  Expected.Seed := 0;
  Expected.IconX[0] := 0;
  Expected.IconY[0] := 0;
  Expected.IconX[IconCount - 1] := 0;
  Expected.IconY[IconCount - 1] := 0;
  Check(SamePrefs(P, Expected), 'нижні межі записано в правильні поля');
end;

procedure TestPreservationAndRoundTrip;
var
  Original, Parsed, RoundTrip: TPrefs;
  ErrorText, Serialized: string;
begin
  FillPrefs(Original);
  Parsed := Original;
  ErrorText := SettingsParse('', Parsed);
  Check(ErrorText = '', 'порожній документ допустимий');
  Check(SamePrefs(Parsed, Original), 'порожній документ зберігає попередній стан');

  ErrorText := SettingsParse('future.option=42' + LineEnding, Parsed);
  Check(ErrorText = '', 'невідомий параметр допустимий для сумісності');
  Check(SamePrefs(Parsed, Original), 'невідомий параметр не змінює стан');

  ErrorText := SettingsParse(BoundarySettings, Parsed);
  Check(ErrorText = '', 'документ із граничними значеннями розбирається');
  Serialized := SettingsSerialize(Parsed);
  FillPrefs(RoundTrip);
  ErrorText := SettingsParse(Serialized, RoundTrip);
  Check(ErrorText = '', 'серіалізований документ розбирається повторно');
  Check(SamePrefs(RoundTrip, Parsed), 'серіалізація й розбір зберігають усі поля');
end;

procedure TestMalformedInputs;
begin
  CheckRejected('обірваний рядок без знака рівності', 'screen.canvas');
  CheckRejected('порожній ключ', '=1');
  CheckRejected('порожнє числове значення', 'screen.canvas=');
  CheckRejected('нечислове значення', 'screen.canvas=abc');
  CheckRejected('зайвий символ у числі', 'screen.canvas=1x');
  CheckRejected('негативне полотно', 'screen.canvas=-1');
  CheckRejected('полотно за верхньою межею', 'screen.canvas=3');
  CheckRejected('масштаб нижче межі', 'screen.scale=-1');
  CheckRejected('масштаб вище межі', 'screen.scale=5');
  CheckRejected('затримка клавіатури вище межі', 'keyboard.delay=4');
  CheckRejected('швидкість клавіатури вище межі', 'keyboard.rate=3');
  CheckRejected('подвійне натискання вище межі', 'mouse.double=4');
  CheckRejected('швидкість миші вище межі', 'mouse.speed=4');
  CheckRejected('формат годинника вище межі', 'clock.format=3');
  CheckRejected('режим тла вище межі', 'desk.background=2');
  CheckRejected('логічне значення поза межами', 'desk.negative=2');
  CheckRejected('від’ємне зерно', 'seed.value=-1');
  CheckRejected('переповнення зерна', 'seed.value=2147483648');
  CheckRejected('версія нижче підтримуваної', 'version=0');
  CheckRejected('версія вище підтримуваної', 'version=2');
  CheckRejected('нечислова версія', 'version=abc');
  CheckRejected('переповнення номера іконки',
    'icon.999999999999999999.x=0');
  CheckRejected('індекс за межами набору іконок',
    'icon.' + IntToStr(IconCount) + '.x=0');
  CheckRejected('координата іконки нижче межі', 'icon.0.x=-1');
  CheckRejected('координата іконки вище межі', 'icon.0.y=100001');
  CheckRejected('обірваний ключ іконки', 'icon.0.x');

  CheckRejected('помилка після коректного рядка',
    'screen.canvas=0' + LineEnding + 'keyboard.rate=99');
  CheckRejected('обірваний останній рядок',
    'screen.canvas=1' + LineEnding + 'not-an-assignment');
  CheckRejected('обірване значення після коректного рядка',
    'screen.canvas=1' + LineEnding + 'keyboard.rate=');
end;

begin
  Checks := 0;
  TestValidBoundaries;
  TestLowerBounds;
  TestPreservationAndRoundTrip;
  TestMalformedInputs;
  WriteLn('УСПІХ: межі, хибний ввід, атомарна відмова й повторний розбір (',
    Checks, ' checks)');
end.
