{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кадровий буфер 1 біт на піксель (віха M0 єдиної UI-системи WSM, #948).

  Формат (нормативний для M0):
    * піксель (X,Y): X зліва направо, Y зверху вниз, початок у лівому верхньому куті;
    * рядок займає Stride = (Width + 7) div 8 байтів, рядки йдуть підряд без проміжків;
    * у байті крайній ЛІВИЙ піксель лежить у СТАРШОМУ біті (як у PBM P4);
    * біт 1 = чорний піксель, біт 0 = білий; біти-заповнювачі в кінці рядка завжди 0.

  Усі операції цілочислові: жодних чисел з рухомою комою, тому кадр однаковий на
  будь-якому процесорі. Усе, що виходить за межі кадру, мовчки відсікається.
  Код написано з нуля; з коду, шрифтів чи ресурсів Apple нічого не взято.
}
unit vy_frame;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_region;

type
  TFrame = record
    Width, Height, Stride: LongInt;   { фізичні розміри, у пікселях екрана }
    Scale: LongInt;                   { фізичних пікселів на логічний: 1, 2, 4 }
    Bits: array of Byte;
    { Відсікання: коли ClipOn, пікселі поза областю Clip не змінюються. }
    ClipOn: Boolean;
    Clip: TRegion;
  end;

  { Візерунок 8x8: рядок = Y and 7, старший біт = X and 7 = 0. Прив'язаний до
    глобальних координат, тому при зсуві вікна візерунок не "пливе". }
  TPattern = array[0..7] of Byte;

const
  PatWhite: TPattern = (0, 0, 0, 0, 0, 0, 0, 0);
  PatBlack: TPattern = ($FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF);
  PatGray50: TPattern = ($AA, $55, $AA, $55, $AA, $55, $AA, $55);
  PatGray25: TPattern = ($88, $22, $88, $22, $88, $22, $88, $22);
  PatStripes: TPattern = ($FF, $00, $FF, $00, $FF, $00, $FF, $00);

{ Усі координати малювання логічні; кадр із Scale > 1 малює кожен логічний піксель блоком
  Scale x Scale, а візерунки лягають на фізичні пікселі (дрібніший сірий). }
procedure FrameInit(var F: TFrame; AWidth, AHeight: LongInt);
procedure FrameInitScaled(var F: TFrame; AWidth, AHeight, AScale: LongInt);
{ Логічні розміри кадру. }
function FrameW(const F: TFrame): LongInt;
function FrameH(const F: TFrame): LongInt;
{ Фізичний піксель (для виводу на екран і в файл). }
function FrameGetPhys(const F: TFrame; X, Y: LongInt): Boolean;
{ Ставить фізичний піксель; відсікання діє за логічним пікселем, у якому він лежить. }
procedure FrameSetPhys(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Справжня копія (присвоєння записів поділяє масив пікселів). }
procedure FrameClone(const S: TFrame; var D: TFrame);
function FrameGet(const F: TFrame; X, Y: LongInt): Boolean;
procedure FrameSet(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Заповнює прямокутник [X1,X2) x [Y1,Y2) візерунком. }
procedure FillRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; const P: TPattern);
{ Контур товщиною 1 піксель по краях прямокутника [X1,X2) x [Y1,Y2). }
procedure FrameRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
procedure HLine(var F: TFrame; X1, X2, Y: LongInt; Black: Boolean);
procedure VLine(var F: TFrame; X, Y1, Y2: LongInt; Black: Boolean);
{ Те саме, що FrameSet, але без відсікання по області, лише по межах кадру: для фону, де відсікання вже враховано. }
procedure FrameSetFast(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Лінія між центрами логічних пікселів (X1,Y1) і (X2,Y2): у кадрі x1 це піксельна пряма,
  у великому кадрі тонкий штрих із округлими кінцями. }
procedure LineF(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
{ Малює спрайт із рядків: '#' чорний, '.' білий, пробіл прозорий. }
procedure DrawSprite(var F: TFrame; X, Y: LongInt; const Rows: array of string);

implementation

uses
  Math;

procedure FrameInit(var F: TFrame; AWidth, AHeight: LongInt);
begin
  FrameInitScaled(F, AWidth, AHeight, 1);
end;

function FrameW(const F: TFrame): LongInt;
begin
  Result := F.Width div F.Scale;
end;

function FrameH(const F: TFrame): LongInt;
begin
  Result := F.Height div F.Scale;
end;

procedure FrameInitScaled(var F: TFrame; AWidth, AHeight, AScale: LongInt);
begin
  if AWidth < 0 then AWidth := 0;
  if AHeight < 0 then AHeight := 0;
  if AScale < 1 then AScale := 1;
  F.Scale := AScale;
  AWidth := AWidth * AScale;
  AHeight := AHeight * AScale;
  F.Width := AWidth;
  F.Height := AHeight;
  F.Stride := (AWidth + 7) div 8;
  F.ClipOn := False;
  SetLength(F.Clip, 0);
  SetLength(F.Bits, F.Stride * AHeight);
  if Length(F.Bits) > 0 then
    FillChar(F.Bits[0], Length(F.Bits), 0);
end;

procedure FrameClone(const S: TFrame; var D: TFrame);
begin
  D.Width := S.Width;
  D.Height := S.Height;
  D.Stride := S.Stride;
  D.Scale := S.Scale;
  D.Bits := Copy(S.Bits, 0, Length(S.Bits));
  D.ClipOn := False;
  SetLength(D.Clip, 0);
end;

function FrameGetPhys(const F: TFrame; X, Y: LongInt): Boolean;
begin
  if (X < 0) or (Y < 0) or (X >= F.Width) or (Y >= F.Height) then
    Exit(False);
  Result := (F.Bits[Y * F.Stride + (X shr 3)] and ($80 shr (X and 7))) <> 0;
end;

function FrameGet(const F: TFrame; X, Y: LongInt): Boolean;
begin
  Result := FrameGetPhys(F, X * F.Scale, Y * F.Scale);
end;

procedure PutPhys(var F: TFrame; X, Y: LongInt; Black: Boolean); forward;

procedure FrameSetPhys(var F: TFrame; X, Y: LongInt; Black: Boolean);
begin
  if (X < 0) or (Y < 0) or (X >= F.Width) or (Y >= F.Height) then
    Exit;
  if F.ClipOn and (not RgnContains(F.Clip, X div F.Scale, Y div F.Scale)) then
    Exit;
  PutPhys(F, X, Y, Black);
end;

procedure PutPhys(var F: TFrame; X, Y: LongInt; Black: Boolean);
var
  Index: LongInt;
  Mask: Byte;
begin
  Index := Y * F.Stride + (X shr 3);
  Mask := $80 shr (X and 7);
  if Black then
    F.Bits[Index] := F.Bits[Index] or Mask
  else
    F.Bits[Index] := F.Bits[Index] and (not Mask);
end;

procedure FrameSet(var F: TFrame; X, Y: LongInt; Black: Boolean);
var
  DX, DY: LongInt;
begin
  if (X < 0) or (Y < 0) or (X >= FrameW(F)) or (Y >= FrameH(F)) then
    Exit;
  if F.ClipOn and (not RgnContains(F.Clip, X, Y)) then
    Exit;
  if F.Scale = 1 then
    PutPhys(F, X, Y, Black)
  else
    for DY := 0 to F.Scale - 1 do
      for DX := 0 to F.Scale - 1 do
        PutPhys(F, X * F.Scale + DX, Y * F.Scale + DY, Black);
end;

procedure FillRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; const P: TPattern);
var
  X, Y, DX, DY, PX, PY: LongInt;
  Black: Boolean;
begin
  if X1 < 0 then X1 := 0;
  if Y1 < 0 then Y1 := 0;
  if X2 > FrameW(F) then X2 := FrameW(F);
  if Y2 > FrameH(F) then Y2 := FrameH(F);
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
    begin
      if F.ClipOn and (not RgnContains(F.Clip, X, Y)) then
        Continue;
      { Pattern coordinates belong to the logical canvas. Expand one logical bit
        to a uniform Scale x Scale physical block; sampling physical coordinates
        here made every even column repeat the same bit at Scale > 1. }
      Black := ((P[Y and 7] shr (7 - (X and 7))) and 1) <> 0;
      for DY := 0 to F.Scale - 1 do
        for DX := 0 to F.Scale - 1 do
        begin
          PX := X * F.Scale + DX;
          PY := Y * F.Scale + DY;
          PutPhys(F, PX, PY, Black);
        end;
    end;
end;

{ У великому кадрі лінія тонша за логічний піксель: товщина (Scale+1) div 2 фізичних пікселів,
  по центру логічного пікселя; кінці втягнуті на половину різниці, тож кути рамки сходяться
  впритул. }
function HairThick(const F: TFrame): LongInt;
begin
  Result := (F.Scale + 1) div 2;
end;

procedure PhysFill(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
var
  X, Y: LongInt;
begin
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
      FrameSetPhys(F, X, Y, Black);
end;

procedure FrameSetFast(var F: TFrame; X, Y: LongInt; Black: Boolean);
var
  DX, DY: LongInt;
begin
  if (X < 0) or (Y < 0) or (X >= FrameW(F)) or (Y >= FrameH(F)) then
    Exit;
  if F.Scale = 1 then
    PutPhys(F, X, Y, Black)
  else
    for DY := 0 to F.Scale - 1 do
      for DX := 0 to F.Scale - 1 do
        PutPhys(F, X * F.Scale + DX, Y * F.Scale + DY, Black);
end;

procedure HLine(var F: TFrame; X1, X2, Y: LongInt; Black: Boolean);
var
  X, T, Off: LongInt;
begin
  if (F.Scale > 1) and (X2 > X1) then
  begin
    T := HairThick(F);
    Off := (F.Scale - T) div 2;
    PhysFill(F, X1 * F.Scale + Off, Y * F.Scale + Off, X2 * F.Scale - Off, Y * F.Scale + Off + T, Black);
    Exit;
  end;
  for X := X1 to X2 - 1 do
    FrameSet(F, X, Y, Black);
end;

procedure VLine(var F: TFrame; X, Y1, Y2: LongInt; Black: Boolean);
var
  Y, T, Off: LongInt;
begin
  if (F.Scale > 1) and (Y2 > Y1) then
  begin
    T := HairThick(F);
    Off := (F.Scale - T) div 2;
    PhysFill(F, X * F.Scale + Off, Y1 * F.Scale + Off, X * F.Scale + Off + T, Y2 * F.Scale - Off, Black);
    Exit;
  end;
  for Y := Y1 to Y2 - 1 do
    FrameSet(F, X, Y, Black);
end;

procedure LineF(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
var
  N, I, PX, PY, X0, X9, Y0, Y9: LongInt;
  R, AX, AY, DX, DY, L2, T, QX, QY: Double;
begin
  if F.Scale <= 1 then
  begin
    N := Abs(X2 - X1);
    if Abs(Y2 - Y1) > N then
      N := Abs(Y2 - Y1);
    if N = 0 then
      FrameSet(F, X1, Y1, Black)
    else
      for I := 0 to N do
        FrameSet(F, X1 + Round((X2 - X1) * I / N), Y1 + Round((Y2 - Y1) * I / N), Black);
    Exit;
  end;
  R := HairThick(F) / 2;
  AX := (X1 + 0.5) * F.Scale;
  AY := (Y1 + 0.5) * F.Scale;
  DX := (X2 - X1) * F.Scale;
  DY := (Y2 - Y1) * F.Scale;
  L2 := DX * DX + DY * DY;
  X0 := Trunc(AX + Min(0, DX) - R - 1);
  X9 := Trunc(AX + Max(0, DX) + R + 1);
  Y0 := Trunc(AY + Min(0, DY) - R - 1);
  Y9 := Trunc(AY + Max(0, DY) + R + 1);
  for PY := Y0 to Y9 do
    for PX := X0 to X9 do
    begin
      if L2 = 0 then
        T := 0
      else
      begin
        T := ((PX + 0.5 - AX) * DX + (PY + 0.5 - AY) * DY) / L2;
        if T < 0 then T := 0;
        if T > 1 then T := 1;
      end;
      QX := AX + T * DX - (PX + 0.5);
      QY := AY + T * DY - (PY + 0.5);
      if QX * QX + QY * QY <= R * R then
        FrameSetPhys(F, PX, PY, Black);
    end;
end;

procedure FrameRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
begin
  if (X2 <= X1) or (Y2 <= Y1) then
    Exit;
  HLine(F, X1, X2, Y1, Black);
  HLine(F, X1, X2, Y2 - 1, Black);
  VLine(F, X1, Y1, Y2, Black);
  VLine(F, X2 - 1, Y1, Y2, Black);
end;

procedure DrawSprite(var F: TFrame; X, Y: LongInt; const Rows: array of string);
var
  Row, Col: LongInt;
  Ch: Char;
begin
  for Row := 0 to High(Rows) do
    for Col := 1 to Length(Rows[Row]) do
    begin
      Ch := Rows[Row][Col];
      if Ch = '#' then
        FrameSet(F, X + Col - 1, Y + Row, True)
      else if Ch = '.' then
        FrameSet(F, X + Col - 1, Y + Row, False);
    end;
end;

end.
