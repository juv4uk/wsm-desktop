{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Малює іконки 32x32 столу "Вишні" (ADR 0024) і пише ui/src/vy_icons_data.inc.
  Канонічний генератор FPC: byte-exact побудова семи затверджених іконок,
  --check, frozen golden та PNG preview. Без LCL.
  Власний малюнок: прості форми (прямокутники, лінії, коло).
  '#' чорний піксель, '.' білий, ' ' прозорий.
  Два набори: плоский (IconArt) і змішаний (IconArtDither): дизеринг лише для
  об'ємних форм (шестерня, зерно, ягоди); пласкі піктограми зберігають
  початкові пікселі.
  Запуск: wsm-gen-icons [--selftest] [--check] [--png ШЛЯХ] [--inc=ШЛЯХ] }

program wsm_gen_icons;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

{$B-}                      { коротке замикання: render() спирається на порядок }
{$linklib m}

uses
  SysUtils, Classes, cwstring;

const
  N = 32;
  IconCount = 7;
  PreviewScale = 4;
  PreviewBackground = 200;
  { pi/180 одним double - рівно те, що рахує math.radians() у CPython:
    deg * (pi / 180.0). Типова константа (не безтипна) обов'язкова: безтипну
    FPC тримає в Extended, і результат розійшовся б з Python на 1 ULP, а це
    зсуває округлення циферблата на цілу клітинку. }
  DegToRad: Double = 0.017453292519943295;
  { Шлях за замовчуванням - від кореня репозиторію, як у раннерах. }
  DefaultInc = 'ui/src/vy_icons_data.inc';
  { Provenance заголовка відповідає канонічному FPC-генератору. }
  HeaderLine =
    '{ Створено tools/pascal/wsm_gen_icons.pas, не правити вручну. ''#'' чорний, ''.'' білий, '' '' прозорий. }';

{$I wsm_gen_icons_golden.inc}

type
  TGrid = array[0..N - 1, 0..N - 1] of Boolean;
  TRows = array[0..N - 1] of AnsiString;
  TTarget = (tgInk, tgHole);

  { Куляста заливка: (cx, cy, r). }
  TBlob = record
    Cx, Cy, R: Double;
  end;
  TBlobArray = array of TBlob;

  TIcon = record
    Name: AnsiString;
    Rows: TRows;
  end;
  TIconSet = array[0..IconCount - 1] of TIcon;

{ --- libm напряму -----------------------------------------------------------
  Python кличе sin/cos/atan2/hypot/sqrt з libm. FPC власні sin/cos можуть
  рахуватися інакше (x87 fsin/fcos), а збіг тут потрібен біт-у-біт: кілька
  пікселів шестерні лежать на межі sin(8*th) > 0. Тому беремо ту саму libm. }

function LmSin(const X: Double): Double; cdecl; external 'm' name 'sin';
function LmCos(const X: Double): Double; cdecl; external 'm' name 'cos';
function LmAtan2(const Y, X: Double): Double; cdecl; external 'm' name 'atan2';
function LmHypot(const X, Y: Double): Double; cdecl; external 'm' name 'hypot';
function LmSqrt(const X: Double): Double; cdecl; external 'm' name 'sqrt';

{ Округлення як у Python: до найближчого, половина - до парного. }
function PyRound(const X: Double): LongInt;
var
  Whole: Int64;
  Frac: Double;
begin
  Whole := Trunc(X);
  Frac := X - Whole;
  if Frac > 0.5 then
    Inc(Whole)
  else if Frac < -0.5 then
    Dec(Whole)
  else if (Frac = 0.5) or (Frac = -0.5) then
  begin
    if Odd(Whole) then
    begin
      if Frac > 0 then
        Inc(Whole)
      else
        Dec(Whole);
    end;
  end;
  PyRound := LongInt(Whole);
end;

{ Байєрівська матриця 8x8, як у gen_icons.py. }
const
  B8: array[0..7, 0..7] of LongInt = (
    (0, 32, 8, 40, 2, 34, 10, 42),
    (48, 16, 56, 24, 50, 18, 58, 26),
    (12, 44, 4, 36, 14, 46, 6, 38),
    (60, 28, 52, 20, 62, 30, 54, 22),
    (3, 35, 11, 43, 1, 33, 9, 41),
    (51, 19, 59, 27, 49, 17, 57, 25),
    (15, 47, 7, 39, 13, 45, 5, 37),
    (63, 31, 55, 23, 61, 29, 53, 21));

function Bayer(const X, Y: LongInt): Double;
begin
  Bayer := (B8[Y mod 8][X mod 8] + 0.5) / 64.0;
end;

type
  { Полотно: заливка форми, чорні деталі всередині, білі деталі всередині.
    Запис, а не клас: у чистому режимі fpc класів немає. }
  TCanvas = record
    Fill: TGrid;
    Ink: TGrid;
    Hole: TGrid;
  end;

procedure CanvasRect(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      C.Fill[Y][X] := True;
end;

procedure CanvasDisk(var C: TCanvas; const Cx, Cy, R: Double);
var
  X, Y: LongInt;
begin
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
      if Sqr(X - Cx) + Sqr(Y - Cy) <= R * R then
        C.Fill[Y][X] := True;
end;

procedure CanvasInkRect(var C: TCanvas; const X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      C.Ink[Y][X] := True;
end;

procedure CanvasLine(var C: TCanvas; const X0, Y0, X1, Y1: LongInt;
  const Target: TTarget);
var
  I, Steps, X, Y: LongInt;
begin
  Steps := Abs(X1 - X0);
  if Abs(Y1 - Y0) > Steps then
    Steps := Abs(Y1 - Y0);
  if Steps < 1 then
    Steps := 1;
  for I := 0 to Steps do
  begin
    X := PyRound(X0 + Double((X1 - X0) * I) / Steps);
    Y := PyRound(Y0 + Double((Y1 - Y0) * I) / Steps);
    if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) then
      case Target of
        tgInk: C.Ink[Y][X] := True;
        tgHole: C.Hole[Y][X] := True;
      end;
  end;
end;

procedure CanvasHLine(var C: TCanvas; const X0, X1, Y: LongInt);
begin
  CanvasLine(C, X0, Y, X1, Y, tgInk);
end;

procedure CanvasVLine(var C: TCanvas; const X, Y0, Y1: LongInt);
begin
  CanvasLine(C, X, Y0, X, Y1, tgInk);
end;

procedure CanvasBox(var C: TCanvas; const X0, Y0, X1, Y1: LongInt;
  const Target: TTarget);
begin
  CanvasLine(C, X0, Y0, X1, Y0, Target);
  CanvasLine(C, X0, Y1, X1, Y1, Target);
  CanvasLine(C, X0, Y0, X0, Y1, Target);
  CanvasLine(C, X1, Y0, X1, Y1, Target);
end;

function CanvasRender(const C: TCanvas): TRows;
const
  Dx: array[0..3] of LongInt = (1, -1, 0, 0);
  Dy: array[0..3] of LongInt = (0, 0, 1, -1);
var
  X, Y, K, Nx, Ny: LongInt;
  Row: AnsiString;
  Rows: TRows;
  Edge: Boolean;
begin
  for Y := 0 to N - 1 do
  begin
    Row := '';
    for X := 0 to N - 1 do
    begin
      if not C.Fill[Y][X] then
      begin
        { деталі поза формою (паросток, зірки) }
        if C.Ink[Y][X] then
          Row := Row + '#'
        else
          Row := Row + ' ';
        Continue;
      end;
      Edge := False;
      for K := 0 to 3 do
      begin
        Nx := X + Dx[K];
        Ny := Y + Dy[K];
        if (Nx < 0) or (Nx >= N) or (Ny < 0) or (Ny >= N)
          or (not C.Fill[Ny][Nx]) then
          Edge := True;
      end;
      if C.Hole[Y][X] then
        Row := Row + '.'
      else if Edge or C.Ink[Y][X] then
        Row := Row + '#'
      else
        Row := Row + '.';
    end;
    Rows[Y] := Row;
  end;
  CanvasRender := Rows;
end;

{ --- малюнки --------------------------------------------------------------- }

function DrawCommander: TCanvas;
var
  C: TCanvas;
  X, Y, I: LongInt;
begin
  FillChar(C, SizeOf(C), 0);
  CanvasRect(C, 2, 4, 29, 27);                       { вікно }
  CanvasInkRect(C, 3, 5, 28, 8);                     { смуга заголовка }
  X := 5;
  while X <= 26 do
  begin
    C.Hole[6][X] := True;                     { крапки на смузі }
    Inc(X, 3);
  end;
  CanvasVLine(C, 15, 9, 26);                         { поділ між панелями }
  CanvasVLine(C, 16, 9, 26);
  I := 0;
  Y := 11;
  while Y <= 24 do
  begin
    CanvasHLine(C, 5, 12 - (I mod 2) * 3, Y);        { рядки лівої панелі }
    CanvasHLine(C, 19, 27 - (I mod 3) * 2, Y);       { рядки правої }
    Inc(I);
    Inc(Y, 3);
  end;
  CanvasInkRect(C, 4, 11, 6, 13);                    { курсор-рядок лівої панелі }
  DrawCommander := C;
end;

function DrawSettings: TCanvas;
var
  C: TCanvas;
  X, Y: LongInt;
  Dx, Dy, R, Th, Radius: Double;
begin
  FillChar(C, SizeOf(C), 0);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      Dx := X - 15.5;
      Dy := Y - 15.5;
      R := LmHypot(Dx, Dy);
      Th := LmAtan2(Dy, Dx);
      if LmSin(8 * Th) > 0 then
        Radius := 10.5 + 3.0
      else
        Radius := 10.5;
      if R <= Radius then
        C.Fill[Y][X] := True;
      if R <= 4.2 then
        C.Fill[Y][X] := False;                { отвір }
    end;
  DrawSettings := C;
end;

function DrawTaskMgr: TCanvas;
var
  C: TCanvas;
  X, I: LongInt;
  Heights: array[0..5] of LongInt = (6, 11, 8, 14, 10, 16);
begin
  FillChar(C, SizeOf(C), 0);
  CanvasRect(C, 2, 3, 29, 28);
  CanvasInkRect(C, 3, 4, 28, 7);
  CanvasHLine(C, 5, 26, 25);                         { основа графіка }
  for I := 0 to 5 do
  begin
    X := 5 + I * 4;
    CanvasInkRect(C, X, 24 - Heights[I], X + 2, 24);
  end;
  X := 5;
  while X <= 26 do
  begin
    C.Hole[5][X] := True;
    Inc(X, 2);
  end;
  DrawTaskMgr := C;
end;

function DrawSeed: TCanvas;
var
  C: TCanvas;
  X, Y: LongInt;
  Dx, Dy, A, Ca, Sa, U, V: Double;
  Star: array[0..3, 0..1] of LongInt = ((4, 5), (27, 8), (27, 28), (4, 27));
begin
  FillChar(C, SizeOf(C), 0);
  { Python: math.radians(-20) == -20 * (pi / 180) }
  A := -20.0 * DegToRad;
  Ca := LmCos(A);
  Sa := LmSin(A);
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
    begin
      Dx := X - 15.5;
      Dy := Y - 20.0;
      U := Dx * Ca + Dy * Sa;                 { вздовж зерна }
      V := -Dx * Sa + Dy * Ca;
      if Sqr(U / 11.0) + Sqr(V / 6.2) <= 1.0 then
        C.Fill[Y][X] := True;
    end;
  CanvasLine(C, 8, 22, 23, 17, tgInk);                      { борозенка зерна }
  CanvasLine(C, 15, 17, 15, 7, tgInk);                      { паросток }
  CanvasLine(C, 15, 7, 11, 5, tgInk);
  CanvasLine(C, 15, 7, 19, 5, tgInk);
  CanvasLine(C, 11, 5, 11, 7, tgInk);
  CanvasLine(C, 19, 5, 19, 7, tgInk);
  for Y := 0 to 3 do
  begin
    X := Star[Y][0];
    CanvasLine(C, X - 1, Star[Y][1], X + 1, Star[Y][1], tgInk);
    CanvasLine(C, X, Star[Y][1] - 1, X, Star[Y][1] + 1, tgInk);   { зірочки }
  end;
  DrawSeed := C;
end;

function DrawCherry: TCanvas;
var
  C: TCanvas;
  X, Y: LongInt;
  Berries: array[0..1, 0..2] of Double = (
    (10.0, 20.0, 6.6),
    (21.0, 23.0, 6.0));
  Cx, Cy, R: Double;
  B: LongInt;
begin
  FillChar(C, SizeOf(C), 0);
  { ягоди - більші за перший варіант, щоб контур давав достатньо "чорнила" }
  for B := 0 to 1 do
  begin
    Cx := Berries[B][0];
    Cy := Berries[B][1];
    R := Berries[B][2];
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
        if Sqr(X - Cx) + Sqr(Y - Cy) <= R * R then
          C.Fill[Y][X] := True;
  end;
  { стебла до спільної точки }
  CanvasLine(C, 10, 13, 16, 6, tgInk);
  CanvasLine(C, 21, 17, 16, 6, tgInk);
  CanvasLine(C, 16, 6, 16, 3, tgInk);
  { листок - двома дугами, щоб контур був щільніший }
  CanvasLine(C, 16, 7, 20, 4, tgInk);
  CanvasLine(C, 20, 4, 25, 6, tgInk);
  CanvasLine(C, 25, 6, 26, 10, tgInk);
  CanvasLine(C, 26, 10, 22, 11, tgInk);
  CanvasLine(C, 22, 11, 17, 9, tgInk);
  CanvasLine(C, 17, 9, 16, 7, tgInk);
  CanvasLine(C, 18, 7, 22, 8, tgInk);
  DrawCherry := C;
end;

function DrawDash: TCanvas;
var
  C: TCanvas;
  I, X, Y: LongInt;
  A: Double;
  Cx, Cy, R: Double;
begin
  FillChar(C, SizeOf(C), 0);
  CanvasRect(C, 2, 3, 29, 28);                       { вікно щитка }
  CanvasInkRect(C, 3, 4, 28, 7);
  X := 5;
  while X <= 26 do
  begin
    C.Hole[5][X] := True;
    Inc(X, 2);
  end;
  Cx := 15.5;
  Cy := 24.0;
  R := 12.0;                                  { циферблат: верхнє півколо }
  I := 0;
  while I <= 180 do
  begin
    A := (180 - I) * DegToRad;
    X := PyRound(Cx + R * LmCos(A));
    Y := PyRound(Cy - R * LmSin(A));
    if (X >= 0) and (X < N) and (Y >= 0) and (Y < N) and (Y >= 9) then
      C.Ink[Y][X] := True;
    Inc(I, 6);
  end;
  I := 0;
  while I <= 180 do                           { поділки }
  begin
    A := (180 - I) * DegToRad;
    CanvasLine(C, PyRound(Cx + (R - 3) * LmCos(A)), PyRound(Cy - (R - 3) * LmSin(A)),
      PyRound(Cx + R * LmCos(A)), PyRound(Cy - R * LmSin(A)), tgInk);
    Inc(I, 45);
  end;
  CanvasLine(C, 15, 24, 21, 14, tgInk);                     { стрілка }
  CanvasInkRect(C, 14, 23, 17, 25);                  { вісь }
  CanvasHLine(C, 4, 27, 26);                         { нижня лінія }
  DrawDash := C;
end;

function DrawInstaller: TCanvas;
var
  C: TCanvas;
  I: LongInt;
begin
  FillChar(C, SizeOf(C), 0);
  CanvasRect(C, 2, 20, 29, 28);                      { корпус диска }
  CanvasInkRect(C, 3, 21, 28, 22);                   { смуга }
  C.Hole[25][6] := True;                      { індикатор }
  C.Hole[25][7] := True;
  CanvasHLine(C, 11, 26, 25);                        { щілина }
  CanvasInkRect(C, 13, 3, 18, 11);                   { стебло стрілки вниз }
  for I := 0 to 7 do                          { наконечник }
    CanvasInkRect(C, 8 + I, 12 + I, 23 - I, 12 + I);
  DrawInstaller := C;
end;

{ --- дизеринг -------------------------------------------------------------- }

{ Тінь на столі: шахівниця праворуч-знизу на 2 пікселі від форми, лише на
  прозорому. }
function TableShadow(const C: TCanvas; const OutRows: TRows): TRows;
var
  X, Y, Sx, Sy: LongInt;
  Row: AnsiString;
begin
  TableShadow := OutRows;
  for Y := 0 to N - 1 do
  begin
    Row := OutRows[Y];
    for X := 0 to N - 1 do
    begin
      if OutRows[Y][X + 1] <> ' ' then
        Continue;
      Sx := X - 2;
      Sy := Y - 2;
      if (Sx >= 0) and (Sx < N) and (Sy >= 0) and (Sy < N)
        and C.Fill[Sy][Sx] and (((X + Y) mod 2) = 0) then
        Row[X + 1] := '#';
    end;
    TableShadow[Y] := Row;
  end;
end;

{ Куляста заливка: світло згори-ліворуч, блік у світлій точці. }
function SphereMask(const Rows: TRows; const Blobs: TBlobArray;
  const Bias, LightSpot: Double): TRows;
var
  X, Y, B: LongInt;
  Cx, Cy, R, Dx, Dy, Nl, Rr, D: Double;
begin
  SphereMask := Rows;
  for B := 0 to High(Blobs) do
  begin
    Cx := Blobs[B].Cx;
    Cy := Blobs[B].Cy;
    R := Blobs[B].R;
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
      begin
        if (Rows[Y][X + 1] <> '.') then
          Continue;
        if Sqr(X - Cx) + Sqr(Y - Cy) > Sqr(R + 0.7) then
          Continue;
        Dx := X - Cx;
        Dy := Y - Cy;
        Nl := (-Dx - Dy) / (1.414 * R);
        Rr := LmSqrt(Dx * Dx + Dy * Dy) / R;
        D := Bias - 0.8 * Nl + 0.3 * Rr;
        if Sqr(X - (Cx - R * 0.38)) + Sqr(Y - (Cy - R * 0.38))
          <= Sqr(R * LightSpot) then
          D := -1;
        if D > Bayer(X, Y) then
          SphereMask[Y][X + 1] := '#'
        else
          SphereMask[Y][X + 1] := '.';
      end;
  end;
end;

function Blob(const Cx, Cy, R: Double): TBlob;
begin
  Blob.Cx := Cx;
  Blob.Cy := Cy;
  Blob.R := R;
end;

function DitherSettings: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawSettings;
    SetLength(Blobs, 1);
    Blobs[0] := Blob(15.5, 15.5, 14.0);
    DitherSettings := TableShadow(C, SphereMask(CanvasRender(C), Blobs, 0.30, 0.24));
end;

function DitherSeed: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawSeed;
    SetLength(Blobs, 1);
    Blobs[0] := Blob(15.5, 20.0, 11.5);
    DitherSeed := TableShadow(C, SphereMask(CanvasRender(C), Blobs, 0.5, 0.24));
end;

function DitherCherry: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawCherry;
    SetLength(Blobs, 2);
    Blobs[0] := Blob(10.0, 20.0, 6.6);
    Blobs[1] := Blob(21.0, 23.0, 6.0);
    DitherCherry := TableShadow(C, SphereMask(CanvasRender(C), Blobs, 0.55, 0.24));
end;

{ --- набори ---------------------------------------------------------------- }

{ Дизеринг додає об'єм лише цим формам; решта значків у змішаному наборі
  лишається пласкою. }
const
  DitherFlags: array[0..IconCount - 1] of Boolean =
    (False, True, False, True, False, False, True);

procedure BuildArtSets(var Arts, Dithered: TIconSet);
var
  C: TCanvas;
begin
  { порядок як у ICONS у gen_icons.py }
  Arts[0].Name := 'Командер';
  C := DrawCommander; Arts[0].Rows := CanvasRender(C);
  Arts[1].Name := 'Налаштування';
  C := DrawSettings; Arts[1].Rows := CanvasRender(C);
  Arts[2].Name := 'Диспетчер';
  C := DrawTaskMgr; Arts[2].Rows := CanvasRender(C);
  Arts[3].Name := 'Зерно';
  C := DrawSeed; Arts[3].Rows := CanvasRender(C);
  Arts[4].Name := 'Щиток';
  C := DrawDash; Arts[4].Rows := CanvasRender(C);
  Arts[5].Name := 'Інсталятор';
  C := DrawInstaller; Arts[5].Rows := CanvasRender(C);
  Arts[6].Name := 'Вишня';
  C := DrawCherry; Arts[6].Rows := CanvasRender(C);

  Dithered := Arts;
  Dithered[1].Rows := DitherSettings;
  Dithered[3].Rows := DitherSeed;
  Dithered[6].Rows := DitherCherry;
end;

{ --- серіалізація ---------------------------------------------------------- }

procedure AddLine(const Lines: TStringList; const Text: AnsiString);
begin
  Lines.Add(Text);
end;

function RenderSource(const Arts, Dithered: TIconSet): AnsiString;
var
  Lines: TStringList;
  Group: array[0..1] of TIconSet;
  GroupName: array[0..1] of AnsiString;
  G, K, I: LongInt;
  Set_: TIconSet;
  Flags: AnsiString;
begin
  Group[0] := Arts;
  Group[1] := Dithered;
  GroupName[0] := 'IconArt';
  GroupName[1] := 'IconArtDither';

  Lines := TStringList.Create;
    { Шапка першою: генерований .inc - такий самий Pascal-файл, як і
      решта, і мусить нести ліцензію там, де її шукає око й чекери.
      Доти її не було - єдиний .inc у дереві без SPDX. }
    AddLine(Lines, '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }');
    AddLine(Lines, HeaderLine);
    AddLine(Lines, 'const');
    for G := 0 to 1 do
    begin
      Set_ := Group[G];
      AddLine(Lines, '  ' + GroupName[G] + ': array[0..'
        + IntToStr(IconCount - 1) + ', 0..' + IntToStr(N - 1)
        + '] of string[' + IntToStr(N) + '] = (');
      for K := 0 to IconCount - 1 do
      begin
        AddLine(Lines, '    ( { ' + Set_[K].Name + ' }');
        for I := 0 to N - 1 do
          if I < N - 1 then
            AddLine(Lines, '      ''' + Set_[K].Rows[I] + ''',')
          else
            AddLine(Lines, '      ''' + Set_[K].Rows[I] + '''');
        if K < IconCount - 1 then
          AddLine(Lines, '    ),')
        else
          AddLine(Lines, '    )');
      end;
      AddLine(Lines, '  );');
    end;
    Flags := '';
    for K := 0 to IconCount - 1 do
    begin
      if K > 0 then
        Flags := Flags + ', ';
      if DitherFlags[K] then
        Flags := Flags + 'True'
      else
        Flags := Flags + 'False';
    end;
    AddLine(Lines, '  IconDitherEnabled: array[0..' + IntToStr(IconCount - 1)
      + '] of Boolean = (' + Flags + ');');

    RenderSource := '';
    for I := 0 to Lines.Count - 1 do
      RenderSource := RenderSource + Lines[I] + #10;
  Lines.Free;
end;

{ --- файли ----------------------------------------------------------------- }

function ReadRaw(const Path: AnsiString; var ErrorText: AnsiString): AnsiString;
var
  H: THandle;
  Size, Got: LongInt;
  Data: AnsiString;
begin
  ReadRaw := '';
  ErrorText := '';
  H := FileOpen(Path, fmOpenRead or fmShareDenyWrite);
  if H = THandle(-1) then
  begin
    ErrorText := 'не вдалося відкрити файл';
    Exit;
  end;
  Size := FileSeek(H, Int64(0), 2);
  FileSeek(H, Int64(0), 0);
  SetLength(Data, Size);
  if Size > 0 then
  begin
    Got := FileRead(H, Data[1], Size);
    if Got <> Size then
    begin
      ErrorText := 'не вдалося прочитати файл повністю';
      FileClose(H);
      Exit;
    end;
  end;
  FileClose(H);
  ReadRaw := Data;
end;

function WriteRaw(const Path, Data: AnsiString; var ErrorText: AnsiString): Boolean;
var
  H: THandle;
  Written: LongInt;
begin
  ErrorText := '';
  WriteRaw := False;
  H := FileCreate(Path);
  if H = THandle(-1) then
  begin
    ErrorText := 'не вдалося створити файл';
    Exit;
  end;
  if Length(Data) > 0 then
  begin
    Written := FileWrite(H, Data[1], Length(Data));
    if Written <> Length(Data) then
    begin
      ErrorText := 'не вдалося записати файл повністю';
      FileClose(H);
      Exit;
    end;
  end;
  FileClose(H);
  WriteRaw := True;
end;

procedure PutByte(var Buffer: AnsiString; var Position: LongInt; const Value: Byte);
begin
  Buffer[Position] := AnsiChar(Value);
  Inc(Position);
end;

function BigEndian32(const Value: LongWord): AnsiString;
begin
  SetLength(BigEndian32, 4);
  BigEndian32[1] := AnsiChar((Value shr 24) and $FF);
  BigEndian32[2] := AnsiChar((Value shr 16) and $FF);
  BigEndian32[3] := AnsiChar((Value shr 8) and $FF);
  BigEndian32[4] := AnsiChar(Value and $FF);
end;

function ReadBigEndian32(const Data: AnsiString; const Position: LongInt): LongWord;
begin
  ReadBigEndian32 :=
    (LongWord(Ord(Data[Position])) shl 24) or
    (LongWord(Ord(Data[Position + 1])) shl 16) or
    (LongWord(Ord(Data[Position + 2])) shl 8) or
    LongWord(Ord(Data[Position + 3]));
end;

function PNGCRC32(const Data: AnsiString): LongWord;
var
  I, Bit: LongInt;
  C: LongWord;
begin
  C := $FFFFFFFF;
  for I := 1 to Length(Data) do
  begin
    C := C xor LongWord(Ord(Data[I]));
    for Bit := 0 to 7 do
      if (C and 1) <> 0 then
        C := (C shr 1) xor $EDB88320
      else
        C := C shr 1;
  end;
  PNGCRC32 := not C;
end;

function PNGChunk(const Kind, Payload: AnsiString): AnsiString;
var
  CRCInput: AnsiString;
begin
  CRCInput := Kind + Payload;
  PNGChunk := BigEndian32(LongWord(Length(Payload))) + CRCInput +
    BigEndian32(PNGCRC32(CRCInput));
end;

function Adler32(const Data: AnsiString): LongWord;
const
  Modulo = 65521;
var
  I: LongInt;
  A, B: LongWord;
begin
  A := 1;
  B := 0;
  for I := 1 to Length(Data) do
  begin
    A := (A + LongWord(Ord(Data[I]))) mod Modulo;
    B := (B + A) mod Modulo;
  end;
  Adler32 := (B shl 16) or A;
end;

function ZlibStored(const Raw: AnsiString): AnsiString;
var
  BlockCount, ChunkLength, Offset, Position: LongInt;
  FinalBlock: Byte;
  Complement, Checksum: LongWord;
begin
  BlockCount := (Length(Raw) + 65534) div 65535;
  if BlockCount < 1 then
    BlockCount := 1;
  SetLength(ZlibStored, 2 + Length(Raw) + BlockCount * 5 + 4);
  Position := 1;
  PutByte(ZlibStored, Position, $78);
  PutByte(ZlibStored, Position, $01);
  Offset := 1;
  repeat
    ChunkLength := Length(Raw) - Offset + 1;
    if ChunkLength > 65535 then
      ChunkLength := 65535;
    if Offset + ChunkLength > Length(Raw) then
      FinalBlock := 1
    else
      FinalBlock := 0;
    { Stored DEFLATE block: BFINAL, BTYPE=00, LEN and one's-complement NLEN. }
    PutByte(ZlibStored, Position, FinalBlock);
    PutByte(ZlibStored, Position, Byte(ChunkLength and $FF));
    PutByte(ZlibStored, Position, Byte((ChunkLength shr 8) and $FF));
    Complement := $FFFF - LongWord(ChunkLength);
    PutByte(ZlibStored, Position, Byte(Complement and $FF));
    PutByte(ZlibStored, Position, Byte((Complement shr 8) and $FF));
    if ChunkLength > 0 then
    begin
      Move(Raw[Offset], ZlibStored[Position], ChunkLength);
      Inc(Position, ChunkLength);
      Inc(Offset, ChunkLength);
    end;
  until FinalBlock = 1;
  Checksum := Adler32(Raw);
  PutByte(ZlibStored, Position, Byte((Checksum shr 24) and $FF));
  PutByte(ZlibStored, Position, Byte((Checksum shr 16) and $FF));
  PutByte(ZlibStored, Position, Byte((Checksum shr 8) and $FF));
  PutByte(ZlibStored, Position, Byte(Checksum and $FF));
  SetLength(ZlibStored, Position - 1);
end;

function BuildPreviewRaw(const Arts, Dithered: TIconSet;
  var Width, Height: LongInt): AnsiString;
var
  X, Y, Position, BlockWidth, BlockHeight: LongInt;
  IconIndex, SetIndex, LocalX, LocalY, PixelX, PixelY: LongInt;
  Value: Byte;
  Ch: AnsiChar;
  Row: AnsiString;
begin
  BlockWidth := (N + 2) * PreviewScale;
  BlockHeight := (N + 2) * PreviewScale;
  Width := BlockWidth * IconCount;
  Height := BlockHeight * 2;
  SetLength(BuildPreviewRaw, (Width + 1) * Height);
  Position := 1;
  for Y := 0 to Height - 1 do
  begin
    PutByte(BuildPreviewRaw, Position, 0); { PNG filter: None }
    SetIndex := Y div BlockHeight;
    LocalY := Y mod BlockHeight;
    for X := 0 to Width - 1 do
    begin
      Value := PreviewBackground;
      IconIndex := X div BlockWidth;
      LocalX := X mod BlockWidth;
      if (SetIndex < 2) and (IconIndex < IconCount) and
         (LocalY >= PreviewScale) and
         (LocalY < (N + 1) * PreviewScale) and
         (LocalX >= PreviewScale) and
         (LocalX < (N + 1) * PreviewScale) then
      begin
        PixelY := LocalY div PreviewScale - 1;
        PixelX := LocalX div PreviewScale - 1;
        if SetIndex = 0 then
          Row := Arts[IconIndex].Rows[PixelY]
        else
          Row := Dithered[IconIndex].Rows[PixelY];
        Ch := Row[PixelX + 1];
        if Ch = '#' then
          Value := 0
        else if Ch = '.' then
          Value := 255;
      end;
      PutByte(BuildPreviewRaw, Position, Value);
    end;
  end;
end;

function BuildPNG(const Raw: AnsiString; const Width, Height: LongInt): AnsiString;
var
  Header, Compressed: AnsiString;
begin
  SetLength(Header, 13);
  Header[1] := AnsiChar((LongWord(Width) shr 24) and $FF);
  Header[2] := AnsiChar((LongWord(Width) shr 16) and $FF);
  Header[3] := AnsiChar((LongWord(Width) shr 8) and $FF);
  Header[4] := AnsiChar(LongWord(Width) and $FF);
  Header[5] := AnsiChar((LongWord(Height) shr 24) and $FF);
  Header[6] := AnsiChar((LongWord(Height) shr 16) and $FF);
  Header[7] := AnsiChar((LongWord(Height) shr 8) and $FF);
  Header[8] := AnsiChar(LongWord(Height) and $FF);
  Header[9] := #8;  { bit depth }
  Header[10] := #0; { grayscale }
  Header[11] := #0; { compression method }
  Header[12] := #0; { filter method }
  Header[13] := #0; { no interlace }

  Compressed := ZlibStored(Raw);
  BuildPNG := #137#80#78#71#13#10#26#10 +
    PNGChunk('IHDR', Header) +
    PNGChunk('IDAT', Compressed) +
    PNGChunk('IEND', '');
end;

function WritePNGPreview(const Path: AnsiString; const Arts, Dithered: TIconSet;
  var ErrorText: AnsiString): Boolean;
var
  Width, Height: LongInt;
  Raw, Png: AnsiString;
begin
  Raw := BuildPreviewRaw(Arts, Dithered, Width, Height);
  Png := BuildPNG(Raw, Width, Height);
  WritePNGPreview := WriteRaw(Path, Png, ErrorText);
end;

function InflateStoredZlib(const Data: AnsiString; const ExpectedLength: LongInt;
  var Raw: AnsiString): Boolean;
var
  Position, ChunkLength, TotalLength: LongInt;
  Header, FinalBlock: Byte;
  Complement, StoredAdler: LongWord;
begin
  InflateStoredZlib := False;
  Raw := '';
  if (Length(Data) < 6) or (Ord(Data[1]) <> $78) or (Ord(Data[2]) <> $01) then
    Exit;
  Position := 3;
  TotalLength := 0;
  FinalBlock := 0;
  while FinalBlock = 0 do
  begin
    if Position + 4 > Length(Data) - 4 then
      Exit;
    Header := Byte(Ord(Data[Position]));
    Inc(Position);
    if Header > 1 then
      Exit;
    FinalBlock := Header and 1;
    ChunkLength := Ord(Data[Position]) or (Ord(Data[Position + 1]) shl 8);
    Complement := LongWord(Ord(Data[Position + 2])) or
      (LongWord(Ord(Data[Position + 3])) shl 8);
    Inc(Position, 4);
    if (LongWord(ChunkLength) xor Complement) <> $FFFF then
      Exit;
    if (Position + ChunkLength - 1) > Length(Data) - 4 then
      Exit;
    if TotalLength + ChunkLength > ExpectedLength then
      Exit;
    if ChunkLength > 0 then
      Raw := Raw + Copy(Data, Position, ChunkLength);
    Inc(TotalLength, ChunkLength);
    Inc(Position, ChunkLength);
  end;
  if (TotalLength <> ExpectedLength) or (Position + 3 <> Length(Data)) then
    Exit;
  StoredAdler := ReadBigEndian32(Data, Position);
  InflateStoredZlib := Adler32(Raw) = StoredAdler;
end;

function ValidatePNG(const Png: AnsiString; var Width, Height: LongInt;
  var Raw: AnsiString; var ErrorText: AnsiString): Boolean;
const
  Signature: AnsiString = #137#80#78#71#13#10#26#10;
var
  Position, ChunkLength, NextPosition: LongInt;
  Kind, Payload, IDAT: AnsiString;
  StoredCRC: LongWord;
  SawHeader, SawData, SawEnd: Boolean;
begin
  ValidatePNG := False;
  Width := 0;
  Height := 0;
  Raw := '';
  ErrorText := '';
  if (Length(Png) < 8) or (Copy(Png, 1, 8) <> Signature) then
  begin
    ErrorText := 'PNG signature is invalid';
    Exit;
  end;
  Position := 9;
  SawHeader := False;
  SawData := False;
  SawEnd := False;
  IDAT := '';
  while Position <= Length(Png) do
  begin
    if Position + 11 > Length(Png) then
    begin
      ErrorText := 'truncated PNG chunk';
      Exit;
    end;
    if ReadBigEndian32(Png, Position) > LongWord(High(LongInt)) then
    begin
      ErrorText := 'PNG chunk is too large';
      Exit;
    end;
    ChunkLength := LongInt(ReadBigEndian32(Png, Position));
    if Position + 11 + ChunkLength > Length(Png) then
    begin
      ErrorText := 'PNG chunk extends past end of file';
      Exit;
    end;
    Kind := Copy(Png, Position + 4, 4);
    Payload := Copy(Png, Position + 8, ChunkLength);
    StoredCRC := ReadBigEndian32(Png, Position + 8 + ChunkLength);
    if PNGCRC32(Kind + Payload) <> StoredCRC then
    begin
      ErrorText := 'PNG chunk CRC mismatch: ' + Kind;
      Exit;
    end;

    if Kind = 'IHDR' then
    begin
      if SawHeader or (ChunkLength <> 13) then
      begin
        ErrorText := 'invalid PNG IHDR';
        Exit;
      end;
      Width := LongInt(ReadBigEndian32(Payload, 1));
      Height := LongInt(ReadBigEndian32(Payload, 5));
      if (Width <= 0) or (Height <= 0) or
         (Ord(Payload[9]) <> 8) or (Ord(Payload[10]) <> 0) or
         (Ord(Payload[11]) <> 0) or (Ord(Payload[12]) <> 0) or
         (Ord(Payload[13]) <> 0) then
      begin
        ErrorText := 'unsupported PNG image format';
        Exit;
      end;
      SawHeader := True;
    end
    else if Kind = 'IDAT' then
    begin
      if not SawHeader or SawEnd then
      begin
        ErrorText := 'PNG IDAT is out of order';
        Exit;
      end;
      IDAT := IDAT + Payload;
      SawData := True;
    end
    else if Kind = 'IEND' then
    begin
      if (ChunkLength <> 0) or not SawData then
      begin
        ErrorText := 'invalid PNG IEND';
        Exit;
      end;
      SawEnd := True;
      NextPosition := Position + 12 + ChunkLength;
      if NextPosition <> Length(Png) + 1 then
      begin
        ErrorText := 'trailing bytes after PNG IEND';
        Exit;
      end;
      Break;
    end;
    Inc(Position, 12 + ChunkLength);
  end;
  if not (SawHeader and SawData and SawEnd) then
  begin
    ErrorText := 'PNG is missing a required chunk';
    Exit;
  end;
  if not InflateStoredZlib(IDAT, (Width + 1) * Height, Raw) then
  begin
    ErrorText := 'invalid zlib stored stream or Adler-32';
    Exit;
  end;
  ValidatePNG := True;
end;

{ --- FPC self-test --------------------------------------------------------- }

procedure SelfTestExpect(var Checks, Failures: LongInt;
  const Condition: Boolean; const Description: AnsiString);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Description);
  end;
end;

procedure RunSelfTest;
var
  Arts, Dithered: TIconSet;
  I, Y, X, Width, Height, RowStart, PixelOffset: LongInt;
  ExpectedWidth, ExpectedHeight: LongInt;
  SelfTestChecks, SelfTestFailures: LongInt;
  Changed: Boolean;
  FlatRow, MixedRow, Current, Raw, ExpectedRaw, ErrorText, PngPath: AnsiString;
  Png, ReadError: AnsiString;
begin
  SelfTestChecks := 0;
  SelfTestFailures := 0;
  BuildArtSets(Arts, Dithered);

  SelfTestExpect(SelfTestChecks, SelfTestFailures, PyRound(2.5) = 2, 'Python round 2.5 -> 2');
  SelfTestExpect(SelfTestChecks, SelfTestFailures, PyRound(3.5) = 4, 'Python round 3.5 -> 4');
  SelfTestExpect(SelfTestChecks, SelfTestFailures, PyRound(-2.5) = -2, 'Python round -2.5 -> -2');
  SelfTestExpect(SelfTestChecks, SelfTestFailures, PyRound(-3.5) = -4, 'Python round -3.5 -> -4');
  SelfTestExpect(SelfTestChecks, SelfTestFailures, Bayer(0, 0) = 0.5 / 64.0, 'Bayer threshold at (0,0)');
  SelfTestExpect(SelfTestChecks, SelfTestFailures, Bayer(1, 0) = 32.5 / 64.0, 'Bayer threshold at (1,0)');

  for I := 0 to IconCount - 1 do
  begin
    { Джерело тепер у KOI8-U: обидва боки - ті самі байти, тож звіряємо
      дослівно; UTF8Decode тут перетворив би KOI8-U на сміття. }
    SelfTestExpect(SelfTestChecks, SelfTestFailures, Arts[I].Name = GoldenIconNames[I],
      'icon order/name: ' + IntToStr(I));
    SelfTestExpect(SelfTestChecks, SelfTestFailures, DitherFlags[I] = IconDitherEnabledGolden[I],
      'volume-dither policy: ' + Arts[I].Name);
    Changed := False;
    for Y := 0 to N - 1 do
    begin
      FlatRow := Arts[I].Rows[Y];
      MixedRow := Dithered[I].Rows[Y];
      SelfTestExpect(SelfTestChecks, SelfTestFailures, Length(FlatRow) = N,
        'flat row length: ' + Arts[I].Name + '/' + IntToStr(Y));
      SelfTestExpect(SelfTestChecks, SelfTestFailures, Length(MixedRow) = N,
        'mixed row length: ' + Arts[I].Name + '/' + IntToStr(Y));
      SelfTestExpect(SelfTestChecks, SelfTestFailures, FlatRow = IconArtGolden[I, Y],
        'flat golden row: ' + Arts[I].Name + '/' + IntToStr(Y));
      SelfTestExpect(SelfTestChecks, SelfTestFailures, MixedRow = IconArtDitherGolden[I, Y],
        'mixed golden row: ' + Arts[I].Name + '/' + IntToStr(Y));
      if FlatRow <> MixedRow then
        Changed := True;
      for X := 1 to Length(FlatRow) do
        SelfTestExpect(SelfTestChecks, SelfTestFailures, FlatRow[X] in ['#', '.', ' '],
          'flat glyph alphabet: ' + Arts[I].Name);
      for X := 1 to Length(MixedRow) do
        SelfTestExpect(SelfTestChecks, SelfTestFailures, MixedRow[X] in ['#', '.', ' '],
          'mixed glyph alphabet: ' + Arts[I].Name);
    end;
    if DitherFlags[I] then
      SelfTestExpect(SelfTestChecks, SelfTestFailures, Changed, 'volume icon must be dithered: ' + Arts[I].Name)
    else
      SelfTestExpect(SelfTestChecks, SelfTestFailures, not Changed, 'flat icon remains unchanged: ' + Arts[I].Name);
  end;

  Current := ReadRaw(DefaultInc, ReadError);
  SelfTestExpect(SelfTestChecks, SelfTestFailures,
    (ReadError = '') and (Current = RenderSource(Arts, Dithered)),
    'serialized include is byte-identical to the canonical checked-in file: ' + ReadError);

  PngPath := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-gen-icons-preview-selftest.png';
  if not WritePNGPreview(PngPath, Arts, Dithered, ReadError) then
    SelfTestExpect(SelfTestChecks, SelfTestFailures, False,
      'PNG preview self-test: ' + ReadError);
  Png := ReadRaw(PngPath, ReadError);
  begin
    SelfTestExpect(SelfTestChecks, SelfTestFailures, ValidatePNG(Png, Width, Height, Raw, ErrorText),
      'PNG structure: ' + ErrorText);
    SelfTestExpect(SelfTestChecks, SelfTestFailures, (Width = (N + 2) * IconCount * PreviewScale) and
      (Height = (N + 2) * 2 * PreviewScale),
      'PNG dimensions and 4x layout');
    SelfTestExpect(SelfTestChecks, SelfTestFailures, Length(Raw) = (Width + 1) * Height,
      'PNG grayscale scanline size');
    ExpectedRaw := BuildPreviewRaw(Arts, Dithered, ExpectedWidth, ExpectedHeight);
    SelfTestExpect(SelfTestChecks, SelfTestFailures,
      (ExpectedWidth = Width) and (ExpectedHeight = Height) and
      (Raw = ExpectedRaw),
      'decoded PNG pixels match every source pixel in both icon sets');
    if Length(Raw) >= 4 then
      SelfTestExpect(SelfTestChecks, SelfTestFailures, (Ord(Raw[1]) = 0) and (Ord(Raw[2]) = PreviewBackground) and
        (Ord(Raw[3]) = PreviewBackground) and (Ord(Raw[4]) = PreviewBackground),
        'PNG starts with neutral background and filter 0');
    { First black pixel is the top-left corner of the Commander window at x=2,y=4. }
    RowStart := (4 + 1) * PreviewScale * (Width + 1);
    PixelOffset := RowStart + 2 + (2 + 1) * PreviewScale;
    if (PixelOffset >= 1) and (PixelOffset <= Length(Raw)) then
      SelfTestExpect(SelfTestChecks, SelfTestFailures, Ord(Raw[PixelOffset]) = 0,
        'PNG preview preserves black icon pixels');
  end;
  if FileExists(PngPath) then
    DeleteFile(PngPath);

  if SelfTestFailures <> 0 then
  begin
    WriteLn(StdErr, 'FAIL: ', SelfTestFailures, ' of ', SelfTestChecks,
      ' icon generator checks');
    Halt(1);
  end;
  WriteLn('PASS: ', SelfTestChecks,
    ' checks; 14 pixel tables and PNG preview match the frozen golden');
end;

{ --- CLI ------------------------------------------------------------------- }

procedure Usage;
begin
  WriteLn('Використання: wsm-gen-icons [--check] [--selftest] [--png ШЛЯХ] [--inc=ШЛЯХ]');
  WriteLn('  --check       звірити наявний .inc, не змінюючи його');
  WriteLn('  --selftest    перевірити 14 наборів і структуру PNG preview');
  WriteLn('  --png ШЛЯХ    записати PNG preview обох наборів (масштаб 4x)');
  WriteLn('  --inc=ШЛЯХ    куди писати або що звіряти (типово ', DefaultInc, ')');
end;

var
  Check, SelfTest: Boolean;
  IncPath, PngPath, Generated, Current: AnsiString;
  Arts, Dithered: TIconSet;
  Arg: AnsiString;
  ReadError: AnsiString;
  I: LongInt;

begin
  { Байти .inc мусять бути UTF-8 незалежно від локалі ранера: без цього
    cwstring під LC_ALL=C транслітерує кирилицю в латинку і файл стає іншим. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Check := False;
  SelfTest := False;
  IncPath := DefaultInc;
  PngPath := '';
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--check' then
      Check := True
    else if Arg = '--selftest' then
      SelfTest := True
    else if Arg = '--help' then
    begin
      Usage;
      Halt(0);
    end
    else if Arg = '--png' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        WriteLn(StdErr, 'Параметр --png потребує шлях');
        Usage;
        Halt(2);
      end;
      PngPath := ParamStr(I);
    end
    else if Copy(Arg, 1, 6) = '--png=' then
      PngPath := Copy(Arg, 7, Length(Arg) - 6)
    else if Copy(Arg, 1, 6) = '--inc=' then
      IncPath := Copy(Arg, 7, Length(Arg) - 6)
    else
    begin
      WriteLn(StdErr, 'Невідомий аргумент: ', Arg);
      Usage;
      Halt(2);
    end;
    Inc(I);
  end;

  if SelfTest then
  begin
    if Check or (PngPath <> '') or (IncPath <> DefaultInc) then
    begin
      WriteLn(StdErr, '--selftest запускається окремо від інших режимів');
      Halt(2);
    end;
    RunSelfTest;
    Halt(0);
  end;

  if IncPath = '' then
    IncPath := DefaultInc;
  BuildArtSets(Arts, Dithered);
  Generated := RenderSource(Arts, Dithered);

  if Check then
  begin
    if not FileExists(IncPath) then
    begin
      WriteLn(StdErr, 'Не вдалося прочитати ', IncPath);
      Halt(1);
    end;
    Current := ReadRaw(IncPath, ReadError);
    if ReadError <> '' then
    begin
      WriteLn(StdErr, 'Не вдалося прочитати ', IncPath, ': ', ReadError);
      Halt(1);
    end;
    if Current <> Generated then
    begin
      WriteLn(StdErr, IncPath, ' застарів; запустіть make icons');
      Halt(1);
    end;
    WriteLn('OK: ', IncPath, ' відповідає tools/pascal/wsm_gen_icons.pas');
  end;

  if PngPath <> '' then
  begin
    if WritePNGPreview(PngPath, Arts, Dithered, ReadError) then
      WriteLn('Створено PNG preview: ', PngPath)
    else
    begin
      WriteLn(StdErr, 'Не вдалося записати PNG preview ', PngPath,
        ': ', ReadError);
      Halt(1);
    end;
  end;

  if not Check then
  begin
    if WriteRaw(IncPath, Generated, ReadError) then
      WriteLn('Створено ', IncPath)
    else
    begin
      WriteLn(StdErr, 'Не вдалося записати ', IncPath, ': ', ReadError);
      Halt(1);
    end;
  end;
end.