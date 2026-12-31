{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Цілочисельна модель фону галактики для штатного інтерфейсу.
  Координати — Q16 кілопарсеки, яскравість — тисячні частки.
  Ядро, перемичка й чотири вигнуті смуги рукавів — раціональні наближення;
  це детермінована графічна модель, не астрономічний вимір.
}
unit vy_galaxy;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  PxPerKpc = 64516129;
  ViewMax = 1100000000;
  ZoomMax = 21;
  ZoomHome = 10;
  GalaxyCoordOne = 65536;         { Q16: одиниця дорівнює 1 кпк }
  GalaxyLumMax = 1600;            { тисячні частки яскравості }
  bgPattern = 0;
  bgGalaxy = 1;
  bgOrnament = 2;
  bgCalm = 3;
  BgModeCount = 4;

var
  BgMode: LongInt = bgPattern;
  BgNegative: Boolean = False;

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;
{ Координата клітинки для від'ємних значень також округлюється вниз:
  це арифметичний зсув праворуч, незалежний від вбудованого SarInt64. }
function GalaxyCellCoordinate(Value: Int64; Shift: LongInt): Int64;
{ Right і Up — координати у Q16 кілопарсеках; результат — 0..1600. }
function GalaxyLum(Right, Up: Int64): LongInt;
{ Щільність зерна з базовим диском; результат — 0..1600. }
function GalaxySeedDensity(Right, Up: Int64): LongInt;
{ Значення 8x8 дизерингу Bayer у межах 0..63; період — 8 пікселів. }
function GalaxyBayerLevel(GX, GY: Int64): LongInt;
{ Частка туману у Q16: 0 на близькому масштабі, 65536 здалеку. }
function GalaxyFog(Z: LongInt): LongInt;
function GalaxyLitAt(GX, GY: Int64; Z: LongInt): Boolean;

{ Координати для «Перейти до» у тисячних кілопарсека. }
const
  GoCount = 3;
  GoNames: array[0..GoCount - 1] of string = (
    'Центр галактики', 'Край галактики (праворуч)', 'Положення Сонця');
  GoRight: array[0..GoCount - 1] of LongInt = (0, 15500, 0);
  GoUp: array[0..GoCount - 1] of LongInt = (0, 0, -8200);
  GoZoom: array[0..GoCount - 1] of LongInt = (21, 21, 13);

implementation

const
  Q16 = Int64(65536);
  Cos30Q16 = Int64(56756);
  Sin30Q16 = Int64(32768);
  CoreScaleQ16 = Int64(158597);    { 2 * 1.1^2 кпк }
  BarHalfAQ16 = Int64(278528);     { 4.25 кпк }
  BarHalfBQ16 = Int64(52429);      { 0.8 кпк }
  ArmStartR2Q16 = (32 * 32 * Q16) div 100; { 3.2^2 }
  ArmEndR2Q16 = (56 * 56 * Q16) div 100;  { 5.6^2 }
  ArmBandQ16 = Q16 div 2;          { ширина смуги 0.5 кпк }
  DiskStartR2Q16 = (143 * 143 * Q16) div 100; { 14.3^2 }
  DiskEndR2Q16 = (161 * 161 * Q16) div 100;   { 16.1^2 }

function GalaxyCellCoordinate(Value: Int64; Shift: LongInt): Int64;
begin
  if Shift <= 0 then
    Exit(Value);
  if Shift >= 64 then
  begin
    if Value < 0 then
      Exit(-1)
    else
      Exit(0);
  end;
  if Value < 0 then
    GalaxyCellCoordinate := not ((not Value) shr Shift)
  else
    GalaxyCellCoordinate := Value shr Shift;
end;

function MulQ16(A, B: Int64): Int64; inline;
begin
  MulQ16 := (A * B) div Q16;
end;

function Abs64(Value: Int64): Int64; inline;
begin
  if Value < 0 then
    Abs64 := -Value
  else
    Abs64 := Value;
end;

function Min64(A, B: Int64): Int64; inline;
begin
  if A < B then
    Min64 := A
  else
    Min64 := B;
end;

function SmoothQ16(A, B, X: Int64): Int64;
var
  T, T2: Int64;
begin
  if X <= A then
    Exit(0);
  if X >= B then
    Exit(Q16);
  T := ((X - A) * Q16) div (B - A);
  T2 := MulQ16(T, T);
  SmoothQ16 := MulQ16(T2, 3 * Q16 - 2 * T);
end;

{ Радіальний спад 1/(1+r²/3.5): результат у Q16. }
function GalaxyRadial(R2: Int64): Int64; inline;
begin
  GalaxyRadial := (Q16 * Q16) div (Q16 + MulQ16(R2, 18725));
end;

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;
begin
  BgApply := (Mode >= 0) and (Mode < BgModeCount);
  if BgApply then
  begin
    BgMode := Mode;
    BgNegative := Negative;
  end;
end;

function GalaxyLum(Right, Up: Int64): LongInt;
var
  U, V, R2, A, B, AScaled, BScaled: Int64;
  CoreX, CoreDen, CoreQ16: Int64;
  BarA2, BarA3, BarB2, BarExp, BarDen, BarQ16: Int64;
  Curvature, ArmDistance, ArmMask, DiskCut, Radial: Int64;
  DiskFactor, DiskQ16: Int64;
begin
  U := Up;
  V := -Right;
  R2 := MulQ16(U, U) + MulQ16(V, V);

  { Центральне ядро: раціональне наближення exp(-r²/(2*1.1²)). }
  CoreX := (R2 * Q16) div CoreScaleQ16;
  if CoreX >= 16 * Q16 then
    CoreQ16 := 0
  else
  begin
    CoreDen := Q16 + CoreX + MulQ16(CoreX, CoreX) div 2;
    CoreQ16 := (1250 * Q16 * Q16) div CoreDen;
  end;

  { Перемичка: повернуті координати й короткий раціональний спад. }
  A := -MulQ16(U, Cos30Q16) + MulQ16(V, Sin30Q16);
  B := -MulQ16(U, Sin30Q16) - MulQ16(V, Cos30Q16);
  AScaled := (Abs64(A) * Q16) div BarHalfAQ16;
  BScaled := (Abs64(B) * Q16) div BarHalfBQ16;
  BarA2 := MulQ16(AScaled, AScaled);
  BarA3 := MulQ16(BarA2, AScaled);
  BarB2 := MulQ16(BScaled, BScaled);
  BarExp := BarA3 + BarB2;
  if BarExp >= 16 * Q16 then
    BarQ16 := 0
  else
  begin
    BarDen := Q16 + BarExp + MulQ16(BarExp, BarExp) div 2;
    BarQ16 := (950 * Q16 * Q16) div BarDen;
  end;

  { Чотири вигнуті смуги: дві осі, кожна з двома боками кривизни r²/4. }
  Curvature := R2 div 4;
  ArmDistance := Min64(Abs64(2 * U - V - Curvature),
    Abs64(2 * U - V + Curvature));
  ArmDistance := Min64(ArmDistance,
    Abs64(2 * U + V - Curvature));
  ArmDistance := Min64(ArmDistance,
    Abs64(2 * U + V + Curvature));
  if ArmDistance >= ArmBandQ16 then
    ArmMask := 0
  else
    ArmMask := ((ArmBandQ16 - ArmDistance) * Q16) div ArmBandQ16;
  ArmMask := MulQ16(ArmMask,
    SmoothQ16(ArmStartR2Q16, ArmEndR2Q16, R2));

  { Диск згасає до краю; рукави додають яскравість лише всередині нього. }
  Radial := GalaxyRadial(R2);
  DiskFactor := 70 * Q16 + 1350 * ArmMask;
  DiskQ16 := MulQ16(Radial, DiskFactor);
  DiskCut := Q16 - SmoothQ16(DiskStartR2Q16, DiskEndR2Q16, R2);
  DiskQ16 := MulQ16(DiskQ16, DiskCut);

  GalaxyLum := LongInt((CoreQ16 + BarQ16 + DiskQ16) div Q16);
  if GalaxyLum > GalaxyLumMax then
    GalaxyLum := GalaxyLumMax;
end;

function GalaxySeedDensity(Right, Up: Int64): LongInt;
var
  R2, BaseQ16, Density: Int64;
begin
  R2 := MulQ16(Right, Right) + MulQ16(Up, Up);
  BaseQ16 := MulQ16(600 * Q16, GalaxyRadial(R2));
  Density := Int64(GalaxyLum(Right, Up)) + BaseQ16 div Q16;
  if Density > GalaxyLumMax then
    Density := GalaxyLumMax;
  GalaxySeedDensity := LongInt(Density);
end;

function GalaxyFog(Z: LongInt): LongInt;
begin
  GalaxyFog := LongInt(SmoothQ16(6 * Q16, 16 * Q16, Int64(Z) * Q16));
end;

{ Точна формула тієї самої матриці Bayer 8x8.
  Кожна пара бітів координат дає цифру base-4; три цифри формують 0..63.
  Жодного масиву чи індексованої сталої в образі ядра. }
function GalaxyBayerLevel(GX, GY: Int64): LongInt;
var
  X, Y, B0, B1, B2: Int64;
begin
  X := GX and 7;
  Y := GY and 7;
  B0 := ((X and 1) * 2 + (Y and 1) * 3) mod 4;
  B1 := (((X shr 1) and 1) * 2 + ((Y shr 1) and 1) * 3) mod 4;
  B2 := (((X shr 2) and 1) * 2 + ((Y shr 2) and 1) * 3) mod 4;
  GalaxyBayerLevel := LongInt((B0 shl 4) + (B1 shl 2) + B2);
end;

function Hash(X, Y: Int64): LongWord;
var
  H: QWord;
begin
  H := QWord(X) * QWord($9E3779B97F4A7C15) xor QWord(Y) * QWord($C2B2AE3D27D4EB4F);
  H := (H xor (H shr 29)) * QWord($BF58476D1CE4E5B9);
  H := (H xor (H shr 32));
  Hash := LongWord(H and $FFFFFFFF);
end;

function GalaxyLitAt(GX, GY: Int64; Z: LongInt): Boolean;
var
  W, WX, WY, Right, Up: Int64;
  Lum, Dif, Threshold, Probability: Int64;
begin
  GalaxyLitAt := False;
  if Z < 0 then
    Z := 0
  else if Z > ZoomMax then
    Z := ZoomMax;
  W := Int64(1) shl Z;
  WX := GX * W;
  WY := GY * W;
  Right := (WX * Q16) div PxPerKpc;
  Up := -(WY * Q16) div PxPerKpc;
  Lum := GalaxyLum(Right, Up);
  Dif := MulQ16((Lum * Q16) div 1000, GalaxyFog(Z));
  Threshold := (GalaxyBayerLevel(GX, GY) * 2 + 1) * 512;
  GalaxyLitAt := Dif > Threshold;

  { Поодинокі далекі зорі: імовірність 0.0025 + 0.03 * Dif. }
  Probability := MulQ16(SmoothQ16(13 * Q16, 18 * Q16, Int64(Z) * Q16),
    164 + MulQ16(1966, Dif));
  if (QWord(Hash(GX + Z * 7919, GY) and $FFFFFF) < QWord(Probability) * 256) then
    GalaxyLitAt := Dif <= 63570;
end;

end.
