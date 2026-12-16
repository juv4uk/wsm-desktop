{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Малює іконки 32x32 столу «Вишні» (ADR 0024) і пише ui/src/vy_icons_data.inc.
  Єдиний FPC-генератор семи іконок: серіалізація include, --check і PNG preview.
  Self-test перевіряє таблиці, політику дизерингу, CLI-контракт і цілісність PNG. Без LCL.
  Власний малюнок: прості форми (прямокутники, лінії, коло).
  '#' чорний піксель, '.' білий, ' ' прозорий.
  Два набори: плоский (IconArt) і змішаний (IconArtDither): дизеринг лише для
  об'ємних форм (шестерня, зерно, ягоди); пласкі піктограми зберігають
  початкові пікселі.
  Запуск: wsm-gen-icons [--check] [--inc=ШЛЯХ] [--png ШЛЯХ] [--selftest] }

program wsm_gen_icons;

{$mode objfpc}{$H+}
{$codepage utf8}
{$B-}                      { коротке замикання: render() спирається на порядок }
{$linklib m}

uses
  SysUtils, Classes;

const
  N = 32;
  IconCount = 7;
  { pi/180 одним double — рівно те, що рахує math.radians() у CPython:
    deg * (pi / 180.0). Типова константа (не безтипна) обов'язкова: безтипну
    FPC тримає в Extended, і результат розійшовся б з Python на 1 ULP, а це
    зсуває округлення циферблата на цілу клітинку. }
  DegToRad: Double = 0.017453292519943295;
  { Шлях за замовчуванням — від кореня репозиторію, як у раннерах. }
  DefaultInc = 'ui/src/vy_icons_data.inc';
  { Службовий рядок генератора в еталонному include. }
  HeaderLine =
    '{ Створено tools/pascal/wsm_gen_icons.pas, не правити вручну. ''#'' чорний, ''.'' білий, '' '' прозорий. }';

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

{ Округлення як у Python: до найближчого, половина — до парного. }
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
  Result := LongInt(Whole);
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
  Result := (B8[Y mod 8][X mod 8] + 0.5) / 64.0;
end;

type
  { Полотно: заливка форми, чорні деталі всередині, білі деталі всередині. }
  TCanvas = class
  public
    Fill: TGrid;
    Ink: TGrid;
    Hole: TGrid;
    procedure Rect(const X0, Y0, X1, Y1: LongInt);
    procedure Disk(const Cx, Cy, R: Double);
    procedure InkRect(const X0, Y0, X1, Y1: LongInt);
    procedure Line(const X0, Y0, X1, Y1: LongInt;
      const Target: TTarget = tgInk);
    procedure HLine(const X0, X1, Y: LongInt);
    procedure VLine(const X, Y0, Y1: LongInt);
    procedure Box(const X0, Y0, X1, Y1: LongInt;
      const Target: TTarget = tgInk);
    function Render: TRows;
  end;

procedure TCanvas.Rect(const X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      Fill[Y][X] := True;
end;

procedure TCanvas.Disk(const Cx, Cy, R: Double);
var
  X, Y: LongInt;
begin
  for Y := 0 to N - 1 do
    for X := 0 to N - 1 do
      if Sqr(X - Cx) + Sqr(Y - Cy) <= R * R then
        Fill[Y][X] := True;
end;

procedure TCanvas.InkRect(const X0, Y0, X1, Y1: LongInt);
var
  X, Y: LongInt;
begin
  for Y := Y0 to Y1 do
    for X := X0 to X1 do
      Ink[Y][X] := True;
end;

procedure TCanvas.Line(const X0, Y0, X1, Y1: LongInt;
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
        tgInk: Ink[Y][X] := True;
        tgHole: Hole[Y][X] := True;
      end;
  end;
end;

procedure TCanvas.HLine(const X0, X1, Y: LongInt);
begin
  Line(X0, Y, X1, Y);
end;

procedure TCanvas.VLine(const X, Y0, Y1: LongInt);
begin
  Line(X, Y0, X, Y1);
end;

procedure TCanvas.Box(const X0, Y0, X1, Y1: LongInt; const Target: TTarget);
begin
  Line(X0, Y0, X1, Y0, Target);
  Line(X0, Y1, X1, Y1, Target);
  Line(X0, Y0, X0, Y1, Target);
  Line(X1, Y0, X1, Y1, Target);
end;

function TCanvas.Render: TRows;
const
  Dx: array[0..3] of LongInt = (1, -1, 0, 0);
  Dy: array[0..3] of LongInt = (0, 0, 1, -1);
var
  X, Y, K, Nx, Ny: LongInt;
  Row: AnsiString;
  Edge: Boolean;
begin
  for Y := 0 to N - 1 do
  begin
    Row := '';
    for X := 0 to N - 1 do
    begin
      if not Fill[Y][X] then
      begin
        { деталі поза формою (паросток, зірки) }
        if Ink[Y][X] then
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
          or (not Fill[Ny][Nx]) then
          Edge := True;
      end;
      if Hole[Y][X] then
        Row := Row + '.'
      else if Edge or Ink[Y][X] then
        Row := Row + '#'
      else
        Row := Row + '.';
    end;
    Result[Y] := Row;
  end;
end;

{ --- малюнки --------------------------------------------------------------- }

function DrawCommander: TCanvas;
var
  C: TCanvas;
  X, Y, I: LongInt;
begin
  C := TCanvas.Create;
  C.Rect(2, 4, 29, 27);                       { вікно }
  C.InkRect(3, 5, 28, 8);                     { смуга заголовка }
  X := 5;
  while X <= 26 do
  begin
    C.Hole[6][X] := True;                     { крапки на смузі }
    Inc(X, 3);
  end;
  C.VLine(15, 9, 26);                         { поділ між панелями }
  C.VLine(16, 9, 26);
  I := 0;
  Y := 11;
  while Y <= 24 do
  begin
    C.HLine(5, 12 - (I mod 2) * 3, Y);        { рядки лівої панелі }
    C.HLine(19, 27 - (I mod 3) * 2, Y);       { рядки правої }
    Inc(I);
    Inc(Y, 3);
  end;
  C.InkRect(4, 11, 6, 13);                    { курсор-рядок лівої панелі }
  Result := C;
end;

function DrawSettings: TCanvas;
var
  C: TCanvas;
  X, Y: LongInt;
  Dx, Dy, R, Th, Radius: Double;
begin
  C := TCanvas.Create;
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
  Result := C;
end;

function DrawTaskMgr: TCanvas;
var
  C: TCanvas;
  X, I: LongInt;
  Heights: array[0..5] of LongInt = (6, 11, 8, 14, 10, 16);
begin
  C := TCanvas.Create;
  C.Rect(2, 3, 29, 28);
  C.InkRect(3, 4, 28, 7);
  C.HLine(5, 26, 25);                         { основа графіка }
  for I := 0 to 5 do
  begin
    X := 5 + I * 4;
    C.InkRect(X, 24 - Heights[I], X + 2, 24);
  end;
  X := 5;
  while X <= 26 do
  begin
    C.Hole[5][X] := True;
    Inc(X, 2);
  end;
  Result := C;
end;

function DrawSeed: TCanvas;
var
  C: TCanvas;
  X, Y: LongInt;
  Dx, Dy, A, Ca, Sa, U, V: Double;
  Star: array[0..3, 0..1] of LongInt = ((4, 5), (27, 8), (27, 28), (4, 27));
begin
  C := TCanvas.Create;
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
  C.Line(8, 22, 23, 17);                      { борозенка зерна }
  C.Line(15, 17, 15, 7);                      { паросток }
  C.Line(15, 7, 11, 5);
  C.Line(15, 7, 19, 5);
  C.Line(11, 5, 11, 7);
  C.Line(19, 5, 19, 7);
  for Y := 0 to 3 do
  begin
    X := Star[Y][0];
    C.Line(X - 1, Star[Y][1], X + 1, Star[Y][1]);
    C.Line(X, Star[Y][1] - 1, X, Star[Y][1] + 1);   { зірочки }
  end;
  Result := C;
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
  C := TCanvas.Create;
  { ягоди — більші за перший варіант, щоб контур давав достатньо «чорнила» }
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
  C.Line(10, 13, 16, 6);
  C.Line(21, 17, 16, 6);
  C.Line(16, 6, 16, 3);
  { листок — двома дугами, щоб контур був щільніший }
  C.Line(16, 7, 20, 4);
  C.Line(20, 4, 25, 6);
  C.Line(25, 6, 26, 10);
  C.Line(26, 10, 22, 11);
  C.Line(22, 11, 17, 9);
  C.Line(17, 9, 16, 7);
  C.Line(18, 7, 22, 8);
  Result := C;
end;

function DrawDash: TCanvas;
var
  C: TCanvas;
  I, X, Y: LongInt;
  A: Double;
  Cx, Cy, R: Double;
begin
  C := TCanvas.Create;
  C.Rect(2, 3, 29, 28);                       { вікно щитка }
  C.InkRect(3, 4, 28, 7);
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
    C.Line(PyRound(Cx + (R - 3) * LmCos(A)), PyRound(Cy - (R - 3) * LmSin(A)),
      PyRound(Cx + R * LmCos(A)), PyRound(Cy - R * LmSin(A)));
    Inc(I, 45);
  end;
  C.Line(15, 24, 21, 14);                     { стрілка }
  C.InkRect(14, 23, 17, 25);                  { вісь }
  C.HLine(4, 27, 26);                         { нижня лінія }
  Result := C;
end;

function DrawInstaller: TCanvas;
var
  C: TCanvas;
  I: LongInt;
begin
  C := TCanvas.Create;
  C.Rect(2, 20, 29, 28);                      { корпус диска }
  C.InkRect(3, 21, 28, 22);                   { смуга }
  C.Hole[25][6] := True;                      { індикатор }
  C.Hole[25][7] := True;
  C.HLine(11, 26, 25);                        { щілина }
  C.InkRect(13, 3, 18, 11);                   { стебло стрілки вниз }
  for I := 0 to 7 do                          { наконечник }
    C.InkRect(8 + I, 12 + I, 23 - I, 12 + I);
  Result := C;
end;

{ --- дизеринг -------------------------------------------------------------- }

{ Тінь на столі: шахівниця праворуч-знизу на 2 пікселі від форми, лише на
  прозорому. }
function TableShadow(const C: TCanvas; const OutRows: TRows): TRows;
var
  X, Y, Sx, Sy: LongInt;
  Row: AnsiString;
begin
  Result := OutRows;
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
    Result[Y] := Row;
  end;
end;

{ Куляста заливка: світло згори-ліворуч, блік у світлій точці. }
function SphereMask(const Rows: TRows; const Blobs: TBlobArray;
  const Bias, LightSpot: Double): TRows;
var
  X, Y, B: LongInt;
  Cx, Cy, R, Dx, Dy, Nl, Rr, D: Double;
begin
  Result := Rows;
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
          Result[Y][X + 1] := '#'
        else
          Result[Y][X + 1] := '.';
      end;
  end;
end;

function Blob(const Cx, Cy, R: Double): TBlob;
begin
  Result.Cx := Cx;
  Result.Cy := Cy;
  Result.R := R;
end;

function DitherSettings: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawSettings;
  try
    SetLength(Blobs, 1);
    Blobs[0] := Blob(15.5, 15.5, 14.0);
    Result := TableShadow(C, SphereMask(C.Render, Blobs, 0.30, 0.24));
  finally
    C.Free;
  end;
end;

function DitherSeed: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawSeed;
  try
    SetLength(Blobs, 1);
    Blobs[0] := Blob(15.5, 20.0, 11.5);
    Result := TableShadow(C, SphereMask(C.Render, Blobs, 0.5, 0.24));
  finally
    C.Free;
  end;
end;

function DitherCherry: TRows;
var
  C: TCanvas;
  Blobs: TBlobArray;
begin
  C := DrawCherry;
  try
    SetLength(Blobs, 2);
    Blobs[0] := Blob(10.0, 20.0, 6.6);
    Blobs[1] := Blob(21.0, 23.0, 6.0);
    Result := TableShadow(C, SphereMask(C.Render, Blobs, 0.55, 0.24));
  finally
    C.Free;
  end;
end;

{ --- набори ---------------------------------------------------------------- }

{ Дизеринг додає об'єм лише цим формам; решта значків у змішаному наборі
  лишається пласкою. }
const
  DitherFlags: array[0..IconCount - 1] of Boolean =
    (False, True, False, True, False, False, True);

procedure BuildArtSets(out Arts, Dithered: TIconSet);
var
  C: TCanvas;
begin
  { порядок як у ICONS у gen_icons.py }
  Arts[0].Name := 'Командер';
  C := DrawCommander; Arts[0].Rows := C.Render; C.Free;
  Arts[1].Name := 'Налаштування';
  C := DrawSettings; Arts[1].Rows := C.Render; C.Free;
  Arts[2].Name := 'Диспетчер';
  C := DrawTaskMgr; Arts[2].Rows := C.Render; C.Free;
  Arts[3].Name := 'Зерно';
  C := DrawSeed; Arts[3].Rows := C.Render; C.Free;
  Arts[4].Name := 'Щиток';
  C := DrawDash; Arts[4].Rows := C.Render; C.Free;
  Arts[5].Name := 'Інсталятор';
  C := DrawInstaller; Arts[5].Rows := C.Render; C.Free;
  Arts[6].Name := 'Вишня';
  C := DrawCherry; Arts[6].Rows := C.Render; C.Free;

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
  try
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

    Result := '';
    for I := 0 to Lines.Count - 1 do
      Result := Result + Lines[I] + #10;
  finally
    Lines.Free;
  end;
end;

{ --- файли ----------------------------------------------------------------- }

function ReadRaw(const Path: AnsiString): AnsiString;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Result[1], Stream.Size);
  finally
    Stream.Free;
  end;
end;

procedure WriteRaw(const Path, Data: AnsiString);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Path, fmCreate);
  try
    if Length(Data) > 0 then
      Stream.WriteBuffer(Data[1], Length(Data));
  finally
    Stream.Free;
  end;
end;


function CheckGeneratedFile(const Path, Expected: AnsiString): Boolean;
var
  Current: AnsiString;
begin
  Result := False;
  if not FileExists(Path) then
    Exit;
  try
    Current := ReadRaw(Path);
    Result := Current = Expected;
  except
    Result := False;
  end;
end;

function FindProjectRoot(const StartDir: AnsiString): AnsiString;
var
  CurrentDir, ParentDir: AnsiString;
  I: LongInt;
begin
  Result := '';
  CurrentDir := ExpandFileName(StartDir);
  for I := 0 to 8 do
  begin
    if DirectoryExists(IncludeTrailingPathDelimiter(CurrentDir) + 'ui'
      + PathDelim + 'src') then
      Exit(CurrentDir);
    ParentDir := ExtractFileDir(CurrentDir);
    if (ParentDir = '') or (ParentDir = CurrentDir) then
      Break;
    CurrentDir := ParentDir;
  end;
end;

function ResolveDefaultIncludePath: AnsiString;
var
  RootDir: AnsiString;
begin
  RootDir := FindProjectRoot(GetCurrentDir);
  if RootDir = '' then
    RootDir := FindProjectRoot(ExtractFileDir(ExpandFileName(ParamStr(0))));
  if RootDir = '' then
    Exit(DefaultInc);
  Result := IncludeTrailingPathDelimiter(RootDir)
    + StringReplace(DefaultInc, '/', PathDelim, [rfReplaceAll]);
end;

{ --- PNG без графічної бібліотеки ----------------------------------------- }

procedure AppendByte(var Data: AnsiString; const Value: Byte);
var
  L: SizeInt;
begin
  L := Length(Data);
  SetLength(Data, L + 1);
  Data[L + 1] := AnsiChar(Value);
end;

procedure AppendBytes(var Data: AnsiString; const Value: AnsiString);
begin
  if Value <> '' then
    Data := Data + Value;
end;

procedure AppendU16LE(var Data: AnsiString; const Value: Word);
begin
  AppendByte(Data, Byte(Value and $FF));
  AppendByte(Data, Byte((Value shr 8) and $FF));
end;

procedure AppendU32BE(var Data: AnsiString; const Value: LongWord);
begin
  AppendByte(Data, Byte((Value shr 24) and $FF));
  AppendByte(Data, Byte((Value shr 16) and $FF));
  AppendByte(Data, Byte((Value shr 8) and $FF));
  AppendByte(Data, Byte(Value and $FF));
end;

function ReadU32BEAt(const Data: AnsiString; const Offset: SizeInt): LongWord;
begin
  Result := (LongWord(Ord(Data[Offset])) shl 24)
    or (LongWord(Ord(Data[Offset + 1])) shl 16)
    or (LongWord(Ord(Data[Offset + 2])) shl 8)
    or LongWord(Ord(Data[Offset + 3]));
end;

function PngCrc32(const Data: AnsiString): LongWord;
var
  I, Bit: SizeInt;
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
  Result := not C;
end;

function Adler32(const Data: AnsiString): LongWord;
const
  ModAdler = 65521;
var
  I: SizeInt;
  A, B: LongWord;
begin
  A := 1;
  B := 0;
  for I := 1 to Length(Data) do
  begin
    A := (A + LongWord(Ord(Data[I]))) mod ModAdler;
    B := (B + A) mod ModAdler;
  end;
  Result := (B shl 16) or A;
end;

procedure BuildStoredZlib(const Raw: AnsiString; out Compressed: AnsiString);
var
  Offset, BlockLength: SizeInt;
  IsFinal: Boolean;
begin
  { RFC 1950 zlib + RFC 1951 stored DEFLATE blocks: без зовнішньої бібліотеки. }
  Compressed := #$78#$01;
  Offset := 1;
  while Offset <= Length(Raw) do
  begin
    BlockLength := Length(Raw) - Offset + 1;
    if BlockLength > 65535 then
      BlockLength := 65535;
    IsFinal := Offset + BlockLength > Length(Raw);
    if IsFinal then
      AppendByte(Compressed, 1)
    else
      AppendByte(Compressed, 0);
    AppendU16LE(Compressed, Word(BlockLength));
    AppendU16LE(Compressed, Word(65535 - BlockLength));
    AppendBytes(Compressed, Copy(Raw, Offset, BlockLength));
    Inc(Offset, BlockLength);
  end;
  AppendU32BE(Compressed, Adler32(Raw));
end;

procedure AppendPngChunk(var Png: AnsiString; const Kind, Payload: AnsiString);
var
  CrcPayload: AnsiString;
begin
  AppendU32BE(Png, LongWord(Length(Payload)));
  CrcPayload := Kind + Payload;
  AppendBytes(Png, CrcPayload);
  AppendU32BE(Png, PngCrc32(CrcPayload));
end;

procedure WritePngPreview(const Path: AnsiString;
  const Arts, Dithered: TIconSet);
const
  Scale = 4;
  Background = 200;
var
  Width, Height, X, Y, G, I, Dx, Dy: LongInt;
  OriginX, OriginY, DestX, DestY, PixelPos, RowPos: SizeInt;
  Rows: TRows;
  Ch: AnsiChar;
  Raw, ZlibData, Png, Ihdr: AnsiString;
begin
  Width := (N + 2) * IconCount * Scale;
  Height := (N + 2) * Scale * 2;
  SetLength(Raw, (Width + 1) * Height);
  RowPos := 1;
  for Y := 0 to Height - 1 do
  begin
    Raw[RowPos] := #0;                    { PNG filter: None }
    Inc(RowPos);
    for X := 0 to Width - 1 do
    begin
      Raw[RowPos] := AnsiChar(Background);
      Inc(RowPos);
    end;
  end;

  for G := 0 to 1 do
    for I := 0 to IconCount - 1 do
    begin
      if G = 0 then
        Rows := Arts[I].Rows
      else
        Rows := Dithered[I].Rows;
      OriginX := I * (N + 2) * Scale;
      OriginY := G * (N + 2) * Scale;
      for Y := 0 to N - 1 do
        for X := 0 to N - 1 do
        begin
          Ch := Rows[Y][X + 1];
          if Ch = ' ' then
            Continue;
          if Ch = '#' then
            Ch := #0
          else
            Ch := #255;
          for Dy := 0 to Scale - 1 do
            for Dx := 0 to Scale - 1 do
            begin
              DestX := OriginX + (X + 1) * Scale + Dx;
              DestY := OriginY + (Y + 1) * Scale + Dy;
              PixelPos := DestY * (Width + 1) + DestX + 2;
              Raw[PixelPos] := Ch;
            end;
        end;
    end;

  BuildStoredZlib(Raw, ZlibData);
  Png := #$89'PNG'#13#10#$1A#10;
  Ihdr := '';
  AppendU32BE(Ihdr, LongWord(Width));
  AppendU32BE(Ihdr, LongWord(Height));
  AppendByte(Ihdr, 8);                    { bit depth }
  AppendByte(Ihdr, 0);                    { grayscale }
  AppendByte(Ihdr, 0);                    { compression }
  AppendByte(Ihdr, 0);                    { filter }
  AppendByte(Ihdr, 0);                    { no interlace }
  AppendPngChunk(Png, 'IHDR', Ihdr);
  AppendPngChunk(Png, 'IDAT', ZlibData);
  AppendPngChunk(Png, 'IEND', '');
  WriteRaw(Path, Png);
end;

function ValidatePng(const Path: AnsiString;
  const ExpectedWidth, ExpectedHeight: LongWord): Boolean;
var
  Data, Kind, CrcPayload: AnsiString;
  Offset: SizeInt;
  ChunkLength: LongWord;
  FirstChunk, SawIdat, SawIend: Boolean;
begin
  Result := False;
  try
    Data := ReadRaw(Path);
    if (Length(Data) < 8) or (Copy(Data, 1, 8) <> #$89'PNG'#13#10#$1A#10) then
      Exit;
    Offset := 9;
    FirstChunk := True;
    SawIdat := False;
    SawIend := False;
    while Offset <= Length(Data) do
    begin
      if Offset + 11 > Length(Data) then
        Exit;
      ChunkLength := ReadU32BEAt(Data, Offset);
      if ChunkLength > LongWord(Length(Data) - Offset - 11) then
        Exit;
      Kind := Copy(Data, Offset + 4, 4);
      CrcPayload := Copy(Data, Offset + 4, 4 + LongInt(ChunkLength));
      if PngCrc32(CrcPayload) <> ReadU32BEAt(Data, Offset + 8 + ChunkLength) then
        Exit;
      if FirstChunk then
      begin
        if (Kind <> 'IHDR') or (ChunkLength <> 13) then
          Exit;
        if (ReadU32BEAt(Data, Offset + 8) <> ExpectedWidth)
          or (ReadU32BEAt(Data, Offset + 12) <> ExpectedHeight)
          or (Ord(Data[Offset + 16]) <> 8)
          or (Ord(Data[Offset + 17]) <> 0)
          or (Ord(Data[Offset + 18]) <> 0)
          or (Ord(Data[Offset + 19]) <> 0)
          or (Ord(Data[Offset + 20]) <> 0) then
          Exit;
        FirstChunk := False;
      end
      else if Kind = 'IHDR' then
        Exit;

      if Kind = 'IDAT' then
        SawIdat := True;
      if Kind = 'IEND' then
      begin
        if (ChunkLength <> 0) or not SawIdat then
          Exit;
        SawIend := True;
        Inc(Offset, 12 + SizeInt(ChunkLength));
        if Offset <> Length(Data) + 1 then
          Exit;
        Break;
      end;
      Inc(Offset, 12 + SizeInt(ChunkLength));
    end;
    Result := (not FirstChunk) and SawIdat and SawIend;
  except
    Result := False;
  end;
end;

function RowsEqual(const LeftRows, RightRows: TRows): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to N - 1 do
    if LeftRows[I] <> RightRows[I] then
      Exit;
  Result := True;
end;

procedure SelfTestExpect(const Condition: Boolean; const Description: AnsiString;
  var Failures: LongInt);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'ICON-SELFTEST-FAIL: ', Description);
  end;
end;

function RunSelfTests(const Arts, Dithered: TIconSet;
  const Generated: AnsiString): Boolean;
const
  ExpectedNames: array[0..IconCount - 1] of AnsiString =
    ('Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Інсталятор', 'Вишня');
  ExpectedWidth = (N + 2) * IconCount * 4;
  ExpectedHeight = (N + 2) * 4 * 2;
var
  AgainArts, AgainDithered: TIconSet;
  I, X, Y, Failures: LongInt;
  ValidRows: Boolean;
  ExpectedFlags, Stale: AnsiString;
  TempInclude, TempPng: AnsiString;
begin
  Failures := 0;
  BuildArtSets(AgainArts, AgainDithered);
  SelfTestExpect(RenderSource(AgainArts, AgainDithered) = Generated,
    'повторна генерація має бути детермінованою', Failures);

  for I := 0 to IconCount - 1 do
  begin
    SelfTestExpect(Arts[I].Name = ExpectedNames[I],
      'порядок імен іконок: ' + IntToStr(I), Failures);
    SelfTestExpect(Dithered[I].Name = Arts[I].Name,
      'плоский і змішаний набори мають однакові імена', Failures);
    ValidRows := True;
    for Y := 0 to N - 1 do
    begin
      if Length(Arts[I].Rows[Y]) <> N then
        ValidRows := False;
      if Length(Dithered[I].Rows[Y]) <> N then
        ValidRows := False;
      for X := 1 to Length(Arts[I].Rows[Y]) do
        if not (Arts[I].Rows[Y][X] in ['#', '.', ' ']) then
          ValidRows := False;
      for X := 1 to Length(Dithered[I].Rows[Y]) do
        if not (Dithered[I].Rows[Y][X] in ['#', '.', ' ']) then
          ValidRows := False;
    end;
    SelfTestExpect(ValidRows,
      'кожна матриця мусить бути 32x32 з алфавітом # . пробіл: ' + Arts[I].Name,
      Failures);
    SelfTestExpect(DitherFlags[I] = (I in [1, 3, 6]),
      'дизеринг дозволено лише для Налаштувань, Зерна й Вишні', Failures);
    SelfTestExpect((not RowsEqual(Arts[I].Rows, Dithered[I].Rows)) = DitherFlags[I],
      'змішаний набір має змінювати лише об’ємні значки: ' + Arts[I].Name,
      Failures);
  end;

  ExpectedFlags := '';
  for I := 0 to IconCount - 1 do
  begin
    if I > 0 then
      ExpectedFlags := ExpectedFlags + ', ';
    if DitherFlags[I] then
      ExpectedFlags := ExpectedFlags + 'True'
    else
      ExpectedFlags := ExpectedFlags + 'False';
  end;
  SelfTestExpect(Pos('IconDitherEnabled: array[0..6] of Boolean = ('
    + ExpectedFlags + ');', Generated) > 0,
    'IconDitherEnabled має точно відбивати політику дизерингу', Failures);

  TempInclude := GetTempFileName(GetTempDir(False), 'wsm-icons-');
  TempPng := GetTempFileName(GetTempDir(False), 'wsm-icons-');
  try
    WriteRaw(TempInclude, Generated);
    SelfTestExpect(CheckGeneratedFile(TempInclude, Generated),
      '--check приймає точний include', Failures);
    Stale := Generated + '{ ручна зміна }' + #10;
    WriteRaw(TempInclude, Stale);
    SelfTestExpect(not CheckGeneratedFile(TempInclude, Generated),
      '--check відхиляє застарілий include', Failures);
    SelfTestExpect(ReadRaw(TempInclude) = Stale,
      '--check не перезаписує застарілий include', Failures);
    DeleteFile(TempInclude);
    SelfTestExpect(not CheckGeneratedFile(TempInclude, Generated),
      '--check відхиляє відсутній include', Failures);

    WritePngPreview(TempPng, Arts, Dithered);
    SelfTestExpect(ValidatePng(TempPng, ExpectedWidth, ExpectedHeight),
      'PNG має валідні IHDR/IDAT/IEND, CRC та очікувані розміри', Failures);
    if FileExists(TempPng) then
    begin
      Stale := ReadRaw(TempPng);
      if Length(Stale) > 0 then
      begin
        Stale[Length(Stale)] := AnsiChar(Ord(Stale[Length(Stale)]) xor 1);
        WriteRaw(TempPng, Stale);
        SelfTestExpect(not ValidatePng(TempPng, ExpectedWidth, ExpectedHeight),
          'PNG self-test відхиляє пошкоджений CRC', Failures);
      end
      else
        SelfTestExpect(False, 'PNG preview не може бути порожнім', Failures);
    end
    else
      SelfTestExpect(False, 'PNG preview має бути створений', Failures);
  except
    on E: Exception do
      SelfTestExpect(False, 'тимчасові файли або PNG self-test: ' + E.Message, Failures);
  end;
  if TempInclude <> '' then
    DeleteFile(TempInclude);
  if TempPng <> '' then
    DeleteFile(TempPng);

  Result := Failures = 0;
  if Result then
    WriteLn('ICON-GENERATOR-SELFTEST-PASS: 7x32x32, змішаний дизеринг, include CLI та PNG CRC');
end;

{ --- CLI ------------------------------------------------------------------- }

procedure Usage;
begin
  WriteLn('Використання: wsm-gen-icons [--check] [--inc=ШЛЯХ] [--png ШЛЯХ] [--selftest]');
  WriteLn('  --check      звірити include без створення або перезапису');
  WriteLn('  --inc=ШЛЯХ   куди записувати або що звіряти (типово шлях від кореня репозиторію)');
  WriteLn('  --png ШЛЯХ   записати PNG preview двох наборів 32x32');
  WriteLn('  --selftest   перевірити таблиці, політику дизерингу, CLI та PNG');
end;

var
  Check, SelfTest: Boolean;
  IncPath, PngPath, Generated, Arg: AnsiString;
  Arts, Dithered: TIconSet;
  I: LongInt;

begin
  Check := False;
  SelfTest := False;
  PngPath := '';
  IncPath := ResolveDefaultIncludePath;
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
    else if Copy(Arg, 1, 6) = '--inc=' then
      IncPath := Copy(Arg, 7, Length(Arg) - 6)
    else if Arg = '--png' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        WriteLn(StdErr, 'Після --png потрібен шлях до файлу.');
        Usage;
        Halt(2);
      end;
      PngPath := ParamStr(I);
    end
    else if Copy(Arg, 1, 6) = '--png=' then
      PngPath := Copy(Arg, 7, Length(Arg) - 6)
    else
    begin
      WriteLn(StdErr, 'Невідомий аргумент: ', Arg);
      Usage;
      Halt(2);
    end;
    Inc(I);
  end;
  if IncPath = '' then
    IncPath := ResolveDefaultIncludePath;

  BuildArtSets(Arts, Dithered);
  Generated := RenderSource(Arts, Dithered);

  if SelfTest then
  begin
    if RunSelfTests(Arts, Dithered, Generated) then
      Halt(0)
    else
      Halt(1);
  end;

  if Check then
  begin
    if not FileExists(IncPath) then
    begin
      WriteLn(StdErr, 'Не вдалося прочитати ', IncPath);
      Halt(1);
    end;
    if not CheckGeneratedFile(IncPath, Generated) then
    begin
      WriteLn(StdErr, IncPath, ' застарів або не читається; запустіть make icons');
      Halt(1);
    end;
    WriteLn('OK: ', IncPath, ' відповідає tools/pascal/wsm_gen_icons.pas');
  end
  else
  begin
    try
      WriteRaw(IncPath, Generated);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'Не вдалося записати ', IncPath, ': ', E.Message);
        Halt(1);
      end;
    end;
    WriteLn('Створено ', IncPath);
  end;

  if PngPath <> '' then
  begin
    try
      WritePngPreview(PngPath, Arts, Dithered);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'Не вдалося записати PNG ', PngPath, ': ', E.Message);
        Halt(1);
      end;
    end;
  end;
end.
