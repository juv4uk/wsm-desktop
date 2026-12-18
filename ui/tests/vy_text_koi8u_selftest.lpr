{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Таблиця KOI8-U у vy_text зв╕ря╓ться з╕ штатним пакетом FPC, а не з
  переписаним руками списком: джерело ╕стини - RTL unit cpkoi8_u
  (кодова стор╕нка 21866, CP21866 / RFC 2319). Якщо таблиця в vy_text
  роз╕йдеться з FPC - цей самотест упаде, ╕ мовчки роз╕йтися не вийде. }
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

  { Нижня половина - ASCII identity, ╕ жодного винятку. }
  for B := 0 to $7F do
  begin
    Got := Koi8UToUnicode(B);
    if Got <> B then
      Fail('ASCII identity '#$C4#$CC#$D1' '#$C2#$C1#$CA#$D4#$C1' $' + IntToHex(B, 2));
  end;

  { Верхня половина - р╕вно те, що да╓ cpkoi8_u у FPC. }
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
      Fail(#$C2#$C1#$CA#$D4' $' + IntToHex(B, 2) + ': vy_text=' + IntToStr(Got) +
        ', FPC cpkoi8_u=' + IntToStr(Expected));
  end;

  { Поза д╕апазону байта - зам╕на, а не см╕ття. }
  if Koi8UToUnicode(-1) <> $FFFD then
    Fail(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$CD#$C1#$A4' '#$C4#$C1#$D7#$C1#$D4#$C9' U+FFFD');
  if Koi8UToUnicode(256) <> $FFFD then
    Fail(#$C2#$C1#$CA#$D4' 256 '#$CD#$C1#$A4' '#$C4#$C1#$D7#$C1#$D4#$C9' U+FFFD');

  if Fails <> 0 then
  begin
    WriteLn('vy_text KOI8-U selftest: ', Fails, ' '#$DA#$C2#$CF#$A7#$D7'');
    Halt(1);
  end;
  WriteLn('vy_text KOI8-U selftest: 256 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' cpkoi8_u (FPC)');
end.
