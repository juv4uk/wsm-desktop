{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program apchxi_koi8u_selftest;

{$mode objfpc}{$H+}

uses
  apchxi, apchxi_koi8u;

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

procedure TestAllAPCHXISymbols;
var
  I, Representable: LongInt;
  Actual: Byte;
  Symbol, Restored: TAPCHXISymbolId;
  Status: TAPCHXIKoi8UStatus;
  Seen: array[0..255] of Boolean;
begin
  for I := 0 to High(Seen) do
    Seen[I] := False;

  Representable := 0;
  for I := 0 to 127 do
  begin
    Symbol := TAPCHXISymbolId(I);
    Status := APCHXISymbolToKOI8UByte(Symbol, Actual);

    if (I = $23) or (I = $40) then
    begin
      CheckStatus(Status, apchxiKoi8uUnrepresentable,
        '№ and ₴ fail closed because KOI8-U has no such bytes');
      Check(Actual = 0, 'unrepresentable output byte is cleared');
      Continue;
    end;

    CheckStatus(Status, apchxiKoi8uOK,
      'APCHXI symbol converts through the FPC KOI8-U RTL');
    Check(not Seen[Actual], 'APCHXI to KOI8-U conversion is injective');
    Seen[Actual] := True;
    Inc(Representable);

    CheckStatus(KOI8UByteToAPCHXISymbol(Actual, Restored),
      apchxiKoi8uOK, 'converted KOI8-U byte resolves back to APCHXI');
    Check(Ord(Restored) = I, 'APCHXI and KOI8-U round-trip');
  end;

  Check(Representable = 126, '126 of 128 APCHXI symbols are representable');
end;

procedure TestRFC2319Anchors;
var
  Value: Byte;
  Symbol: TAPCHXISymbolId;
begin
  { RFC 2319's eight Ukrainian anchors, checked against the vendor FPC table.
    B4 is U+0404 (Є); RFC verified erratum EID 4641 corrects Appendix A. }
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
    'B4 maps to U+0404 Є, not erroneous U+0403');
  CheckStatus(KOI8UByteToAPCHXISymbol($A4, Symbol),
    apchxiKoi8uOK, 'A4 decodes through FPC KOI8-U RTL');
  Check(Symbol = apchxiYeLower, 'A4 maps back to lowercase є');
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
  TestAllAPCHXISymbols;
  TestRFC2319Anchors;
  TestAllKOI8UBytes;
  WriteLn('All APCHXI/KOI8-U bridge tests passed.');
end.
