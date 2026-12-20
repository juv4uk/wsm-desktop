{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розкладка української клавіатури в байтах KOI8-U.

  Це міст між скан-кодом клавіші та байтом, який система зберігає й
  показує. Кодування тут не вигадане: кожен байт узято зі стандартної
  таблиці KOI8-U (RFC 2319, CP21866, IANA MIBenum 2088), а позиції
  клавіш - з розкладки ua(legacy) у xkb (X11). Перевірка збігу - у
  самотесті ui/tests/vy_koi8u_keys_selftest.lpr.

  Байт 0 означає "ця клавіша не дає літери": розділові знаки, цифри й
  керуючі клавіші лишаються в ASCII, як і належить KOI8-U (нижні 128
  позицій - ASCII identity). }
unit vy_koi8u_keys;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

const
  { Найбільший скан-код, який нас цікавить: далі йдуть F-клавіші й навігація. }
  Koi8uKeyMax = 63;

{ Байт KOI8-U для скан-коду в українській розкладці; 0 - не літера. }
function Koi8uLetter(Code: LongInt; Shift: Boolean): Byte;

{ Чи є байт літерою KOI8-U (верхня половина таблиці). }
function Koi8uIsLetterByte(Value: Byte): Boolean;

implementation

const
  { Малі літери за скан-кодами: ряд ЙЦУКЕН і чотири українські літери. }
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

  { Ті самі клавіші з Shift. }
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
