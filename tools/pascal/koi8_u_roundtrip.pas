{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ëÏÌÏ KOI8-U -> UTF-8 -> KOI8-U ÍÕÓÉÔØ ÚÂ¦ÇÔÉÓÑ, Á ÓÉÍ×ÏÌ ÐÏÚÁ
  ÔÁÂÌÉÃÅÀ - ÄÁÔÉ ConversionOk=False, Á ÎÅ ÔÉÈÕ Ð¦ÄÍ¦ÎÕ. }
program koi8_u_roundtrip;
{$mode objfpc}{$H-}
uses koi8_u;
var
  S, U, Back: RawByteString;
  Ok: Boolean;
begin
  S := #$A4#$A6#$AD#$AE;          { ¤ ¦ ­ U+045E }
  U := Koi8uToUtf8(S, Ok);
  if not Ok then begin WriteLn('FAIL: ËÏÄÕ×ÁÎÎÑ × UTF-8'); Halt(1); end;
  
  Back := Utf8ToKoi8u(U, Ok);
  if not Ok then begin WriteLn('FAIL: ÎÁÚÁÄ Õ KOI8-U'); Halt(1); end;
  if Back <> S then begin WriteLn('FAIL: Ú×ÏÒÏÔÎÅ ËÏÌÏ ÎÅ ÚÂ¦ÇÌÏÓØ'); Halt(1); end;
  { ÓÉÍ×ÏÌ ÐÏÚÁ KOI8-U: U+20AC (¤×ÒÏ) }
  Back := Utf8ToKoi8u(#$E2#$82#$AC, Ok);
  if Ok then begin WriteLn('FAIL: ¤×ÒÏ ÍÁÌÏ ÄÁÔÉ ConversionOk=False'); Halt(1); end;
  WriteLn('OK: ËÏÌÏ KOI8-U -> UTF-8 -> KOI8-U ÚÂ¦ÇÌÏÓØ, ÐÏÚÁ ÔÁÂÌÉÃÅÀ ÐÏÚÎÁÞÅÎÏ');
  Halt(0);
end.
