{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Коло KOI8-U -> UTF-8 -> KOI8-U мусить зб╕гтися, а символ поза
  таблицею - дати ConversionOk=False, а не тиху п╕дм╕ну. }
program koi8_u_roundtrip;
{$mode objfpc}{$H-}
uses koi8_u;
var
  S, U, Back: RawByteString;
  Ok: Boolean;
begin
  S := #$A4#$A6#$AD;             { укра╖нськ╕ л╕тери: ╓, ╕, ╜ }
  U := Koi8uToUtf8(S, Ok);
  if not Ok then begin WriteLn('FAIL: '#$CB#$CF#$C4#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7' UTF-8'); Halt(1); end;
  
  Back := Utf8ToKoi8u(U, Ok);
  if not Ok then begin WriteLn('FAIL: '#$CE#$C1#$DA#$C1#$C4' '#$D5' KOI8-U'); Halt(1); end;
  if Back <> S then begin WriteLn('FAIL: '#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C5' '#$CB#$CF#$CC#$CF' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$CC#$CF#$D3#$D8''); Halt(1); end;
  { символ поза KOI8-U: U+20AC (╓вро) }
  Back := Utf8ToKoi8u(#$E2#$82#$AC, Ok);
  if Ok then begin WriteLn('FAIL: '#$A4#$D7#$D2#$CF' '#$CD#$C1#$CC#$CF' '#$C4#$C1#$D4#$C9' ConversionOk=False'); Halt(1); end;
  WriteLn('OK: '#$CB#$CF#$CC#$CF' KOI8-U -> UTF-8 -> KOI8-U '#$DA#$C2#$A6#$C7#$CC#$CF#$D3#$D8', '#$D0#$CF#$DA#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF'');
  Halt(0);
end.
