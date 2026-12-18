{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ òÏÚËÌÁÄËÁ ÕËÒÁ§ÎÓØËÏ§ ËÌÁ×¦ÁÔÕÒÉ × ÂÁÊÔÁÈ KOI8-U.

  ãÅ Í¦ÓÔ Í¦Ö ÓËÁÎ-ËÏÄÏÍ ËÌÁ×¦Û¦ ÔÁ ÂÁÊÔÏÍ, ÑËÉÊ ÓÉÓÔÅÍÁ ÚÂÅÒ¦ÇÁ¤ Ê
  ÐÏËÁÚÕ¤. ëÏÄÕ×ÁÎÎÑ ÔÕÔ ÎÅ ×ÉÇÁÄÁÎÅ: ËÏÖÅÎ ÂÁÊÔ ÕÚÑÔÏ Ú¦ ÓÔÁÎÄÁÒÔÎÏ§
  ÔÁÂÌÉÃ¦ KOI8-U (RFC 2319, CP21866, IANA MIBenum 2088), Á ÐÏÚÉÃ¦§
  ËÌÁ×¦Û - Ú ÒÏÚËÌÁÄËÉ ua(legacy) Õ xkb (X11). ðÅÒÅ×¦ÒËÁ ÚÂ¦ÇÕ - Õ
  ÓÁÍÏÔÅÓÔ¦ ui/tests/vy_koi8u_keys_selftest.lpr.

  âÁÊÔ 0 ÏÚÎÁÞÁ¤ "ÃÑ ËÌÁ×¦ÛÁ ÎÅ ÄÁ¤ Ì¦ÔÅÒÉ": ÒÏÚÄ¦ÌÏ×¦ ÚÎÁËÉ, ÃÉÆÒÉ Ê
  ËÅÒÕÀÞ¦ ËÌÁ×¦Û¦ ÌÉÛÁÀÔØÓÑ × ASCII, ÑË ¦ ÎÁÌÅÖÉÔØ KOI8-U (ÎÉÖÎ¦ 128
  ÐÏÚÉÃ¦Ê - ASCII identity). }
unit vy_koi8u_keys;

{$mode objfpc}{$H-}{$J-}

interface

const
  { îÁÊÂ¦ÌØÛÉÊ ÓËÁÎ-ËÏÄ, ÑËÉÊ ÎÁÓ Ã¦ËÁ×ÉÔØ: ÄÁÌ¦ ÊÄÕÔØ F-ËÌÁ×¦Û¦ Ê ÎÁ×¦ÇÁÃ¦Ñ. }
  Koi8uKeyMax = 63;

{ âÁÊÔ KOI8-U ÄÌÑ ÓËÁÎ-ËÏÄÕ × ÕËÒÁ§ÎÓØË¦Ê ÒÏÚËÌÁÄÃ¦; 0 - ÎÅ Ì¦ÔÅÒÁ. }
function Koi8uLetter(Code: LongInt; Shift: Boolean): Byte;

{ þÉ ¤ ÂÁÊÔ Ì¦ÔÅÒÏÀ KOI8-U (×ÅÒÈÎÑ ÐÏÌÏ×ÉÎÁ ÔÁÂÌÉÃ¦). }
function Koi8uIsLetterByte(Value: Byte): Boolean;

implementation

const
  { íÁÌ¦ Ì¦ÔÅÒÉ ÚÁ ÓËÁÎ-ËÏÄÁÍÉ: ÒÑÄ êãõëåî ¦ ÞÏÔÉÒÉ ÕËÒÁ§ÎÓØË¦ Ì¦ÔÅÒÉ. }
  LetterLower: array[0..Koi8uKeyMax] of Byte = (
    $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00,
    $CA, $C3, $D5, $CB, $C5, $CE, $C7, $DB,
    $DD, $DA, $C8, $A7, $00, $00, $C6, $A6,
    $D7, $C1, $D0, $D2, $CF, $CC, $C4, $D6,
    $A4, $00, $00, $AD, $D1, $DE, $D3, $CD,
    $C9, $D4, $D8, $C2, $C0, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00
  );

  { ô¦ ÓÁÍ¦ ËÌÁ×¦Û¦ Ú Shift. }
  LetterUpper: array[0..Koi8uKeyMax] of Byte = (
    $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00,
    $EA, $E3, $F5, $EB, $E5, $EE, $E7, $FB,
    $FD, $FA, $E8, $B7, $00, $00, $E6, $B6,
    $F7, $E1, $F0, $F2, $EF, $EC, $E4, $F6,
    $B4, $00, $00, $BD, $F1, $FE, $F3, $ED,
    $E9, $F4, $F8, $E2, $E0, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00
  );

function Koi8uLetter(Code: LongInt; Shift: Boolean): Byte;
begin
  if (Code < 0) or (Code > Koi8uKeyMax) then
    Exit(0);
  if Shift then
    Result := LetterUpper[Code]
  else
    Result := LetterLower[Code];
end;

function Koi8uIsLetterByte(Value: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to Koi8uKeyMax do
    if (LetterLower[I] = Value) or (LetterUpper[I] = Value) then
    begin
      Result := Value <> 0;
      Exit;
    end;
end;

end.
