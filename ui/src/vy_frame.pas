{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кадровий буфер 1 б╕т на п╕ксель (в╕ха M0 ╓дино╖ UI-системи WSM, #948).

  Формат (нормативний для M0):
    * п╕ксель (X,Y): X зл╕ва направо, Y зверху вниз, початок у л╕вому верхньому кут╕;
    * рядок займа╓ Stride = (Width + 7) div 8 байт╕в, рядки йдуть п╕дряд без пром╕жк╕в;
    * у байт╕ крайн╕й Л╤ВИЙ п╕ксель лежить у СТАРШОМУ б╕т╕ (як у PBM P4);
    * б╕т 1 = чорний п╕ксель, б╕т 0 = б╕лий; б╕ти-заповнювач╕ в к╕нц╕ рядка завжди 0.

  Ус╕ операц╕╖ ц╕лочислов╕: жодних чисел з рухомою комою, тому кадр однаковий на
  будь-якому процесор╕. Усе, що виходить за меж╕ кадру, мовчки в╕дс╕ка╓ться.
  Код написано з нуля; з коду, шрифт╕в чи ресурс╕в Apple н╕чого не взято.
}
unit vy_frame;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_region;

type
  TFrame = record
    Width, Height, Stride: LongInt;   { ф╕зичн╕ розм╕ри, у п╕кселях екрана }
    Scale: LongInt;                   { ф╕зичних п╕ксел╕в на лог╕чний: 1, 2, 4 }
    Bits: array of Byte;
    { В╕дс╕кання: коли ClipOn, п╕ксел╕ поза областю Clip не зм╕нюються. }
    ClipOn: Boolean;
    Clip: TRegion;
  end;

  { В╕зерунок 8x8: рядок = Y and 7, старший б╕т = X and 7 = 0. Прив'язаний до
    глобальних координат, тому при зсув╕ в╕кна в╕зерунок не "пливе". }
  TPattern = array[0..7] of Byte;

const
  PatWhite: TPattern = (0, 0, 0, 0, 0, 0, 0, 0);
  PatBlack: TPattern = ($FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF);
  PatGray50: TPattern = ($AA, $55, $AA, $55, $AA, $55, $AA, $55);
  PatGray25: TPattern = ($88, $22, $88, $22, $88, $22, $88, $22);
  PatStripes: TPattern = ($FF, $00, $FF, $00, $FF, $00, $FF, $00);

{ Ус╕ координати малювання лог╕чн╕; кадр ╕з Scale > 1 малю╓ кожен лог╕чний п╕ксель блоком
  Scale x Scale, а в╕зерунки лягають на ф╕зичн╕ п╕ксел╕ (др╕бн╕ший с╕рий). }
procedure FrameInit(var F: TFrame; AWidth, AHeight: LongInt);
procedure FrameInitScaled(var F: TFrame; AWidth, AHeight, AScale: LongInt);
{ Лог╕чн╕ розм╕ри кадру. }
function FrameW(const F: TFrame): LongInt;
function FrameH(const F: TFrame): LongInt;
{ Ф╕зичний п╕ксель (для виводу на екран ╕ в файл). }
function FrameGetPhys(const F: TFrame; X, Y: LongInt): Boolean;
{ Ставить ф╕зичний п╕ксель; в╕дс╕кання д╕╓ за лог╕чним п╕кселем, у якому в╕н лежить. }
procedure FrameSetPhys(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Справжня коп╕я (присво╓ння запис╕в под╕ля╓ масив п╕ксел╕в). }
procedure FrameClone(const S: TFrame; var D: TFrame);
function FrameGet(const F: TFrame; X, Y: LongInt): Boolean;
procedure FrameSet(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Заповню╓ прямокутник [X1,X2) x [Y1,Y2) в╕зерунком. }
procedure FillRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; const P: TPattern);
{ Контур товщиною 1 п╕ксель по краях прямокутника [X1,X2) x [Y1,Y2). }
procedure FrameRect(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
procedure HLine(var F: TFrame; X1, X2, Y: LongInt; Black: Boolean);
procedure VLine(var F: TFrame; X, Y1, Y2: LongInt; Black: Boolean);
{ Те саме, що FrameSet, але без в╕дс╕кання по област╕, лише по межах кадру: для фону, де в╕дс╕кання вже враховано. }
procedure FrameSetFast(var F: TFrame; X, Y: LongInt; Black: Boolean);
{ Л╕н╕я м╕ж центрами лог╕чних п╕ксел╕в (X1,Y1) ╕ (X2,Y2): у кадр╕ x1 це п╕ксельна пряма,
  у великому кадр╕ тонкий штрих ╕з округлими к╕нцями. }
procedure LineF(var F: TFrame; X1, Y1, X2, Y2: LongInt; Black: Boolean);
{ Малю╓ спрайт ╕з рядк╕в: '#' чорний, '.' б╕лий, проб╕л прозорий. }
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
      for DY := 0 to F.Scale - 1 do
        for DX := 0 to F.Scale - 1 do
        begin
          PX := X * F.Scale + DX;
          PY := Y * F.Scale + DY;
          PutPhys(F, PX, PY, ((P[PY and 7] shr (7 - (PX and 7))) and 1) <> 0);
        end;
    end;
end;

{ У великому кадр╕ л╕н╕я тонша за лог╕чний п╕ксель: товщина (Scale+1) div 2 ф╕зичних п╕ксел╕в,
  по центру лог╕чного п╕кселя; к╕нц╕ втягнут╕ на половину р╕зниц╕, тож кути рамки сходяться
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
