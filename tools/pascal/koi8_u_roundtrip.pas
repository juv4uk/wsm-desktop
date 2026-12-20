{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Коло KOI8-U -> UTF-8 -> KOI8-U мусить зб╕гтися, а символ поза
  таблицею - дати ConversionOk=False, а не тиху п╕дм╕ну. }
program koi8_u_roundtrip;
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
uses koi8_u;
var
  S, U, Back: RawByteString;
  Ok: Boolean;
begin
  S := #$A4#$A6#$AD;             { укра╖нськ╕ л╕тери: ╓, ╕, ╜ }
  U := Koi8uToUtf8(S, Ok);
  if not Ok then begin WriteLn('FAIL: кодування в UTF-8'); Halt(1); end;
  
  Back := Utf8ToKoi8u(U, Ok);
  if not Ok then begin WriteLn('FAIL: назад у KOI8-U'); Halt(1); end;
  if Back <> S then begin WriteLn('FAIL: зворотне коло не зб╕глось'); Halt(1); end;
  { символ поза KOI8-U: U+20AC (╓вро) }
  Back := Utf8ToKoi8u(#$E2#$82#$AC, Ok);
  if Ok then begin WriteLn('FAIL: ╓вро мало дати ConversionOk=False'); Halt(1); end;
  WriteLn('OK: коло KOI8-U -> UTF-8 -> KOI8-U зб╕глось, поза таблицею позначено');
  Halt(0);
end.
