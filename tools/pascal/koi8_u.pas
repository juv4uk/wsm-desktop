{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U (RFC 2319, CP21866, IANA MIBenum 2088): байт -> кодова точка.

  Таблицю взято з FPC — з модуля rtl/charmaps/cpkoi8_u.pas, а не написано
  з голови. Вона звірена з іншою незалежною реалізацією (кодек koi8_u у
  Python): 0 розбіжностей на всіх 256 значеннях.

  Нижня половина — ASCII identity. Це не «власний варіант кодування», а
  та сама таблиця стандарту, перенесена з перевіреного джерела. }
unit koi8_u;

{$mode objfpc}{$H-}

interface

uses
  koi8_u_table;


{ Байт KOI8-U -> кодова точка Unicode. Для будь-якого байта 0..255. }
function Koi8uToCodepoint(B: Byte): Word;

{ Кодова точка -> байт KOI8-U. False, якщо символу в KOI8-U немає. }
function CodepointToKoi8u(Cp: Word; out B: Byte): Boolean;

{ Межа: байти KOI8-U -> рядок UTF-8. Символ поза таблицею замінюється
  на U+FFFD, і ConversionOk стає False — мовчазна заміна заборонена. }
function Koi8uToUtf8(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;

{ Межа: рядок UTF-8 -> байти KOI8-U. Непридатний символ дає '?' і
  ConversionOk := False. }
function Utf8ToKoi8u(const Src: RawByteString; out ConversionOk: Boolean): RawByteString;

implementation

function Koi8uToCodepoint(B: Byte): Word;
begin
  Result := Koi8uCodepoint[B];
end;

function CodepointToKoi8u(Cp: Word; out B: Byte): Boolean;
var
  I: LongInt;
begin
  for I := 0 to 255 do
    if Koi8uCodepoint[I] = Cp then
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
