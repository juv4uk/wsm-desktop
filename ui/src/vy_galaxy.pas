{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  æÏÎ ÓÔÏÌÕ: ÎÁÛÁ ÇÁÌÁËÔÉËÁ (ADR 0021, 0022). íÁÌÀ¤ÔØÓÑ ÆÏÒÍÕÌÏÀ ÄÌÑ ËÏÖÎÏ§ ÔÏÞËÉ Ó×¦ÔÕ, ÂÅÚ
  ËÁÒÔÉÎÏË. óÔ¦Ì ÚÁ×ÛÉÒÛËÉ 2ž10^9 Ð¦ËÓÅÌ¦× ¦ ÃÅ ×ÓÑ ÇÁÌÁËÔÉËÁ: ËÒÁÊ ÄÉÓËÁ (15,5 ËÐË) ÌÅÖÉÔØ
  ÎÁ ÍÅÖ¦ ÓÔÏÌÕ, Á ÃÅÎÔÒ Õ ÐÏÞÁÔËÕ Ó×¦ÔÕ, ÐÏÓÅÒÅÄÉÎ¦ ÐÏÞÁÔËÏ×ÏÇÏ ÅËÒÁÎÁ. ïÔÖÅ ÏÄÉÎ Ð¦ËÓÅÌØ
  "ÚÂÌÉÚØËÁ" ÃÅ ÂÌÉÚØËÏ 3,2 Á.Ï. (1 ËÐË = 64 516 129 Ð¦ËÓÅÌ¦×). ýÏÂ ÂÁÞÉÔÉ ÂÕÄÏ×Õ, ¤ Ò¦×Î¦
  ÍÁÓÛÔÁÂÕ: Z ×¦Ä 0 (1:1) ÄÏ 21, ÄÅ ÏÄÎÁ ÔÏÞËÁ ÅËÒÁÎÁ ÃÅ 2^Z Ð¦ËÓÅÌ¦× Ó×¦ÔÕ, ¦ ÇÁÌÁËÔÉËÁ
  ÚÁÊÍÁ¤ ÂÌÉÚØËÏ ÔÉÓÑÞ¦ ÔÏÞÏË.

  ãÅ ÎÁÂÌÉÖÅÎÉÊ ÍÁÌÀÎÏË ÚÁ ×¦ÄÏÍÉÍÉ ÐÁÒÁÍÅÔÒÁÍÉ, Á ÎÅ ÚÎ¦ÍÏË. ÷ÚÑÔÏ (ÏÇÌÑÄ Bland-Hawthorn ¦
  Gerhard 2016 ÔÁ Ð¦ÚÎ¦Û¦ ÒÏÂÏÔÉ): óÏÎÃÅ ÚÁ 8,2 ËÐË ×¦Ä ÃÅÎÔÒÕ, Ð¦×ÄÏ×ÖÉÎÁ ÐÅÒÅÍÉÞËÉ ÂÌÉÚØËÏ
  5 ËÐË Ð¦Ä ËÕÔÏÍ ÂÌÉÚØËÏ 30œ ÄÏ ÎÁÐÒÑÍËÕ óÏÎÃÅ-ÃÅÎÔÒ, ÄÏ×ÖÉÎÁ ÍÁÓÛÔÁÂÕ ÄÉÓËÁ ÂÌÉÚØËÏ 2,5 ËÐË.
  ëÕÔ ÎÁÈÉÌÕ ÒÕËÁ×¦× (12œ) ¦ ÎÁÐÒÑÍÏË §ÈÎØÏ§ ÎÁËÒÕÔËÉ ÎÁÂÌÉÖÅÎ¦. íÁÇÅÌÌÁÎÏ×¦ èÍÁÒÉ (ÂÌÉÚØËÏ 50
  ¦ 63 ËÐË) ÌÅÖÁÔØ ÚÁ ÍÅÖÅÀ ÓÔÏÌÕ Ê ÎÅ ÎÁÍÁÌØÏ×ÁÎ¦.

  ïÒ¦¤ÎÔÁÃ¦Ñ: ×ÉÄ ÚÇÏÒÉ Ú Ð¦×Î¦ÞÎÏÇÏ ÐÏÌÀÓÁ çÁÌÁËÔÉËÉ, óÏÎÃÅ ×ÎÉÚÕ, ÃÅÎÔÒ ×ÉÝÅ, ÏÂÅÒÔÁÎÎÑ ÚÁ
  ÇÏÄÉÎÎÉËÏ×ÏÀ ÓÔÒ¦ÌËÏÀ, ÒÕËÁ×É ×¦ÄÓÔÁÀÔØ.
}
unit vy_galaxy;

{$mode objfpc}{$H+}

interface

const
  PxPerKpc = 64516129;     { Ð¦ËÓÅÌ¦× Ó×¦ÔÕ × Ë¦ÌÏÐÁÒÓÅËÕ: ËÒÁÊ ÄÉÓËÁ (15,5 ËÐË) ÃÅ 10^9 }
  ViewMax = 1100000000;    { ÄÁÌ¦ ÃÅÎÔÒÕ ÏÇÌÑÄÕ ÎÅ ÐÕÓËÁ¤ÍÏ: ÔÒÏÈÉ ÚÁ ËÒÁ¤Í ÄÉÓËÁ }
  ZoomMax = 21;            { ÎÁÊÄÁÌØÛÉÊ Ò¦×ÅÎØ: ÇÁÌÁËÔÉËÁ — 1000 ÔÏÞÏË }
  ZoomHome = 10;           { ÄÏÍÁÛÎ¦Ê Ò¦×ÅÎØ: ÏÄÎÁ ÔÏÞËÁ ÅËÒÁÎÁ ÃÅ 1024 Ð¦ËÓÅÌ¦ Ó×¦ÔÕ }
  bgPattern = 0;
  bgGalaxy = 1;
  bgOrnament = 2;      { ÏÒÎÁÍÅÎÔ SENS (vy_ornament) }
  bgCalm = 3;          { Ó×¦ÔÌÅ ÔÌÏ Ú Ò¦ÄËÉÍÉ ËÒÁÐËÁÍÉ: ÔÉÐÏ×Å }
  BgModeCount = 4;
  GalaxyLumMax: Double = 1.6; { representable ceiling of GalaxyLum }

var
  BgMode: LongInt = bgCalm;    { ÝÏ ÍÁÌÀ×ÁÔÉ ÚÁ ÓÔÏÌÏÍ }
  BgNegative: Boolean = False;

function BgApply(Mode: LongInt; Negative: Boolean): Boolean;

{ ñÓËÒÁ×¦ÓÔØ ÔÏÞËÉ (0..1,6) Õ Ë¦ÌÏÐÁÒÓÅËÁÈ ×¦Ä ÃÅÎÔÒÕ: Right ×ÐÒÁ×Ï ÎÁ ÅËÒÁÎ¦, Up ×ÇÏÒÕ. }
function GalaxyLum(Right, Up: Double): Double;
{ þÁÓÔËÁ Ó×¦ÔÌÁ, ÝÏ ÚÌÉ×Á¤ÔØÓÑ × ÒÏÚÍÉÔÅ ÓÑÊ×Ï ÎÁ Ò¦×Î¦ Z: ÚÂÌÉÚØËÁ ÚÏÒ¦ ×ÉÄÎÏ ÏËÒÅÍÏ,
  Á ÒÏÚÍÉÔÏÇÏ Ó×¦ÔÌÁ ÎÅÍÁ; ×¦ÄÄÁÌ¦Ë ÎÁ×ÐÁËÉ. 0..1. }
function GalaxyFog(Z: LongInt): Double;
{ þÉ Ó×¦ÔÉÔØÓÑ ÔÏÞËÁ ÅËÒÁÎÁ (GX, GY: ÎÏÍÅÒ ËÌ¦ÔÉÎËÉ Ó¦ÔËÉ Ò¦×ÎÑ Z, Ó×¦Ô ÃÅ GXž2^Z):
  ÒÏÚÍÉÔÅ ÓÑÊ×Ï ×ÐÏÒÑÄËÏ×ÁÎÉÍ ÄÉÚÅÒÉÎÇÏÍ ¦ Ò¦ÄË¦ ÚÏÒ¦ ÄÁÌÅËÏÇÏ ÐÏÌÑ. }
function GalaxyLitAt(GX, GY: Int64; Z: LongInt): Boolean;

{ ôÏÞËÉ ÄÌÑ "ðÅÒÅÊÔÉ ÄÏ": ËÕÄÉ ÄÉ×ÉÔÉÓØ (×ÐÒÁ×Ï Ê ×ÇÏÒÕ, ËÐË) ¦ Ú ÑËÉÍ ÍÁÓÛÔÁÂÏÍ. }
const
  GoCount = 3;
  GoNames: array[0..GoCount - 1] of string = (
    'ãÅÎÔÒ ÇÁÌÁËÔÉËÉ', 'ëÒÁÊ ÇÁÌÁËÔÉËÉ (ÐÒÁ×ÏÒÕÞ)', 'ðÏÌÏÖÅÎÎÑ óÏÎÃÑ');
  GoRight: array[0..GoCount - 1] of Double = (0, 15.5, 0);
  GoUp: array[0..GoCount - 1] of Double = (0, 0, -8.2);
  GoZoom: array[0..GoCount - 1] of LongInt = (21, 21, 13);

implementation

uses
  Math;

const
  BarAngle = 30 * Pi / 180;       { ËÕÔ ÐÅÒÅÍÉÞËÉ ÄÏ ÎÁÐÒÑÍËÕ óÏÎÃÅ-ÃÅÎÔÒ }
  Pitch = 12 * Pi / 180;          { ÎÁÈÉÌ ÒÕËÁ×¦×: ÎÁÂÌÉÖÅÎÏ }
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
  { ÓÉÓÔÅÍÁ ÇÁÌÁËÔÉËÉ: U ×¦Ä óÏÎÃÑ ÄÏ ÃÅÎÔÒÕ (×ÇÏÒÕ), V Õ ÎÁÐÒÑÍËÕ ÏÂÅÒÔÁÎÎÑ (×Ì¦×Ï) }
  U := Up;
  V := -Right;
  R := Sqrt(U * U + V * V);
  Bulge := 1.25 * Exp(-(R * R) / (2 * 1.1 * 1.1));
  { ÐÅÒÅÍÉÞËÁ: ×¦ÓØ ×¦Ä ÂÌÉÖÎØÏÇÏ Ë¦ÎÃÑ (U<0, V>0) ÄÏ ÄÁÌØÎØÏÇÏ }
  A := U * (-Cos(BarAngle)) + V * Sin(BarAngle);
  B := -U * Sin(BarAngle) + V * (-Cos(BarAngle));
  Bar := 0.95 * Exp(-(Power(Abs(A) / (BarHalf * 0.85), 3.0) + Sqr(B / 0.8)));
  { ÒÕËÁ×É: ÞÏÔÉÒÉ, ÌÏÇÁÒÉÆÍ¦ÞÎÁ ÓÐ¦ÒÁÌØ, ÐÏÞÉÎÁÀÔØÓÑ Â¦ÌÑ Ë¦ÎÃ¦× ÐÅÒÅÍÉÞËÉ }
  Th := ArcTan2(V, U);
  if R < 0.01 then
    Arm := 0
  else
  begin
    Psi := Ln(R / 4.0) / Tan(Pitch);
    Arm := Max(0.0, (1 + Cos(4 * (Th - Psi) + 4.31)) / 2);   { ÏËÒÕÇÌÅÎÎÑ ÍÏÖÅ ÄÁÔÉ -1e-17 }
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
  { Ò¦ÄË¦ ÚÏÒ¦ ÄÁÌÅËÏÇÏ ÐÏÌÑ: ÌÉÛÅ ×¦ÄÄÁÌ¦Ë, ÔÁÍ ×ÏÎÉ ÚÌÉ×ÁÀÔØÓÑ Ú ÔÌÏÍ }
  P := Smooth(13, 18, Z) * (0.0025 + 0.03 * Dif);
  if (Hash(GX + Z * 7919, GY) and $FFFFFF) < P * 16777216.0 then
    Result := not (Dif > 0.97);
end;

end.
