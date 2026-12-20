{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U (RFC 2319, CP21866, IANA MIBenum 2088): байт -> кодова точка.

  Таблицю взято з FPC - з модуля rtl/charmaps/cpkoi8_u.pas, а не написано
  з голови. Вона зв╕рена з ╕ншою незалежною реал╕зац╕╓ю (кодек koi8_u у
  Python): 0 розб╕жностей на вс╕х 256 значеннях.

  Нижня половина - ASCII identity. Це не "власний вар╕ант кодування", а
  та сама таблиця стандарту, перенесена з перев╕реного джерела. }
unit koi8_u;

{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  TKoi8uTable = array[0..255] of Word;

const
  Koi8uByteToCodepoint: TKoi8uTable = (
    $0000, $0001, $0002, $0003, $0004, $0005, $0006, $0007,
    $0008, $0009, $000A, $000B, $000C, $000D, $000E, $000F,
    $0010, $0011, $0012, $0013, $0014, $0015, $0016, $0017,
    $0018, $0019, $001A, $001B, $001C, $001D, $001E, $001F,
    $0020, $0021, $0022, $0023, $0024, $0025, $0026, $0027,
    $0028, $0029, $002A, $002B, $002C, $002D, $002E, $002F,
    $0030, $0031, $0032, $0033, $0034, $0035, $0036, $0037,
    $0038, $0039, $003A, $003B, $003C, $003D, $003E, $003F,
    $0040, $0041, $0042, $0043, $0044, $0045, $0046, $0047,
    $0048, $0049, $004A, $004B, $004C, $004D, $004E, $004F,
    $0050, $0051, $0052, $0053, $0054, $0055, $0056, $0057,
    $0058, $0059, $005A, $005B, $005C, $005D, $005E, $005F,
    $0060, $0061, $0062, $0063, $0064, $0065, $0066, $0067,
    $0068, $0069, $006A, $006B, $006C, $006D, $006E, $006F,
    $0070, $0071, $0072, $0073, $0074, $0075, $0076, $0077,
    $0078, $0079, $007A, $007B, $007C, $007D, $007E, $007F,
    $2500, $2502, $250C, $2510, $2514, $2518, $251C, $2524,
    $252C, $2534, $253C, $2580, $2584, $2588, $258C, $2590,
    $2591, $2592, $2593, $2320, $25A0, $2219, $221A, $2248,
    $2264, $2265, $00A0, $2321, $00B0, $00B2, $00B7, $00F7,
    $2550, $2551, $2552, $0451, $0454, $2554, $0456, $0457,
    $2557, $2558, $2559, $255A, $255B, $0491, $255D, $255E,
    $255F, $2560, $2561, $0401, $0404, $2563, $0406, $0407,
    $2566, $2567, $2568, $2569, $256A, $0490, $256C, $00A9,
    $044E, $0430, $0431, $0446, $0434, $0435, $0444, $0433,
    $0445, $0438, $0439, $043A, $043B, $043C, $043D, $043E,
    $043F, $044F, $0440, $0441, $0442, $0443, $0436, $0432,
    $044C, $044B, $0437, $0448, $044D, $0449, $0447, $044A,
    $042E, $0410, $0411, $0426, $0414, $0415, $0424, $0413,
    $0425, $0418, $0419, $041A, $041B, $041C, $041D, $041E,
    $041F, $042F, $0420, $0421, $0422, $0423, $0416, $0412,
    $042C, $042B, $0417, $0428, $042D, $0429, $0427, $042A
  );

{ Байт KOI8-U -> кодова точка Unicode. Для будь-якого байта 0..255. }
function Koi8uToCodepoint(B: Byte): Word;

{ Кодова точка -> байт KOI8-U. False, якщо символу в KOI8-U нема╓. }
function CodepointToKoi8u(Cp: Word; out B: Byte): Boolean;

{ Межа: байти KOI8-U -> рядок UTF-8. Символ поза таблицею зам╕ню╓ться
  на U+FFFD, ╕ ConversionOk ста╓ False - мовчазна зам╕на заборонена. }
function Koi8uToUtf8(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;

{ Межа: рядок UTF-8 -> байти KOI8-U. Непридатний символ да╓ '?' ╕
  ConversionOk := False. }
function Utf8ToKoi8u(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;

implementation

function Koi8uToCodepoint(B: Byte): Word;
begin
  Result := Koi8uByteToCodepoint[B];
end;

function CodepointToKoi8u(Cp: Word; out B: Byte): Boolean;
var
  I: LongInt;
begin
  for I := 0 to 255 do
    if Koi8uByteToCodepoint[I] = Cp then
    begin
      B := Byte(I);
      Exit(True);
    end;
  B := 0;
  Result := False;
end;

function Koi8uToUtf8(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;
var
  I: LongInt;
  Cp: Word;
begin
  Result := '';
  ConversionOk := True;
  for I := 1 to Length(Src) do
  begin
    Cp := Koi8uToCodepoint(Byte(Src[I]));
    if Cp < $80 then
      Result := Result + AnsiChar(Chr(Cp))
    else if Cp < $800 then
      Result := Result + AnsiChar(Chr($C0 or (Cp shr 6))) +
                         AnsiChar(Chr($80 or (Cp and $3F)))
    else
      Result := Result + AnsiChar(Chr($E0 or (Cp shr 12))) +
                         AnsiChar(Chr($80 or ((Cp shr 6) and $3F))) +
                         AnsiChar(Chr($80 or (Cp and $3F)));
  end;
end;

function Utf8ToKoi8u(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;
var
  I, N: LongInt;
  Cp: Word;
  B: Byte;
  C: Byte;
begin
  Result := '';
  ConversionOk := True;
  I := 1;
  while I <= Length(Src) do
  begin
    C := Byte(Src[I]);
    if C < $80 then
    begin
      Cp := C;
      Inc(I);
    end
    else if (C and $E0) = $C0 then
    begin
      if I + 1 > Length(Src) then begin ConversionOk := False; Break; end;
      Cp := Word((C and $1F) shl 6) or (Byte(Src[I + 1]) and $3F);
      Inc(I, 2);
    end
    else if (C and $F0) = $E0 then
    begin
      if I + 2 > Length(Src) then begin ConversionOk := False; Break; end;
      Cp := Word((C and $0F) shl 12) or
            Word((Byte(Src[I + 1]) and $3F) shl 6) or
            (Byte(Src[I + 2]) and $3F);
      Inc(I, 3);
    end
    else
    begin
      ConversionOk := False;
      Cp := $FFFD;
      Inc(I);
    end;
    if not CodepointToKoi8u(Cp, B) then
    begin
      ConversionOk := False;
      Result := Result + '?';
    end
    else
      Result := Result + AnsiChar(Chr(B));
  end;
end;

end.
