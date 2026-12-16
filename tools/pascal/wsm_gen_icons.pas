{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Малює іконки 32x32 столу «Вишні» (ADR 0024) і пише ui/src/vy_icons_data.inc.
  Порт ui/tools/gen_icons.py на чистий FPC: та сама побудова семи іконок,
  той самий вивід, режим --check для раннерів. Без LCL.
  Власний малюнок: прості форми (прямокутники, лінії, коло).
  '#' чорний піксель, '.' білий, ' ' прозорий.
  Два набори: плоский (IconArt) і змішаний (IconArtDither): дизеринг лише для
  об'ємних форм (шестерня, зерно, ягоди); пласкі піктограми зберігають
  початкові пікселі.
  Запуск: wsm-gen-icons [--check] [--inc=ШЛЯХ] }

program wsm_gen_icons;

{$mode objfpc}{$H+}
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
  { Перший рядок .inc. Лишається дослівно як у gen_icons.py: файл еталонний і
    мусить збігатися байт-у-байт, тому напис не перейменовуємо. }
  HeaderLine =
    '{ Створено ui/tools/gen_icons.py, не правити вручну. ''#'' чорний, ''.'' білий, '' '' прозорий. }';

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

{ --- CLI ------------------------------------------------------------------- }

procedure Usage;
begin
  WriteLn('Використання: wsm-gen-icons [--check] [--inc=ШЛЯХ]');
  WriteLn('  --check      звірити наявний .inc, не змінюючи його');
  WriteLn('  --inc=ШЛЯХ   куди писати або що звіряти (типово ', DefaultInc, ')');
end;

var
  Check: Boolean;
  IncPath, Generated, Current: AnsiString;
  Arts, Dithered: TIconSet;
  Arg: AnsiString;
  I: LongInt;

begin
  Check := False;
  IncPath := DefaultInc;
  for I := 1 to ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--check' then
      Check := True
    else if Arg = '--help' then
    begin
      Usage;
      Halt(0);
    end
    else if Copy(Arg, 1, 6) = '--inc=' then
    begin
      IncPath := Copy(Arg, 7, Length(Arg) - 6);
    end
    else
    begin
      WriteLn(StdErr, 'Невідомий аргумент: ', Arg);
      Usage;
      Halt(2);
    end;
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
    try
      Current := ReadRaw(IncPath);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'Не вдалося прочитати ', IncPath, ': ', E.Message);
        Halt(1);
      end;
    end;
    if Current <> Generated then
    begin
      WriteLn(StdErr, IncPath, ' застарів; запустіть make icons');
      Halt(1);
    end;
    WriteLn('OK: ', IncPath, ' відповідає tools/pascal/wsm_gen_icons.pas');
  end
  else
  begin
    WriteRaw(IncPath, Generated);
    WriteLn('Створено ', IncPath);
  end;
end.
