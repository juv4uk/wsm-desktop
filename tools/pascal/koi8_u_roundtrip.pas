{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Коло KOI8-U -> UTF-8 -> KOI8-U мусить збігтися, а символ поза
  таблицею - дати ConversionOk=False, а не тиху підміну. }
program koi8_u_roundtrip;
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
uses koi8_u;
var
  S, U, Back: RawByteString;
  Ok: Boolean;
begin
  S := #$A4#$A6#$AD;             { українські літери: є, і, ґ }
  U := Koi8uToUtf8(S, Ok);
  if not Ok then begin WriteLn('FAIL: кодування в UTF-8'); Halt(1); end;
  
  Back := Utf8ToKoi8u(U, Ok);
  if not Ok then begin WriteLn('FAIL: назад у KOI8-U'); Halt(1); end;
  if Back <> S then begin WriteLn('FAIL: зворотне коло не збіглось'); Halt(1); end;
  { символ поза KOI8-U: U+20AC (євро) }
  Back := Utf8ToKoi8u(#$E2#$82#$AC, Ok);
  if Ok then begin WriteLn('FAIL: євро мало дати ConversionOk=False'); Halt(1); end;
  WriteLn('OK: коло KOI8-U -> UTF-8 -> KOI8-U збіглось, поза таблицею позначено');
  Halt(0);
end.
