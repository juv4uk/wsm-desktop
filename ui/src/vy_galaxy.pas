{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Фон столу: наша галактика (ADR 0021, 0022). Малю╓ться формулою для кожно╖ точки св╕ту, без
  картинок. Ст╕л завширшки 2·109 п╕ксел╕в ╕ це вся галактика: край диска (15,5 кпк) лежить
  на меж╕ столу, а центр у початку св╕ту, посередин╕ початкового екрана. Отже один п╕ксель
  "зблизька" це близько 3,2 а.о. (1 кпк = 64 516 129 п╕ксел╕в). Щоб бачити будову, ╓ р╕вн╕
  масштабу: Z в╕д 0 (1:1) до 21, де одна точка екрана це 2^Z п╕ксел╕в св╕ту, ╕ галактика
  займа╓ близько тисяч╕ точок.

  Це наближений малюнок за в╕домими параметрами, а не зн╕мок. Взято (огляд Bland-Hawthorn ╕
  Gerhard 2016 та п╕зн╕ш╕ роботи): Сонце за 8,2 кпк в╕д центру, п╕вдовжина перемички близько
  5 кпк п╕д кутом близько 30° до напрямку Сонце-центр, довжина масштабу диска близько 2,5 кпк.
  Кут нахилу рукав╕в (12°) ╕ напрямок ╖хньо╖ накрутки наближен╕. Магелланов╕ Хмари (близько 50
  ╕ 63 кпк) лежать за межею столу й не намальован╕.

  Ор╕╓нтац╕я: вид згори з п╕вн╕чного полюса Галактики, Сонце внизу, центр вище, обертання за
  годинниковою стр╕лкою, рукави в╕дстають.
}
unit vy_galaxy;

{$mode objfpc}{$H+}

interface

const
  PxPerKpc = 64516129;     { п╕ксел╕в св╕ту в к╕лопарсеку: край диска (15,5 кпк) це 109 }
  ViewMax = 1100000000;    { дал╕ центру огляду не пуска╓мо: трохи за кра╓м диска }
  ZoomMax = 21;            { найдальший р╕вень: галактика ≈ 1000 точок }
  ZoomHome = 10;           { домашн╕й р╕вень: одна точка екрана це 1024 п╕ксел╕ св╕ту }
  bgPattern = 0;
  bgGalaxy = 1;
  bgOrnament = 2;      { орнамент SENS (vy_ornament) }
  bgCalm = 3;          { св╕тле тло з р╕дкими крапками: типове }
  BgModeCount = 4;
  GalaxyLumMax: Double = 1.6; { representable ceiling of GalaxyLum }

var
  BgMode: LongInt = bgCalm;    { що малювати за столом }
  BgNegative: Boolean = False;

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;

{ Яскрав╕сть точки (0..1,6) у к╕лопарсеках в╕д центру: Right вправо на екран╕, Up вгору. }
function GalaxyLum(Right, Up: Double): Double;
{ Частка св╕тла, що злива╓ться в розмите сяйво на р╕вн╕ Z: зблизька зор╕ видно окремо,
  а розмитого св╕тла нема; в╕ддал╕к навпаки. 0..1. }
function GalaxyFog(Z: LongInt): Double;
{ Чи св╕титься точка екрана (GX, GY: номер кл╕тинки с╕тки р╕вня Z, св╕т це GX·2^Z):
  розмите сяйво впорядкованим дизерингом ╕ р╕дк╕ зор╕ далекого поля. }
function GalaxyLitAt(GX, GY: Int64; Z: LongInt): Boolean;

{ Точки для "Перейти до": куди дивитись (вправо й вгору, кпк) ╕ з яким масштабом. }
const
  GoCount = 3;
  GoNames: array[0..GoCount - 1] of string = (
    #$E3#$C5#$CE#$D4#$D2' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C9'', #$EB#$D2#$C1#$CA' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C9' ('#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE')', #$F0#$CF#$CC#$CF#$D6#$C5#$CE#$CE#$D1' '#$F3#$CF#$CE#$C3#$D1'');
  GoRight: array[0..GoCount - 1] of Double = (0, 15.5, 0);
  GoUp: array[0..GoCount - 1] of Double = (0, 0, -8.2);
  GoZoom: array[0..GoCount - 1] of LongInt = (21, 21, 13);

implementation

uses
  Math;

const
  BarAngle = 30 * Pi / 180;       { кут перемички до напрямку Сонце-центр }
  Pitch = 12 * Pi / 180;          { нахил рукав╕в: наближено }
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

function GalaxyLum(Right, Up: Double): Double;
var
  U, V, R, Th, A, B, Psi, Arm, Cut, Bulge, Bar, Disk: Double;
begin
  { система галактики: U в╕д Сонця до центру (вгору), V у напрямку обертання (вл╕во) }
  U := Up;
  V := -Right;
  R := Sqrt(U * U + V * V);
  Bulge := 1.25 * Exp(-(R * R) / (2 * 1.1 * 1.1));
  { перемичка: в╕сь в╕д ближнього к╕нця (U<0, V>0) до дальнього }
  A := U * (-Cos(BarAngle)) + V * Sin(BarAngle);
  B := -U * Sin(BarAngle) + V * (-Cos(BarAngle));
  Bar := 0.95 * Exp(-(Power(Abs(A) / (BarHalf * 0.85), 3.0) + Sqr(B / 0.8)));
  { рукави: чотири, логарифм╕чна сп╕раль, починаються б╕ля к╕нц╕в перемички }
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
  Result := Bulge + Bar + Disk;
  if Result > GalaxyLumMax then
    Result := GalaxyLumMax;
end;

function Hash(X, Y: Int64): LongWord;
var
  H: QWord;
begin
  H := QWord(X) * QWord($9E3779B97F4A7C15) xor QWord(Y) * QWord($C2B2AE3D27D4EB4F);
  H := (H xor (H shr 29)) * QWord($BF58476D1CE4E5B9);
  H := (H xor (H shr 32));
  Result := LongWord(H and $FFFFFFFF);
end;

function GalaxyFog(Z: LongInt): Double;
begin
  Result := Smooth(6, 16, Z);
end;

function GalaxyLitAt(GX, GY: Int64; Z: LongInt): Boolean;
var
  Lum, Thr, P, Dif: Double;
  W, WX, WY: Int64;
begin
  W := Int64(1) shl Z;
  WX := GX * W;
  WY := GY * W;
  Lum := GalaxyLum(WX / PxPerKpc, -WY / PxPerKpc);
  Dif := Power(Max(0.0, Lum), 1.05) * GalaxyFog(Z);
  Thr := (Bayer[GY and 7, GX and 7] + 0.5) / 64;
  Result := Dif > Thr;
  { р╕дк╕ зор╕ далекого поля: лише в╕ддал╕к, там вони зливаються з тлом }
  P := Smooth(13, 18, Z) * (0.0025 + 0.03 * Dif);
  if (Hash(GX + Z * 7919, GY) and $FFFFFF) < P * 16777216.0 then
    Result := not (Dif > 0.97);
end;

end.
