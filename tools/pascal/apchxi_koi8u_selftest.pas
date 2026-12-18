{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program apchxi_koi8u_selftest;

{$mode objfpc}{$H+}
{$codepage 21866}

uses
  apchxi, apchxi_koi8u, fpwidestring, cpkoi8_u;

type
  TKoi8UString = type AnsiString(21866);

procedure Fail(const AName: ShortString);
begin
  WriteLn('FAIL ', AName);
  Halt(1);
end;

procedure Check(ACondition: Boolean; const AName: ShortString);
begin
  if not ACondition then
    Fail(AName);
  WriteLn('PASS ', AName);
end;

procedure CheckStatus(AActual, AExpected: TAPCHXIKoi8UStatus;
  const AName: ShortString);
begin
  if AActual <> AExpected then
  begin
    WriteLn('FAIL ', AName, ': expected ',
      APCHXIKoi8UStatusText(AExpected), ', got ',
      APCHXIKoi8UStatusText(AActual));
    Halt(1);
  end;
  WriteLn('PASS ', AName);
end;

const
  { Independent APCHXI identity oracle: Unicode scalar for each APCHXI
    coordinate. These are character identities, not KOI8-U byte values. }
  ExpectedCodePoint: array[0..127] of Cardinal = (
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

{ Encode the independent expected Unicode scalar through the vendor FPC
  implementation. Round-trip validation rejects any replacement fallback. }
function ReferenceKOI8UByte(ACodePoint: Cardinal; out AByte: Byte): Boolean;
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

procedure TestKoi8USourceLiteral;
var
  SourceText: TKoi8UString;
  UnicodeText: UnicodeString;
begin
  SourceText := 'ðÒÉ×¦Ô ½­';
  Check(StringCodePage(SourceText) = 21866,
    'KOI8-U source literal carries CP21866');
  Check(Length(SourceText) = 9,
    'ðÒÉ×¦Ô ½­ occupies nine KOI8-U bytes');
  UnicodeText := UnicodeString(SourceText);
  Check(Length(UnicodeText) = 9,
    'KOI8-U source literal decodes to nine Unicode scalars');
  Check(Ord(UnicodeText[1]) = $041F,
    'source literal begins with Ukrainian capital Pe');
  Check(Ord(UnicodeText[5]) = $0456,
    'source literal contains lowercase Ukrainian i');
  Check(Ord(UnicodeText[8]) = $0490,
    'source literal contains uppercase Ghe with upturn');
  Check(Ord(UnicodeText[9]) = $0491,
    'source literal contains lowercase Ghe with upturn');
end;

procedure TestAllAPCHXISymbols;
var
  I, Representable: LongInt;
  Actual, Expected: Byte;
  Symbol, Restored: TAPCHXISymbolId;
  Status: TAPCHXIKoi8UStatus;
  Seen: array[0..255] of Boolean;
  IsRepresentable: Boolean;
begin
  for I := 0 to High(Seen) do
    Seen[I] := False;

  Representable := 0;
  for I := 0 to 127 do
  begin
    Symbol := TAPCHXISymbolId(I);
    IsRepresentable := ReferenceKOI8UByte(ExpectedCodePoint[I], Expected);
    Status := APCHXISymbolToKOI8UByte(Symbol, Actual);

    if not IsRepresentable then
    begin
      CheckStatus(Status, apchxiKoi8uUnrepresentable,
        'APCHXI symbol absent from KOI8-U is refused');
      Check(Actual = 0, 'unrepresentable output byte is cleared');
      Continue;
    end;

    CheckStatus(Status, apchxiKoi8uOK,
      'APCHXI symbol converts through the FPC KOI8-U RTL');
    Check(Actual = Expected,
      'APCHXI symbol uses the independently expected Unicode identity');
    Check(not Seen[Actual], 'APCHXI to KOI8-U conversion is injective');
    Seen[Actual] := True;
    Inc(Representable);

    CheckStatus(KOI8UByteToAPCHXISymbol(Actual, Restored),
      apchxiKoi8uOK, 'converted KOI8-U byte resolves back to APCHXI');
    Check(Ord(Restored) = I, 'APCHXI and KOI8-U round-trip');
  end;

  Check(Representable = 126, '126 of 128 APCHXI symbols are representable');
  Check(ExpectedCodePoint[$23] = $2116, 'APCHXI coordinate 23 is numero');
  Check(ExpectedCodePoint[$40] = $20B4, 'APCHXI coordinate 40 is hryvnia');
end;

procedure TestRFC2319Anchors;
var
  Value: Byte;
  Symbol: TAPCHXISymbolId;
begin
  { RFC 2319's eight Ukrainian anchors, checked against the vendor FPC table.
    B4 is U+0404 (´); RFC verified erratum EID 4641 corrects Appendix A. }
  CheckStatus(APCHXISymbolToKOI8UByte(apchxiYeLower, Value),
    apchxiKoi8uOK, 'lowercase Ukrainian ie encodes');
  Check(Value = $A4, 'U+0454 -> A4');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiILower, Value),
    apchxiKoi8uOK, 'lowercase Ukrainian i encodes');
  Check(Value = $A6, 'U+0456 -> A6');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiYiLower, Value),
    apchxiKoi8uOK, 'lowercase Ukrainian yi encodes');
  Check(Value = $A7, 'U+0457 -> A7');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiGheWithUpturnLower, Value),
    apchxiKoi8uOK, 'lowercase Ukrainian ghe with upturn encodes');
  Check(Value = $AD, 'U+0491 -> AD');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiYeUpper, Value),
    apchxiKoi8uOK, 'uppercase Ukrainian ie encodes');
  Check(Value = $B4, 'U+0404 -> B4');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiIUpper, Value),
    apchxiKoi8uOK, 'uppercase Ukrainian i encodes');
  Check(Value = $B6, 'U+0406 -> B6');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiYiUpper, Value),
    apchxiKoi8uOK, 'uppercase Ukrainian yi encodes');
  Check(Value = $B7, 'U+0407 -> B7');

  CheckStatus(APCHXISymbolToKOI8UByte(apchxiGheWithUpturnUpper, Value),
    apchxiKoi8uOK, 'uppercase Ukrainian ghe with upturn encodes');
  Check(Value = $BD, 'U+0490 -> BD');

  CheckStatus(KOI8UByteToAPCHXISymbol($B4, Symbol),
    apchxiKoi8uOK, 'B4 decodes through FPC KOI8-U RTL');
  Check(Symbol = apchxiYeUpper,
    'B4 maps to U+0404 ´, not erroneous U+0403');
  CheckStatus(KOI8UByteToAPCHXISymbol($A4, Symbol),
    apchxiKoi8uOK, 'A4 decodes through FPC KOI8-U RTL');
  Check(Symbol = apchxiYeLower, 'A4 maps back to lowercase ¤');
end;

procedure TestAllKOI8UBytes;
var
  B, Represented: LongInt;
  Symbol: TAPCHXISymbolId;
  Back: Byte;
  Status: TAPCHXIKoi8UStatus;
begin
  Represented := 0;
  for B := 0 to 255 do
  begin
    Status := KOI8UByteToAPCHXISymbol(Byte(B), Symbol);
    if Status = apchxiKoi8uOK then
    begin
      Inc(Represented);
      CheckStatus(APCHXISymbolToKOI8UByte(Symbol, Back),
        apchxiKoi8uOK, 'represented KOI8-U byte converts back');
      Check(Back = Byte(B), 'represented byte round-trip');
    end
    else
    begin
      CheckStatus(Status, apchxiKoi8uNoSymbol,
        'KOI8-U codepoint outside APCHXI is rejected');
      Check(Symbol = apchxiNul, 'failed reverse conversion clears symbol');
    end;
  end;

  Check(Represented = 126, 'exactly 126 KOI8-U bytes belong to APCHXI');
end;

begin
  WriteLn('APCHXI/1 -> KOI8-U FPC RTL bridge self-test');
  TestKoi8USourceLiteral;
  TestAllAPCHXISymbols;
  TestRFC2319Anchors;
  TestAllKOI8UBytes;
  WriteLn('All APCHXI/KOI8-U bridge tests passed.');
end.
