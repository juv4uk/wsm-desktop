{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ôÁÂÌÉÃÑ KOI8-U Õ vy_text Ú×¦ÒÑ¤ÔØÓÑ Ú¦ ÛÔÁÔÎÉÍ ÐÁËÅÔÏÍ FPC, Á ÎÅ Ú
  ÐÅÒÅÐÉÓÁÎÉÍ ÒÕËÁÍÉ ÓÐÉÓËÏÍ: ÄÖÅÒÅÌÏ ¦ÓÔÉÎÉ - RTL unit cpkoi8_u
  (ËÏÄÏ×Á ÓÔÏÒ¦ÎËÁ 21866, CP21866 / RFC 2319). ñËÝÏ ÔÁÂÌÉÃÑ × vy_text
  ÒÏÚ¦ÊÄÅÔØÓÑ Ú FPC - ÃÅÊ ÓÁÍÏÔÅÓÔ ÕÐÁÄÅ, ¦ ÍÏ×ÞËÉ ÒÏÚ¦ÊÔÉÓÑ ÎÅ ×ÉÊÄÅ. }
program vy_text_koi8u_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, cpkoi8_u, fpwidestring, vy_text;

var
  B, Expected, Got, Fails: LongInt;
  S: RawByteString;
  U: UnicodeString;

procedure Fail(const What: string);
begin
  WriteLn('FAIL: ', What);
  Inc(Fails);
end;

begin
  Fails := 0;

  { îÉÖÎÑ ÐÏÌÏ×ÉÎÁ - ASCII identity, ¦ ÖÏÄÎÏÇÏ ×ÉÎÑÔËÕ. }
  for B := 0 to $7F do
  begin
    Got := Koi8UToUnicode(B);
    if Got <> B then
      Fail('ASCII identity ÄÌÑ ÂÁÊÔÁ $' + IntToHex(B, 2));
  end;

  { ÷ÅÒÈÎÑ ÐÏÌÏ×ÉÎÁ - Ò¦×ÎÏ ÔÅ, ÝÏ ÄÁ¤ cpkoi8_u Õ FPC. }
  for B := $80 to $FF do
  begin
    S := Chr(B);
    SetCodePage(S, 21866, False);
    U := S;
    if Length(U) = 1 then
      Expected := Ord(U[1])
    else
      Expected := -1;
    Got := Koi8UToUnicode(B);
    if Got <> Expected then
      Fail('ÂÁÊÔ $' + IntToHex(B, 2) + ': vy_text=' + IntToStr(Got) +
        ', FPC cpkoi8_u=' + IntToStr(Expected));
  end;

  { ðÏÚÁ Ä¦ÁÐÁÚÏÎÕ ÂÁÊÔÁ - ÚÁÍ¦ÎÁ, Á ÎÅ ÓÍ¦ÔÔÑ. }
  if Koi8UToUnicode(-1) <> $FFFD then
    Fail('×¦Ä''¤ÍÎÉÊ ÂÁÊÔ ÍÁ¤ ÄÁ×ÁÔÉ U+FFFD');
  if Koi8UToUnicode(256) <> $FFFD then
    Fail('ÂÁÊÔ 256 ÍÁ¤ ÄÁ×ÁÔÉ U+FFFD');

  if Fails <> 0 then
  begin
    WriteLn('vy_text KOI8-U selftest: ', Fails, ' ÚÂÏ§×');
    Halt(1);
  end;
  WriteLn('vy_text KOI8-U selftest: 256 ÂÁÊÔ¦× ÚÂ¦ÇÁÀÔØÓÑ Ú cpkoi8_u (FPC)');
end.
