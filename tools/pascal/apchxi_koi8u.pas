{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage 21866}
{
  APCHXI/1 symbol identities to KOI8-U boundary adapter.

  APCHXI ordinals are keyboard coordinates, not text bytes. This adapter
  first resolves the APCHXI symbol identity to its Unicode scalar, then asks
  the vendor Free Pascal RTL (cpkoi8_u + fpwidestring) for the KOI8-U byte.
  There is no local KOI8-U codepage table here.
}
unit apchxi_koi8u;

{$mode objfpc}{$H+}

interface

uses
  apchxi;

type
  TAPCHXIKoi8UStatus = (
    apchxiKoi8uOK,
    apchxiKoi8uInvalidSymbol,
    apchxiKoi8uUnrepresentable,
    apchxiKoi8uNoSymbol
  );

{ Convert an APCHXI/1 symbol identity to its exact KOI8-U byte using FPC RTL.
  No fallback/replacement is accepted. The result is fail-closed. }
function APCHXISymbolToKOI8UByte(ASymbol: TAPCHXISymbolId;
  out AByte: Byte): TAPCHXIKoi8UStatus;

{ Convert a KOI8-U byte through FPC RTL, then resolve only an exact
  APCHXI/1 symbol identity. Other KOI8-U characters are rejected. }
function KOI8UByteToAPCHXISymbol(AByte: Byte;
  out ASymbol: TAPCHXISymbolId): TAPCHXIKoi8UStatus;

function APCHXIKoi8UStatusText(AStatus: TAPCHXIKoi8UStatus): ShortString;

implementation

uses
  fpwidestring, cpkoi8_u;

type
  TKoi8UString = type AnsiString(21866);

const
  { Unicode identity of each APCHXI symbol, indexed by its APCHXI/1
    coordinate. This is not a KOI8-U byte table: the vendor FPC RTL performs
    all codepage conversion. The two entries U+2116 (No.) and U+20B4 (UAH)
    are valid APCHXI symbols but are not representable in KOI8-U. }
  SymbolCodePoint: array[0..127] of Cardinal = (
    $0000, $0001, $0002, $0003, $0004, $0005, $0006, $0007,
    $0008, $0009, $000A, $000B, $000C, $000D, $000E, $000F,
    $0010, $0011, $0012, $0013, $0014, $0015, $0016, $0017,
    $0018, $0019, $001A, $001B, $001C, $001D, $001E, $001F,
    $0020, $0021, $0022, $2116, $003B, $0025, $003F, $0027,
    $0028, $0029, $002A, $002B, $0431, $002D, $044E, $002E,
    $0030, $0031, $0032, $0033, $0034, $0035, $0036, $0037,
    $0038, $0039, $0416, $0436, $0411, $003D, $042E, $002C,
    $20B4, $0424, $042B, $0421, $0412, $0423, $0410, $041F,
    $0420, $0428, $041E, $041B, $0414, $042C, $0422, $0429,
    $0417, $0419, $041A, $0406, $0415, $0413, $041C, $0426,
    $0427, $041D, $042F, $0445, $0491, $0457, $003A, $005F,
    $0454, $0444, $044B, $0441, $0432, $0443, $0430, $043F,
    $0440, $0448, $043E, $043B, $0434, $044C, $0442, $0449,
    $0437, $0439, $043A, $0456, $0435, $0433, $043C, $0446,
    $0447, $043D, $044F, $0425, $0490, $0407, $0404, $007F
  );

function APCHXISymbolCodePoint(ASymbol: TAPCHXISymbolId;
  out ACodePoint: Cardinal): Boolean;
var
  Index: LongInt;
begin
  ACodePoint := 0;
  Index := Ord(ASymbol);
  if (Index < Low(SymbolCodePoint)) or
     (Index > High(SymbolCodePoint)) then
    Exit(False);
  ACodePoint := SymbolCodePoint[Index];
  Result := True;
end;

function UnicodeCodePointToKOI8UByte(ACodePoint: Cardinal;
  out AByte: Byte): Boolean;
var
  UnicodeText, RoundTrip: UnicodeString;
  Encoded: TKoi8UString;
begin
  AByte := 0;
  Result := False;
  if ACodePoint > $FFFF then
    Exit;

  SetLength(UnicodeText, 1);
  UnicodeText[1] := WideChar(ACodePoint);

  { The type carries CP21866, and cpkoi8_u registers the authoritative
    conversion with fpwidestring. Check a decode round-trip so an RTL
    replacement byte (for example '?') can never be mistaken for success. }
  SetMultiByteConversionCodePage(21866);
  Encoded := TKoi8UString(UnicodeText);
  if (StringCodePage(Encoded) <> 21866) or (Length(Encoded) <> 1) then
    Exit;

  RoundTrip := UnicodeString(Encoded);
  if (Length(RoundTrip) <> 1) or
     (Ord(RoundTrip[1]) <> ACodePoint) then
    Exit;

  AByte := Byte(Ord(Encoded[1]));
  Result := True;
end;

function KOI8UByteToUnicodeCodePoint(AByte: Byte;
  out ACodePoint: Cardinal): Boolean;
var
  Encoded: TKoi8UString;
  Decoded: UnicodeString;
begin
  ACodePoint := 0;
  SetLength(Encoded, 1);
  Encoded[1] := AnsiChar(AByte);
  if StringCodePage(Encoded) <> 21866 then
    Exit(False);

  SetMultiByteConversionCodePage(21866);
  Decoded := UnicodeString(Encoded);
  if Length(Decoded) <> 1 then
    Exit(False);

  ACodePoint := Ord(Decoded[1]);
  Result := True;
end;

function APCHXISymbolToKOI8UByte(ASymbol: TAPCHXISymbolId;
  out AByte: Byte): TAPCHXIKoi8UStatus;
var
  CodePoint: Cardinal;
begin
  AByte := 0;
  if not APCHXISymbolCodePoint(ASymbol, CodePoint) then
    Exit(apchxiKoi8uInvalidSymbol);

  if not UnicodeCodePointToKOI8UByte(CodePoint, AByte) then
    Exit(apchxiKoi8uUnrepresentable);

  Result := apchxiKoi8uOK;
end;

function KOI8UByteToAPCHXISymbol(AByte: Byte;
  out ASymbol: TAPCHXISymbolId): TAPCHXIKoi8UStatus;
var
  CodePoint: Cardinal;
  I: LongInt;
begin
  ASymbol := apchxiNul;
  if not KOI8UByteToUnicodeCodePoint(AByte, CodePoint) then
    Exit(apchxiKoi8uNoSymbol);

  for I := Low(SymbolCodePoint) to High(SymbolCodePoint) do
    if SymbolCodePoint[I] = CodePoint then
    begin
      ASymbol := TAPCHXISymbolId(I);
      Exit(apchxiKoi8uOK);
    end;

  Result := apchxiKoi8uNoSymbol;
end;

function APCHXIKoi8UStatusText(AStatus: TAPCHXIKoi8UStatus): ShortString;
begin
  case AStatus of
    apchxiKoi8uOK: Result := 'ok';
    apchxiKoi8uInvalidSymbol: Result := 'invalid-apchxi-symbol';
    apchxiKoi8uUnrepresentable: Result := 'unrepresentable-in-koi8-u';
    apchxiKoi8uNoSymbol: Result := 'no-apchxi-symbol';
  else
    Result := 'unknown-status';
  end;
end;

end.
