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

const
  { Expected bytes indexed by APCHXI/1 coordinate. -1 is intentionally
    unrepresentable: № and ₴ have no byte in the standard KOI8-U table. }
  ExpectedByte: array[0..127] of SmallInt = (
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

procedure TestAllAPCHXICoordinates;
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

    if ExpectedByte[I] < 0 then
    begin
      CheckStatus(Status, apchxiKoi8uUnrepresentable,
        'unrepresentable APCHXI coordinate');
      Check(Actual = 0, 'failed conversion clears byte output');
      Continue;
    end;

    CheckStatus(Status, apchxiKoi8uOK,
      'APCHXI coordinate converts');
    Check(Actual = Byte(ExpectedByte[I]),
      'APCHXI coordinate has exact KOI8-U byte');
    Check(not Seen[Actual], 'APCHXI-to-KOI8-U mapping is injective');
    Seen[Actual] := True;
    Inc(Representable);

    CheckStatus(KOI8UByteToAPCHXISymbol(Actual, Restored),
      apchxiKoi8uOK, 'KOI8-U byte has reverse APCHXI identity');
    Check(Ord(Restored) = I, 'APCHXI/KOI8-U reverse round-trip');
  end;

  Check(Representable = 126, '126 of 128 APCHXI symbols are representable');
  Check((ExpectedByte[$23] = -1) and (ExpectedByte[$40] = -1),
    'only numero and hryvnia are outside KOI8-U');
end;

procedure TestAllKOI8UBytes;
var
  B, I, Matches: LongInt;
  Symbol: TAPCHXISymbolId;
  Status: TAPCHXIKoi8UStatus;
begin
  for B := 0 to 255 do
  begin
    Matches := 0;
    for I := 0 to 127 do
      if ExpectedByte[I] = B then
        Inc(Matches);

    Status := KOI8UByteToAPCHXISymbol(Byte(B), Symbol);
    if Matches = 1 then
    begin
      CheckStatus(Status, apchxiKoi8uOK,
        'represented KOI8-U byte resolves');
      Check(Ord(Symbol) <= 127,
        'reverse result is an APCHXI/1 coordinate');
      Check(ExpectedByte[Ord(Symbol)] = B,
        'reverse result returns the same KOI8-U byte');
    end
    else
    begin
      CheckStatus(Status, apchxiKoi8uNoSymbol,
        'KOI8-U byte outside APCHXI is rejected');
      Check(Ord(Symbol) = Ord(apchxiNul),
        'failed reverse conversion clears symbol output');
    end;
  end;
end;

begin
  WriteLn('APCHXI/1 -> KOI8-U bridge self-test');
  TestAllAPCHXICoordinates;
  TestAllKOI8UBytes;
  WriteLn('All APCHXI/KOI8-U bridge tests passed.');
end.
