{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  îÅ×ÏÌÏÄ¦ÀÞÉÊ ÂÁÊÔÏ×ÉÊ ÚÒ¦Ú ×ÎÕÔÒ¦ÛÎØÏÇÏ ÔÅËÓÔÕ ÷ÉÛÎ¦.

  KOI8-U - ÏÄÎÏÂÁÊÔÏ×Å ËÏÄÕ×ÁÎÎÑ: ÏÄÉÎ ÂÁÊÔ ¤ ÏÄÎ¦¤À ÔÅËÓÔÏ×ÏÀ ÐÏÚÉÃ¦¤À.
  TKoi8UText ÏÐÉÓÕ¤ ×ÖÅ ÚÁËÏÄÏ×ÁÎÉÊ ÂÕÆÅÒ KOI8-U; ×¦Î îå ×ÏÌÏÄ¦¤ ÐÁÍ'ÑÔÔÀ,
  ÎÅ ËÏÐ¦À¤ ¦ ÎÅ ÐÅÒÅËÏÄÏ×Õ¤ ÂÁÊÔ¦×. Data ÍÁ¤ ÚÁÌÉÛÁÔÉÓÑ ÞÉÎÎÉÍ ÐÒÏÔÑÇÏÍ
  ÕÓØÏÇÏ ÖÉÔÔÑ ÚÒ¦ÚÕ. ByteLength - Ë¦ÌØË¦ÓÔØ ÂÁÊÔ¦×/ÐÏÚÉÃ¦Ê; ¦ÎÄÅËÓÉ API
  ÎÕÌØÏ×¦.

  ôÁËÉÊ ÚÁÐÉÓ ÐÒÉÄÁÔÎÉÊ ÄÌÑ ÈÏÓÔÏ×Ï§ ÷ÉÛÎ¦ ÔÁ freestanding-ÑÄÒÁ: ÎÅÍÁ¤
  ËÅÒÏ×ÁÎÉÈ ÒÑÄË¦×, ÄÉÎÁÍ¦ÞÎÏ§ ÐÁÍ'ÑÔ¦, SysUtils, ËÌÁÓ¦×, ×ÉÎÑÔË¦× ÞÉ
  ÚÁÌÅÖÎÏÓÔ¦ ×¦Ä RTL. âÕÆÅÒ ×ÉÄ¦ÌÑ¤ ¦ Ú×¦ÌØÎÑ¤ ÊÏÇÏ ×ÌÁÓÎÉË.

  ¶ÄÅÎÔÉÞÎ¦ÓÔØ ÐÒÏÆ¦ÌÀ ÔÁ ÊÏÇÏ ÚÏ×Î¦ÛÎ¦ ÎÁÚ×É ×ÉÚÎÁÞÁ¤ wsm_text_profile.
  ôÁÂÌÉÃÑ Unicode<->KOI8-U ÔÁ ÁÄÁÐÔÅÒÉ ÚÏ×Î¦ÛÎ¦È UTF-8 ÆÏÒÍÁÔ¦× ÖÉ×ÕÔØ
  ÏËÒÅÍÏ; ÃÅÊ ÚÒ¦Ú ÐÒÁÃÀ¤ Ô¦ÌØËÉ Ú ÂÁÊÔÁÍÉ Ê ÎÅ ÓÔ×ÏÒÀ¤ ×ÌÁÓÎÏ§ ÔÁÂÌÉÃ¦.
}
unit vy_koi8u_text;

{$mode objfpc}{$H-}{$J-}

interface

type
  TKoi8UText = record
    Data: PByte;
    ByteLength: SizeInt;
    Capacity: SizeInt;
  end;

{ óÔ×ÏÒÀ¤ ÚÒ¦Ú ÎÁÄ ÎÁÑ×ÎÉÍ ÂÕÆÅÒÏÍ. False ÄÌÑ ÎÅËÏÒÅËÔÎÉÈ ÍÅÖ/×ËÁÚ¦×ÎÉËÁ;
  Õ ÒÁÚ¦ ×¦ÄÍÏ×É Value ÓËÉÄÁ¤ÔØÓÑ × ÐÏÒÏÖÎ¦Ê ÂÅÚÐÅÞÎÉÊ ÓÔÁÎ. }
function Koi8UTextInit(out Value: TKoi8UText; Buffer: PByte;
  ByteLength, Capacity: SizeInt): Boolean;
{ óËÉÄÁ¤ ÌÏÇ¦ÞÎÕ ÄÏ×ÖÉÎÕ, ÎÅ Ú×¦ÌØÎÑÀÞÉ ÂÕÆÅÒ. }
procedure Koi8UTextClear(var Value: TKoi8UText);
{ þÉÔÁ¤ ÂÁÊÔ ÚÁ ÎÕÌØÏ×ÉÍ ¦ÎÄÅËÓÏÍ. ðÒÉ ×¦ÄÍÏ×¦ ByteValue = 0. }
function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
{ äÏÄÁ¤ ÏÄÉÎ ÂÁÊÔ, ÑËÝÏ ×ÉÓÔÁÞÁ¤ Í¦ÓÔËÏÓÔ¦. False - ÓÔÁÎ ÎÅ ÚÍ¦ÎÅÎÏ. }
function Koi8UTextAppendByte(var Value: TKoi8UText;
  ByteValue: Byte): Boolean;
{ äÏÄÁ¤ ÂÁÊÔÉ ¦ÎÛÏÇÏ ÚÒ¦ÚÕ. Move ÄÏÐÕÓËÁ¤ ÐÅÒÅËÒÉÔÔÑ ÄÖÅÒÅÌÁ Ê ÐÒÉÊÍÁÞÁ. }
function Koi8UTextAppend(var Value: TKoi8UText;
  const Suffix: TKoi8UText): Boolean;
{ ðÏÂÁÊÔÎÅ ÐÏÒ¦×ÎÑÎÎÑ Ä×ÏÈ ÚÒ¦Ú¦×. îÅËÏÒÅËÔÎÉÊ ÚÒ¦Ú ÎÅ ÄÏÒ¦×ÎÀ¤ ÖÏÄÎÏÍÕ. }
function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;

implementation

function Koi8UTextValid(const Value: TKoi8UText): Boolean;
begin
  Result := (Value.ByteLength >= 0) and
    (Value.Capacity >= Value.ByteLength) and
    (Value.Capacity >= 0) and
    ((Value.Capacity = 0) or (Value.Data <> nil));
end;

function Koi8UTextInit(out Value: TKoi8UText; Buffer: PByte;
  ByteLength, Capacity: SizeInt): Boolean;
begin
  Value.Data := nil;
  Value.ByteLength := 0;
  Value.Capacity := 0;
  Result := False;
  if (ByteLength < 0) or (Capacity < 0) or
     (ByteLength > Capacity) or ((Capacity > 0) and (Buffer = nil)) then
    Exit;
  Value.Data := Buffer;
  Value.ByteLength := ByteLength;
  Value.Capacity := Capacity;
  Result := True;
end;

procedure Koi8UTextClear(var Value: TKoi8UText);
begin
  Value.ByteLength := 0;
end;

function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
begin
  ByteValue := 0;
  Result := Koi8UTextValid(Value) and
    (Index >= 0) and (Index < Value.ByteLength);
  if Result then
    ByteValue := Value.Data[Index];
end;

function Koi8UTextAppendByte(var Value: TKoi8UText;
  ByteValue: Byte): Boolean;
begin
  Result := False;
  if not Koi8UTextValid(Value) then
    Exit;
  if Value.ByteLength >= Value.Capacity then
    Exit;
  Value.Data[Value.ByteLength] := ByteValue;
  Inc(Value.ByteLength);
  Result := True;
end;

function Koi8UTextAppend(var Value: TKoi8UText;
  const Suffix: TKoi8UText): Boolean;
var
  OldLength: SizeInt;
begin
  Result := False;
  if (not Koi8UTextValid(Value)) or (not Koi8UTextValid(Suffix)) then
    Exit;
  if Suffix.ByteLength = 0 then
    Exit(True);
  if (Value.ByteLength > Value.Capacity - Suffix.ByteLength) or
     (Suffix.Data = nil) or (Value.Data = nil) then
    Exit;
  OldLength := Value.ByteLength;
  Move(Suffix.Data^, Value.Data[OldLength], Suffix.ByteLength);
  Value.ByteLength := OldLength + Suffix.ByteLength;
  Result := True;
end;

function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if (not Koi8UTextValid(Left)) or (not Koi8UTextValid(Right)) then
    Exit;
  if Left.ByteLength <> Right.ByteLength then
    Exit;
  for I := 0 to Left.ByteLength - 1 do
    if Left.Data[I] <> Right.Data[I] then
      Exit;
  Result := True;
end;

end.
