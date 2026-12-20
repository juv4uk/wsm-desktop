{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Таблиця KOI8-U у vy_text зв╕ря╓ться з╕ штатним пакетом FPC, а не з
  переписаним руками списком: джерело ╕стини - RTL unit cpkoi8_u
  (кодова стор╕нка 21866, CP21866 / RFC 2319). Якщо таблиця в vy_text
  роз╕йдеться з FPC - цей самотест упаде, ╕ мовчки роз╕йтися не вийде. }
program vy_text_koi8u_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0;

  { Нижня половина - ASCII identity, ╕ жодного винятку. }
  for B := 0 to $7F do
  begin
    Got := Koi8UToUnicode(B);
    if Got <> B then
      Fail('ASCII identity для байта $' + IntToHex(B, 2));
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
      Fail('байт $' + IntToHex(B, 2) + ': vy_text=' + IntToStr(Got) +
        ', FPC cpkoi8_u=' + IntToStr(Expected));
  end;

  { Поза д╕апазону байта - зам╕на, а не см╕ття. }
  if Koi8UToUnicode(-1) <> $FFFD then
    Fail('в╕д''╓мний байт ма╓ давати U+FFFD');
  if Koi8UToUnicode(256) <> $FFFD then
    Fail('байт 256 ма╓ давати U+FFFD');

  if Fails <> 0 then
  begin
    WriteLn('vy_text KOI8-U selftest: ', Fails, ' збо╖в');
    Halt(1);
  end;
  WriteLn('vy_text KOI8-U selftest: 256 байт╕в зб╕гаються з cpkoi8_u (FPC)');
end.
