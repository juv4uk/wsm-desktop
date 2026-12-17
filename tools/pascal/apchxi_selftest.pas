{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program apchxi_selftest;

{$mode objfpc}{$H+}

uses
  apchxi;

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

procedure CheckStatus(AActual, AExpected: TAPCHXIStatus;
  const AName: ShortString);
begin
  if AActual <> AExpected then
  begin
    WriteLn('FAIL ', AName, ': expected ', APCHXIStatusText(AExpected),
      ', got ', APCHXIStatusText(AActual));
    Halt(1);
  end;
  WriteLn('PASS ', AName);
end;

procedure TestAlphabetCoordinates;
var
  I, CountsUpper, CountsLower: Integer;
  UpperCell, LowerCell, DecodedIndex: Byte;
  DecodedUpper: Boolean;
  DecodedLetter: TAPCHXILetter;
begin
  CountsUpper := 0;
  CountsLower := 0;

  for I := 0 to APCHXI_ALPHABET_SIZE - 1 do
  begin
    Check(APCHXILetterCell(Byte(I), True, UpperCell),
      'uppercase letter coordinate admitted');
    Check(APCHXILetterCell(Byte(I), False, LowerCell),
      'lowercase letter coordinate admitted');
    Check(APCHXIEncodeLetter(TAPCHXILetter(I), True, UpperCell),
      'typed uppercase letter coordinate admitted');
    Check(APCHXIEncodeLetter(TAPCHXILetter(I), False, LowerCell),
      'typed lowercase letter coordinate admitted');

    Check(UpperCell = Byte(I), 'uppercase coordinate equals alphabet index');
    Check(LowerCell = Byte($40 + I), 'lowercase coordinate sets case bit');
    Check((UpperCell xor LowerCell) = $40, 'case differs only at bit 6');

    Check(APCHXIDecodeLetter(UpperCell, DecodedIndex, DecodedUpper),
      'uppercase coordinate decodes');
    Check(DecodedIndex = Byte(I), 'uppercase index round-trip');
    Check(DecodedUpper, 'uppercase flag round-trip');

    Check(APCHXIDecodeLetter(LowerCell, DecodedIndex, DecodedUpper),
      'lowercase coordinate decodes');
    Check(DecodedIndex = Byte(I), 'lowercase index round-trip');
    Check(not DecodedUpper, 'lowercase flag round-trip');

    Check(APCHXIDecodeLetterId(UpperCell, DecodedLetter, DecodedUpper),
      'typed letter identity decodes');
    Check(Ord(DecodedLetter) = I, 'typed letter identity round-trip');
    Check(DecodedUpper, 'typed uppercase state round-trip');

    Inc(CountsUpper);
    Inc(CountsLower);
  end;

  Check(CountsUpper = 33, 'all 33 uppercase letters have coordinates');
  Check(CountsLower = 33, 'all 33 lowercase letters have coordinates');

  Check(not APCHXILetterCell(33, True, UpperCell),
    'alphabet index 33 is rejected');
  Check(not APCHXIDecodeLetter($21, DecodedIndex, DecodedUpper),
    'digit is not decoded as a letter');
  Check(not APCHXIDecodeLetter($7F, DecodedIndex, DecodedUpper),
    'reserved coordinate is not decoded as a letter');
end;

procedure TestDigits;
var
  I, DecodedDigit: Byte;
  Cell: Byte;
begin
  for I := 0 to 9 do
  begin
    Check(APCHXIDigitCell(I, Cell), 'digit coordinate admitted');
    Check(Cell = Byte(APCHXI_DIGIT_FIRST + I),
      'digit coordinate follows its ordinal');
    Check(APCHXIDecodeDigit(Cell, DecodedDigit),
      'digit coordinate decodes');
    Check(DecodedDigit = I, 'digit ordinal round-trip');
  end;
  Check(not APCHXIDigitCell(10, Cell), 'digit ten is rejected');
  Check(not APCHXIDecodeDigit(APCHXI_SPACE, DecodedDigit),
    'space is not decoded as a digit');

  Check(APCHXI_SPACE = $2B, 'space symbol coordinate');
  Check(APCHXI_LEFT_GUILLEMET = $3F, 'left guillemet coordinate');
  Check(APCHXI_RIGHT_GUILLEMET = $61, 'right guillemet coordinate');
  Check(APCHXI_DELETE = $73, 'delete control coordinate');
end;

procedure TestCoordinateClasses;
var
  I: Integer;
  Counts: array[TAPCHXICellKind] of Integer;
  Kind: TAPCHXICellKind;
begin
  for Kind := Low(TAPCHXICellKind) to High(TAPCHXICellKind) do
    Counts[Kind] := 0;

  for I := 0 to 127 do
    Inc(Counts[APCHXIClassify(Byte(I))]);

  Check(Counts[apchxiUpperLetter] = 33, '33 uppercase coordinates');
  Check(Counts[apchxiDigit] = 10, '10 digit coordinates');
  Check(Counts[apchxiPunctuation] = 32, '32 punctuation coordinates');
  Check(Counts[apchxiLowerLetter] = 33, '33 lowercase coordinates');
  Check(Counts[apchxiControl] = 8, '8 control coordinates');
  Check(Counts[apchxiReserved] = 12, '12 reserved coordinates');
  Check(APCHXIClassify($80) = apchxiInvalidCell,
    'values above seven bits are invalid');
end;

procedure TestSingleCellPacking;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
begin
  SetLength(Cells, 1);
  Cells[0] := $55;

  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'single-cell pack status');
  Check(BitLength = 7, 'single cell has seven payload bits');
  Check(Length(PackedBytes) = 1, 'single cell occupies one physical byte');
  Check(PackedBytes[0] = $AA, 'single cell uses MSB-first bit order');

  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'single-cell unpack status');
  Check((Length(Restored) = 1) and (Restored[0] = $55),
    'single-cell exact round-trip');
end;

procedure TestEightCellPacking;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
  I: Integer;
begin
  SetLength(Cells, 8);
  for I := 0 to 7 do
    Cells[I] := Byte(I);

  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'eight-cell pack status');
  Check(BitLength = 56, 'eight cells occupy 56 bits');
  Check(Length(PackedBytes) = 7, 'eight cells occupy seven bytes');

  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'eight-cell unpack status');
  Check(Length(Restored) = 8, 'eight cells restored');
  for I := 0 to 7 do
    Check(Restored[I] = Cells[I], 'eight-cell payload is exact');
end;

procedure TestAllCoordinates;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
  I: Integer;
begin
  SetLength(Cells, APCHXI_COORDINATE_COUNT);
  for I := 0 to APCHXI_COORDINATE_COUNT - 1 do
    Cells[I] := Byte(I);

  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'all-coordinate pack status');
  Check(BitLength = 896, '128 coordinates occupy 896 bits');
  Check(Length(PackedBytes) = 112, '128 coordinates occupy 112 bytes');

  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'all-coordinate unpack status');
  Check(Length(Restored) = APCHXI_COORDINATE_COUNT,
    'all 128 coordinates restored');
  for I := 0 to APCHXI_COORDINATE_COUNT - 1 do
    Check(Restored[I] = Cells[I], 'all-coordinate byte-exact round-trip');
end;

procedure TestEmptyStream;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
begin
  SetLength(Cells, 0);
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'empty stream pack status');
  Check((BitLength = 0) and (Length(PackedBytes) = 0),
    'empty stream has no payload bytes');

  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'empty stream unpack status');
  Check(Length(Restored) = 0, 'empty stream remains empty');
end;

procedure TestRejectsMalformedStreams;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
begin
  SetLength(Cells, 2);
  Cells[0] := $01;
  Cells[1] := $80;
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength),
    apchxiCellOutOfRange, 'eight-bit coordinate rejected');
  Check((Length(PackedBytes) = 0) and (BitLength = 0),
    'failed pack publishes no partial output');

  SetLength(PackedBytes, 1);
  PackedBytes[0] := 0;
  CheckStatus(APCHXIUnpack(PackedBytes, 8, Restored),
    apchxiInvalidBitLength, 'bit length not divisible by seven rejected');
  Check(Length(Restored) = 0, 'invalid bit length publishes no output');

  SetLength(PackedBytes, 0);
  CheckStatus(APCHXIUnpack(PackedBytes, 7, Restored),
    apchxiWrongByteLength, 'wrong physical byte length rejected');
  Check(Length(Restored) = 0, 'wrong byte length publishes no output');

  SetLength(PackedBytes, 1);
  PackedBytes[0] := $AB;
  CheckStatus(APCHXIUnpack(PackedBytes, 7, Restored),
    apchxiNonzeroPadding, 'nonzero final padding rejected');
  Check(Length(Restored) = 0, 'nonzero padding publishes no output');
end;

begin
  WriteLn(APCHXI_VERSION, ' self-test');
  TestAlphabetCoordinates;
  TestDigits;
  TestCoordinateClasses;
  TestSingleCellPacking;
  TestEightCellPacking;
  TestAllCoordinates;
  TestEmptyStream;
  TestRejectsMalformedStreams;
  WriteLn('All APCHXI tests passed.');
end.
