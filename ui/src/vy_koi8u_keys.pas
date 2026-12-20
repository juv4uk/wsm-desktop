{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розкладка укра╖нсько╖ клав╕атури в байтах KOI8-U.

  Це м╕ст м╕ж скан-кодом клав╕ш╕ та байтом, який система збер╕га╓ й
  показу╓. Кодування тут не вигадане: кожен байт узято з╕ стандартно╖
  таблиц╕ KOI8-U (RFC 2319, CP21866, IANA MIBenum 2088), а позиц╕╖
  клав╕ш - з розкладки ua(legacy) у xkb (X11). Перев╕рка зб╕гу - у
  самотест╕ ui/tests/vy_koi8u_keys_selftest.lpr.

  Байт 0 означа╓ "ця клав╕ша не да╓ л╕тери": розд╕лов╕ знаки, цифри й
  керуюч╕ клав╕ш╕ лишаються в ASCII, як ╕ належить KOI8-U (нижн╕ 128
  позиц╕й - ASCII identity). }
unit vy_koi8u_keys;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  { Найб╕льший скан-код, який нас ц╕кавить: дал╕ йдуть F-клав╕ш╕ й нав╕гац╕я. }
  Koi8uKeyMax = 63;

{ Байт KOI8-U для скан-коду в укра╖нськ╕й розкладц╕; 0 - не л╕тера. }
function Koi8uLetter(Code: LongInt; Shift: Boolean): Byte;

{ Чи ╓ байт л╕терою KOI8-U (верхня половина таблиц╕). }
function Koi8uIsLetterByte(Value: Byte): Boolean;

implementation

const
  { Мал╕ л╕тери за скан-кодами: ряд ЙЦУКЕН ╕ чотири укра╖нськ╕ л╕тери. }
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

  { Т╕ сам╕ клав╕ш╕ з Shift. }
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
