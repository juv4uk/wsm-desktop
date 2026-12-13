{ SPDX-License-Identifier: LicenseRef-Volnist }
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

{$mode objfpc}{$H+}

interface

uses
  vy_region;

type
  TFrame = record
    Width, Height, Stride: LongInt;
    Bits: array of Byte;
    { Відсікання: коли ClipOn, пікселі поза областю Clip не змінюються. }
    ClipOn: Boolean;
    Clip: TRegion;
  end;

  { Візерунок 8x8: рядок = Y and 7, старший біт = X and 7 = 0. Прив'язаний до
    глобальних координат, тому при зсуві вікна візерунок не «пливе». }
  TPattern = array[0..7] of Byte;

const
  PatWhite: TPattern = (0, 0, 0, 0, 0, 0, 0, 0);
  PatBlack: TPattern = ($FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF);
  PatGray50: TPattern = ($AA, $55, $AA, $55, $AA, $55, $AA, $55);
  PatGray25: TPattern = ($88, $22, $88, $22, $88, $22, $88, $22);
  PatStripes: TPattern = ($FF, $00, $FF, $00, $FF, $00, $FF, $00);

procedure FrameInit(var F: TFrame; AWidth, AHeight: LongInt);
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
{ Малює спрайт із рядків: '#' чорний, '.' білий, пробіл прозорий. }
procedure DrawSprite(var F: TFrame; X, Y: LongInt; const Rows: array of string);

implementation

procedure FrameInit(var F: TFrame; AWidth, AHeight: LongInt);
begin
  if AWidth < 0 then AWidth := 0;
  if AHeight < 0 then AHeight := 0;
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
  D.Bits := Copy(S.Bits, 0, Length(S.Bits));
  D.ClipOn := False;
  SetLength(D.Clip, 0);
end;

function FrameGet(const F: TFrame; X, Y: LongInt): Boolean;
begin
  if (X < 0) or (Y < 0) or (X >= F.Width) or (Y >= F.Height) then
    Exit(False);
  Result := (F.Bits[Y * F.Stride + (X shr 3)] and ($80 shr (X and 7))) <> 0;
end;

procedure FrameSet(var F: TFrame; X, Y: LongInt; Black: Boolean);
var
  Index: LongInt;
  Mask: Byte;
begin
  if (X < 0) or (Y < 0) or (X >= F.Width) or (Y >= F.Height) then
    Exit;
  if F.ClipOn and (not RgnContains(F.Clip, X, Y)) then
    Exit;
  Index := Y * F.Stride + (X shr 3);
  Mask := $80 shr (X and 7);
  if Black then
    F.Bits[Index] := F.Bits[Index] or Mask
  else
    F.Bits[Index] := F.Bits[Index] and (not Mask);
end;

procedure FillRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; const P: TPattern);
var
  X, Y: LongInt;
begin
  if X1 < 0 then X1 := 0;
  if Y1 < 0 then Y1 := 0;
  if X2 > F.Width then X2 := F.Width;
  if Y2 > F.Height then Y2 := F.Height;
  for Y := Y1 to Y2 - 1 do
    for X := X1 to X2 - 1 do
      FrameSet(F, X, Y, ((P[Y and 7] shr (7 - (X and 7))) and 1) <> 0);
end;

procedure HLine(var F: TFrame; X1, X2, Y: LongInt; Black: Boolean);
var
  X: LongInt;
begin
  for X := X1 to X2 - 1 do
    FrameSet(F, X, Y, Black);
end;

procedure VLine(var F: TFrame; X, Y1, Y2: LongInt; Black: Boolean);
var
  Y: LongInt;
begin
  for Y := Y1 to Y2 - 1 do
    FrameSet(F, X, Y, Black);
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
