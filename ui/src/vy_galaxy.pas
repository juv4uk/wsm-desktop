{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Цілочисельна модель галактики для штатного інтерфейсу.
  Координати GalaxyLum/GalaxySeedDensity — Q16 кілопарсеки;
  яскравість — тисячні частки, туман — Q16. Жодної Math або FPU.
  Це детермінована модель для малювання, не астрономічний вимір.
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
{ Right і Up — координати у Q16 кілопарсеках; результат — 0..1600. }
function GalaxyLum(Right, Up: Int64): LongInt;
{ Щільність для зерна з урахуванням основи диска; результат — 0..1600. }
function GalaxySeedDensity(Right, Up: Int64): LongInt;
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
  PiQ16 = Int64(205887);
  HalfPiQ16 = Int64(102944);
  TauQ16 = Int64(411775);
  Ln2Q16 = Int64(45426);
  Sin30Q16 = Int64(32768);
  Cos30Q16 = Int64(56756);
  Cot12Q16 = Int64(308327);
  Bayer: array[0..7, 0..7] of Byte = (
    (0, 32, 8, 40, 2, 34, 10, 42), (48, 16, 56, 24, 50, 18, 58, 26),
    (12, 44, 4, 36, 14, 46, 6, 38), (60, 28, 52, 20, 62, 30, 54, 22),
    (3, 35, 11, 43, 1, 33, 9, 41), (51, 19, 59, 27, 49, 17, 57, 25),
    (15, 47, 7, 39, 13, 45, 5, 37), (63, 31, 55, 23, 61, 29, 53, 21));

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

function IntegerSqrt(Value: QWord): QWord;
var
  Bit, Root: QWord;
begin
  Root := 0;
  Bit := QWord(1) shl 62;
  while Bit > Value do
    Bit := Bit shr 2;
  while Bit <> 0 do
  begin
    if Value >= Root + Bit then
    begin
      Value := Value - Root - Bit;
      Root := (Root shr 1) + Bit;
    end
    else
      Root := Root shr 1;
    Bit := Bit shr 2;
  end;
  IntegerSqrt := Root;
end;

function ExpNegQ16(X: Int64): Int64;
var
  T, T2, T3, T4, T5, T6, T7, V: Int64;
  I: LongInt;
begin
  if X <= 0 then
    Exit(Q16);
  if X >= 16 * Q16 then
    Exit(0);

  { exp(-X) = exp(-X/16)^16. Ряд до сьомого степеня для малої частки
    зменшує похибку до повторного піднесення чотирма квадратами. }
  T := X div 16;
  T2 := MulQ16(T, T);
  T3 := MulQ16(T2, T);
  T4 := MulQ16(T3, T);
  T5 := MulQ16(T4, T);
  T6 := MulQ16(T5, T);
  T7 := MulQ16(T6, T);
  V := Q16 - T + T2 div 2 - T3 div 6 + T4 div 24 -
    T5 div 120 + T6 div 720 - T7 div 5040;
  if V < 0 then
    V := 0;
  for I := 1 to 4 do
    V := MulQ16(V, V);
  ExpNegQ16 := V;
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

function LnQ16(Value: Int64): Int64;
var
  N, Fraction, Log2Value: Int64;
  Exponent, I: LongInt;
begin
  if Value <= 0 then
    Exit(-32 * Q16);
  N := Value;
  Exponent := 0;
  while N < Q16 do
  begin
    N := N shl 1;
    Dec(Exponent);
  end;
  while N >= 2 * Q16 do
  begin
    N := N shr 1;
    Inc(Exponent);
  end;
  Fraction := 0;
  for I := 1 to 16 do
  begin
    N := MulQ16(N, N);
    if N >= 2 * Q16 then
    begin
      N := N shr 1;
      Fraction := Fraction or (Int64(1) shl (16 - I));
    end;
  end;
  Log2Value := Int64(Exponent) * Q16 + Fraction;
  LnQ16 := MulQ16(Log2Value, Ln2Q16);
end;

function AtanUnitQ16(Ratio: Int64): Int64;
var
  Correction: Int64;
begin
  if Ratio <= 0 then
    Exit(0);
  if Ratio >= Q16 then
    Exit(HalfPiQ16 div 2);
  { Наближення atan(x) на [0,1], монотонне й без ділення на нуль. }
  Correction := MulQ16(17891, Q16 - Ratio);
  AtanUnitQ16 := MulQ16(Ratio, 51472 + Correction);
end;

function Atan2Q16(Y, X: Int64): Int64;
var
  AX, AY, A: Int64;
begin
  AX := Abs64(X);
  AY := Abs64(Y);
  if (AX = 0) and (AY = 0) then
    Exit(0);
  if AX = 0 then
  begin
    if Y > 0 then Exit(HalfPiQ16);
    Exit(-HalfPiQ16);
  end;
  if AY = 0 then
  begin
    if X < 0 then Exit(PiQ16);
    Exit(0);
  end;
  if AX >= AY then
    A := AtanUnitQ16((AY * Q16) div AX)
  else
    A := HalfPiQ16 - AtanUnitQ16((AX * Q16) div AY);
  if X < 0 then
    A := PiQ16 - A;
  if Y < 0 then
    A := -A;
  Atan2Q16 := A;
end;

function CosQ16(Angle: Int64): Int64;
var
  X, X2, X4, X6, X8, V, Sign: Int64;
begin
  Angle := Angle mod TauQ16;
  if Angle > PiQ16 then
    Dec(Angle, TauQ16)
  else if Angle < -PiQ16 then
    Inc(Angle, TauQ16);

  { Зводимо аргумент до [-pi/2, pi/2], де поліном Тейлора добре поводиться. }
  Sign := 1;
  if Angle > HalfPiQ16 then
  begin
    Angle := PiQ16 - Angle;
    Sign := -1;
  end
  else if Angle < -HalfPiQ16 then
  begin
    Angle := -PiQ16 - Angle;
    Sign := -1;
  end;

  X := Angle;
  X2 := MulQ16(X, X);
  X4 := MulQ16(X2, X2);
  X6 := MulQ16(X4, X2);
  X8 := MulQ16(X4, X4);
  V := Q16 - X2 div 2 + X4 div 24 - X6 div 720 + X8 div 40320;
  CosQ16 := Sign * V;
  if CosQ16 > Q16 then CosQ16 := Q16;
  if CosQ16 < -Q16 then CosQ16 := -Q16;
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
  U, V, R2, R, A, B, AScaled, BScaled: Int64;
  Bulge, Bar, Disk, Arm, Cut, Factor, Psi, Theta, Phase, Exponent: Int64;
  AngleArm: Int64;
begin
  U := Up;
  V := -Right;
  R2 := MulQ16(U, U) + MulQ16(V, V);
  R := IntegerSqrt(QWord(R2));

  { Центральне ядро. }
  Exponent := (R2 * Q16) div 158597;  { 2 * 1.1^2 }
  Bulge := MulQ16(81920, ExpNegQ16(Exponent));  { 1.25 }

  { Перемичка під кутом 30 градусів. }
  A := -MulQ16(U, Cos30Q16) + MulQ16(V, Sin30Q16);
  B := -MulQ16(U, Sin30Q16) - MulQ16(V, Cos30Q16);
  AScaled := (Abs64(A) * Q16) div 278528; { 4.25 кпк }
  BScaled := (Abs64(B) * Q16) div 52429;  { 0.8 кпк }
  Exponent := MulQ16(MulQ16(AScaled, AScaled), AScaled) +
    MulQ16(BScaled, BScaled);
  Bar := MulQ16(62259, ExpNegQ16(Exponent)); { 0.95 }

  { Чотири логарифмічні рукави з цілочисельним atan/ln/cos. }
  Arm := 0;
  if R > 655 then
  begin
    Theta := Atan2Q16(V, U);
    Psi := MulQ16(LnQ16((R * Q16) div (4 * Q16)), Cot12Q16);
    Phase := 4 * (Theta - Psi) + 282460; { фаза 4.31 радіана }
    AngleArm := (Q16 + CosQ16(Phase)) div 2;
    if AngleArm < 0 then
      AngleArm := 0;
    Arm := MulQ16(AngleArm, AngleArm);
    Arm := MulQ16(Arm, SmoothQ16(209715, 367002, R)); { 3.2..5.6 кпк }
  end;

  Cut := Q16 - SmoothQ16((143 * Q16) div 10, (161 * Q16) div 10, R);
  Factor := 4588 + MulQ16(88474, Arm); { 0.07 + 1.35 * Arm }
  Disk := MulQ16(MulQ16(ExpNegQ16((R * Q16) div 163840), Factor), Cut);
  GalaxyLum := LongInt((Bulge + Bar + Disk) * 1000 div Q16);
  if GalaxyLum > GalaxyLumMax then
    GalaxyLum := GalaxyLumMax;
end;

function GalaxySeedDensity(Right, Up: Int64): LongInt;
var
  R2, R, Base, LumQ: Int64;
begin
  R2 := MulQ16(Right, Right) + MulQ16(Up, Up);
  R := IntegerSqrt(QWord(R2));
  Base := MulQ16(39322, ExpNegQ16((R * Q16) div 163840)); { 0.6 * exp(-R/2.5) }
  LumQ := (Int64(GalaxyLum(Right, Up)) * Q16) div 1000 + Base;
  if LumQ > (GalaxyLumMax * Q16 div 1000) then
    LumQ := GalaxyLumMax * Q16 div 1000;
  GalaxySeedDensity := LongInt(LumQ * 1000 div Q16);
end;

function GalaxyFog(Z: LongInt): LongInt;
begin
  GalaxyFog := LongInt(SmoothQ16(6 * Q16, 16 * Q16, Int64(Z) * Q16));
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
  Threshold := (Int64(Bayer[GY and 7, GX and 7]) * 2 + 1) * 512;
  GalaxyLitAt := Dif > Threshold;

  { Поодинокі далекі зорі: імовірність 0.0025 + 0.03 * Dif. }
  Probability := MulQ16(SmoothQ16(13 * Q16, 18 * Q16, Int64(Z) * Q16),
    164 + MulQ16(1966, Dif));
  if (QWord(Hash(GX + Z * 7919, GY) and $FFFFFF) < QWord(Probability) * 256) then
    GalaxyLitAt := Dif <= 63570;
end;

end.
