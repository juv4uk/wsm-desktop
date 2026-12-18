{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Explicit bridge from APCHXI/1 keyboard symbol identities to standard KOI8-U.
  APCHXI ordinals are keyboard coordinates, not text bytes. KOI8-U is the
  RFC 2319 table (Windows CP21866); this module maps only APCHXI's repertoire.
}
unit apchxi_koi8u;

{$mode objfpc}{$H-}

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

{ Convert an APCHXI/1 symbol identity to its exact KOI8-U byte.
  The result is fail-closed: no APCHXI symbol is approximated. }
function APCHXISymbolToKOI8UByte(ASymbol: TAPCHXISymbolId;
  out AByte: Byte): TAPCHXIKoi8UStatus;

{ Convert a KOI8-U byte only when it has an exact APCHXI/1 symbol identity.
  KOI8-U graphics and other characters outside APCHXI are rejected. }
function KOI8UByteToAPCHXISymbol(AByte: Byte;
  out ASymbol: TAPCHXISymbolId): TAPCHXIKoi8UStatus;

function APCHXIKoi8UStatusText(AStatus: TAPCHXIKoi8UStatus): ShortString;

implementation

const
  { Indexed by TAPCHXISymbolId ordinal / APCHXI keyboard coordinate.
    -1 means that the symbol is not representable in standard KOI8-U:
    APCHXI numero sign (U+2116, coordinate $23) and hryvnia sign
    (U+20B4, coordinate $40). All other 126 coordinates map exactly.
    Byte values are cross-checked against the system KOI8-U codec. }
  SymbolToByte: array[0..127] of SmallInt = (
      0,   1,   2,   3,   4,   5,   6,   7,
      8,   9,  10,  11,  12,  13,  14,  15,
     16,  17,  18,  19,  20,  21,  22,  23,
     24,  25,  26,  27,  28,  29,  30,  31,
     32,  33,  34,  -1,  59,  37,  63,  39,
     40,  41,  42,  43, 194,  45, 192,  46,
     48,  49,  50,  51,  52,  53,  54,  55,
     56,  57, 246, 214, 226,  61, 224,  44,
     -1, 230, 233, 243, 247, 245, 225, 240,
    242, 251, 239, 236, 228, 248, 244, 253,
    250, 234, 235, 182, 229, 231, 237, 227,
    254, 238, 241, 200, 173, 167,  58,  95,
    164, 198, 201, 211, 215, 213, 193, 208,
    210, 219, 207, 204, 196, 216, 212, 221,
    218, 202, 203, 166, 197, 199, 205, 195,
    222, 206, 209, 232, 189, 183, 180, 127
  );

function APCHXISymbolToKOI8UByte(ASymbol: TAPCHXISymbolId;
  out AByte: Byte): TAPCHXIKoi8UStatus;
var
  Index: LongInt;
  Value: SmallInt;
begin
  AByte := 0;
  Index := Ord(ASymbol);
  if (Index < Low(SymbolToByte)) or (Index > High(SymbolToByte)) then
    Exit(apchxiKoi8uInvalidSymbol);

  Value := SymbolToByte[Index];
  if Value < 0 then
    Exit(apchxiKoi8uUnrepresentable);

  AByte := Byte(Value);
  Result := apchxiKoi8uOK;
end;

function KOI8UByteToAPCHXISymbol(AByte: Byte;
  out ASymbol: TAPCHXISymbolId): TAPCHXIKoi8UStatus;
var
  I: LongInt;
begin
  ASymbol := apchxiNul;
  for I := Low(SymbolToByte) to High(SymbolToByte) do
    if SymbolToByte[I] = SmallInt(AByte) then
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
