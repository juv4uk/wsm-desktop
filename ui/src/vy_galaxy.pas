{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Фон столу: наша галактика (ADR 0021). Малюється формулою для кожної точки світу, без
  картинок: центр галактики лежить у початку світу (посередині початкового екрана), далі
  перемичка, рукави, диск, гало, Магелланові Хмари й рідке поле зірок. Один піксель столу
  відповідає 1/ПксНаКпк кілопарсека.

  Це наближений малюнок за відомими параметрами, а не знімок. Взято (огляд Bland-Hawthorn і
  Gerhard 2016 та пізніші роботи): Сонце за 8,2 кпк від центру, півдовжина перемички близько
  5 кпк під кутом близько 30° до напрямку Сонце-центр, довжина масштабу диска близько 2,5 кпк,
  Велика Магелланова Хмара близько 50 кпк, Мала близько 63 кпк. Кут нахилу рукавів (12°) і
  напрямок їхньої накрутки наближені. Положення Хмар на екрані обчислено з їхніх галактичних
  координат і не перевірялось за каталогом у цьому проєкті.

  Орієнтація: вид згори з північного полюса Галактики, Сонце внизу, центр вище, обертання за
  годинниковою стрілкою, рукави відстають.
}
unit vy_galaxy;

{$mode objfpc}{$H+}

interface

const
  PxPerKpc = 26;          { 100 тисяч світлових років диска це близько 800 пікселів }
  bgPattern = 0;
  bgGalaxy = 1;
  BgModeCount = 2;
  BgViewCount = 2;        { позитив і негатив }

var
  BgMode: LongInt = 1;    { що малювати за столом }
  BgNegative: Boolean = False;

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;

{ Яскравість точки (0..1) у кілопарсеках від центру: Right вправо на екрані, Up вгору. }
function GalaxyLum(Right, Up: Double): Double;
{ Чи світиться піксель світу (WX, WY у пікселях від центру, Y вниз): ординарний дизеринг
  яскравості й рідкі зірки. Світиться = «зорі», тло темне. }
function GalaxyLit(WX, WY: LongInt): Boolean;
{ Точки призначення для «Перейти до»: куди дивитись (вправо й вгору, кпк). }
const
  GoCount = 5;
  GoNames: array[0..GoCount - 1] of string = (
    'Центр галактики', 'Край галактики (праворуч)', 'Положення Сонця',
    'Велика Магелланова Хмара', 'Мала Магелланова Хмара');
  GoRight: array[0..GoCount - 1] of Double = (0, 15.5, 0, 41.3, 37.9);
  GoUp: array[0..GoCount - 1] of Double = (0, 0, -8.2, -0.55, 16.2);

implementation

uses
  Math;

const
  BarAngle = 30 * Pi / 180;       { кут перемички до напрямку Сонце-центр }
  Pitch = 12 * Pi / 180;          { нахил рукавів: наближено }
  BarHalf = 5.0;
  DiskScale = 2.5;
  DiskEdge = 15.5;
  Bayer: array[0..7, 0..7] of Byte = (
    (0, 32, 8, 40, 2, 34, 10, 42), (48, 16, 56, 24, 50, 18, 58, 26),
    (12, 44, 4, 36, 14, 46, 6, 38), (60, 28, 52, 20, 62, 30, 54, 22),
    (3, 35, 11, 43, 1, 33, 9, 41), (51, 19, 59, 27, 49, 17, 57, 25),
    (15, 47, 7, 39, 13, 45, 5, 37), (63, 31, 55, 23, 61, 29, 53, 21));

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;
begin
  Result := (Mode >= 0) and (Mode < BgModeCount);
  if Result then
  begin
    BgMode := Mode;
    BgNegative := Negative;
  end;
end;

function Smooth(A, B, X: Double): Double;
var
  T: Double;
begin
  T := (X - A) / (B - A);
  if T < 0 then T := 0;
  if T > 1 then T := 1;
  Result := T * T * (3 - 2 * T);
end;

function Blob(DX, DY, S: Double): Double;
begin
  Result := Exp(-(DX * DX + DY * DY) / (2 * S * S));
end;

function GalaxyLum(Right, Up: Double): Double;
var
  U, V, R, Th, A, B, Psi, Arm, Cut, Bulge, Bar, Disk, Lmc, Smc: Double;
begin
  { система галактики: U від Сонця до центру (вгору), V у напрямку обертання (вліво) }
  U := Up;
  V := -Right;
  R := Sqrt(U * U + V * V);
  Bulge := 1.25 * Exp(-(R * R) / (2 * 1.1 * 1.1));
  { перемичка: вісь від ближнього кінця (U<0, V>0) до дальнього }
  A := U * (-Cos(BarAngle)) + V * Sin(BarAngle);
  B := -U * Sin(BarAngle) + V * (-Cos(BarAngle));
  Bar := 0.95 * Exp(-(Power(Abs(A) / (BarHalf * 0.85), 3.0) + Sqr(B / 0.8)));
  { рукави: чотири, логарифмічна спіраль, починаються біля кінців перемички }
  Th := ArcTan2(V, U);
  if R < 0.01 then
    Arm := 0
  else
  begin
    Psi := Ln(R / 4.0) / Tan(Pitch);
    Arm := Max(0.0, (1 + Cos(4 * (Th - Psi) + 4.31)) / 2);   { округлення може дати -1e-17 }
    Arm := Power(Arm, 2.2) * Smooth(3.2, 5.6, R);
  end;
  Cut := 1 - Smooth(DiskEdge - 1.2, DiskEdge + 0.6, R);
  Disk := 1.0 * Exp(-R / DiskScale) * (0.07 + 1.35 * Arm) * Cut;
  { Магелланові Хмари: центри з галактичних координат (див. заголовок) }
  Lmc := 0.9 * Blob(Right - 41.3, Up + 0.55, 0.9) + 0.3 * Blob(Right - 41.3, Up + 0.55, 1.7);
  Smc := 0.85 * Blob(Right - 37.9, Up - 16.2, 0.55) + 0.28 * Blob(Right - 37.9, Up - 16.2, 1.1);
  Result := Bulge + Bar + Disk + Lmc + Smc;
  if Result > 1.6 then
    Result := 1.6;
end;

function Hash(X, Y: LongInt): LongWord;
var
  H: QWord;
begin
  H := QWord(Int64(X)) * QWord($9E3779B97F4A7C15) xor QWord(Int64(Y)) * QWord($C2B2AE3D27D4EB4F);
  H := (H xor (H shr 29)) * QWord($BF58476D1CE4E5B9);
  H := (H xor (H shr 32));
  Result := LongWord(H and $FFFFFFFF);
end;

function GalaxyLit(WX, WY: LongInt): Boolean;
var
  Lum, Thr, P: Double;
  Rnd: LongWord;
begin
  Lum := GalaxyLum(WX / PxPerKpc, -WY / PxPerKpc);
  { сглажена яскравість з тоновою кривою: слабке поле майже темне, ядро щільне }
  Lum := Power(Max(0.0, Lum), 1.05);
  Thr := (Bayer[WY and 7, WX and 7] + 0.5) / 64;
  Result := Lum > Thr;
  { окремі зорі: скрізь рідко, густіше там, де світліше }
  Rnd := Hash(WX, WY);
  P := 0.0025 + 0.03 * Lum;
  if (Rnd and $FFFFFF) < P * 16777216.0 then
    Result := not (Lum > 0.97);       { у щільному ядрі зоря темна: інакше воно злипається }
end;

end.
