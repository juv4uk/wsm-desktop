{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program apchxi_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

const
  ExpectedUpper: array[0..32] of Byte = (
    $46, $3C, $44, $55, $7C, $4C, $54, $7E, $3A, $50, $42,
    $53, $7D, $51, $52, $4B, $56, $59, $4A, $47, $48, $43,
    $4E, $45, $41, $7B, $57, $58, $49, $4F, $4D, $3E, $5A
  );
  ExpectedLower: array[0..32] of Byte = (
    $66, $2C, $64, $75, $5C, $6C, $74, $60, $3B, $70, $62,
    $73, $5D, $71, $72, $6B, $76, $79, $6A, $67, $68, $63,
    $6E, $65, $61, $5B, $77, $78, $69, $6F, $6D, $2E, $7A
  );

procedure TestD7KeyboardCoordinates;
var
  I: Integer;
  UpperCell, LowerCell, DecodedCell: Byte;
  Letter: TAPCHXILetter;
  DecodedLetter: TAPCHXILetter;
  IsUpper: Boolean;
  Symbol: TAPCHXISymbolId;
  Kind: TAPCHXICellKind;
  Counts: array[TAPCHXICellKind] of Integer;
begin
  for I := 0 to 32 do
  begin
    Letter := TAPCHXILetter(I);

    Check(APCHXIEncodeLetter(Letter, True, UpperCell),
      'uppercase key-position admitted');
    Check(APCHXIEncodeLetter(Letter, False, LowerCell),
      'lowercase key-position admitted');

    Check(UpperCell = ExpectedUpper[I],
      'uppercase coordinate exactly matches D7 UK keyboard table');
    Check(LowerCell = ExpectedLower[I],
      'lowercase coordinate exactly matches D7 UK keyboard table');

    Check(APCHXIDecodeLetter(UpperCell, DecodedLetter, IsUpper),
      'uppercase key-position decodes');
    Check((DecodedLetter = Letter) and IsUpper,
      'uppercase key-position round-trip');

    Check(APCHXIDecodeLetter(LowerCell, DecodedLetter, IsUpper),
      'lowercase key-position decodes');
    Check((DecodedLetter = Letter) and (not IsUpper),
      'lowercase key-position round-trip');
  end;

  for I := 0 to 127 do
  begin
    Check(APCHXISymbolForCell(Byte(I), Symbol),
      'all 128 coordinates have APCHXI symbol identities');
    Check(Ord(Symbol) = I, 'symbol identity has exact keyboard coordinate');
    DecodedCell := APCHXICellForSymbol(Symbol);
    Check(DecodedCell = I, 'symbol-to-coordinate round-trip');
  end;

  for Kind := Low(TAPCHXICellKind) to High(TAPCHXICellKind) do
    Counts[Kind] := 0;

  for I := 0 to 127 do
    Inc(Counts[APCHXIClassify(Byte(I))]);

  Check(Counts[apchxiControlCell] = 33, '33 control coordinates');
  Check(Counts[apchxiPunctuationCell] = 19, '19 punctuation coordinates');
  Check(Counts[apchxiDigitCell] = 10, '10 digit coordinates');
  Check(Counts[apchxiUpperLetterCell] = 33, '33 uppercase letter coordinates');
  Check(Counts[apchxiLowerLetterCell] = 33, '33 lowercase letter coordinates');

  Check(APCHXIClassify($80) = apchxiInvalidCell,
    'values above seven bits are invalid');

  Check(APCHXIClassify($00) = apchxiControlCell,
    'coordinate zero is NUL, not a letter');
  Check(APCHXIClassify($7F) = apchxiControlCell,
    'coordinate 0x7F is DEL');
end;

procedure TestSymbolPositions;
begin
  Check(Ord(apchxiSpace) = $20, 'space keyboard coordinate');
  Check(Ord(apchxiExclamation) = $21, 'exclamation keyboard coordinate');
  Check(Ord(apchxiQuotation) = $22, 'quotation keyboard coordinate');
  Check(Ord(apchxiNumero) = $23, 'number sign maps to Ukrainian numero');
  Check(Ord(apchxiSemicolon) = $24, 'semicolon keyboard coordinate');
  Check(Ord(apchxiPercent) = $25, 'percent keyboard coordinate');
  Check(Ord(apchxiQuestion) = $26, 'question keyboard coordinate');
  Check(Ord(apchxiApostrophe) = $27, 'apostrophe remains at 0x27');
  Check(Ord(apchxiLeftParenthesis) = $28, 'left parenthesis coordinate');
  Check(Ord(apchxiRightParenthesis) = $29, 'right parenthesis coordinate');
  Check(Ord(apchxiAsterisk) = $2A, 'asterisk keyboard coordinate');
  Check(Ord(apchxiPlus) = $2B, 'plus keyboard coordinate');
  Check(Ord(apchxiBeLower) = $2C, 'lowercase be keyboard coordinate');
  Check(Ord(apchxiHyphen) = $2D, 'hyphen keyboard coordinate');
  Check(Ord(apchxiYuLower) = $2E, 'lowercase yu keyboard coordinate');
  Check(Ord(apchxiPeriod) = $2F, 'period keyboard coordinate');
  Check(Ord(apchxiZheUpper) = $3A, 'uppercase zhe keyboard coordinate');
  Check(Ord(apchxiZheLower) = $3B, 'lowercase zhe keyboard coordinate');
  Check(Ord(apchxiBeUpper) = $3C, 'uppercase be keyboard coordinate');
  Check(Ord(apchxiEquals) = $3D, 'equals keyboard coordinate');
  Check(Ord(apchxiYuUpper) = $3E, 'uppercase yu keyboard coordinate');
  Check(Ord(apchxiComma) = $3F, 'comma keyboard coordinate');
  Check(Ord(apchxiHryvnia) = $40, 'hryvnia keyboard coordinate');
  Check(Ord(apchxiColon) = $5E, 'colon keyboard coordinate');
  Check(Ord(apchxiUnderscore) = $5F, 'underscore keyboard coordinate');
  Check(Ord(apchxiYeLower) = $60, 'lowercase ye keyboard coordinate');
end;

procedure TestDigits;
var
  I, DecodedDigit: Byte;
  Cell: Byte;
begin
  for I := 0 to 9 do
  begin
    Check(APCHXIEncodeDigit(I, Cell), 'digit key-position admitted');
    Check(Cell = Byte($30 + I), 'digit coordinate follows ASCII key position');
    Check(APCHXIDecodeDigit(Cell, DecodedDigit), 'digit key-position decodes');
    Check(DecodedDigit = I, 'digit key-position round-trip');
  end;
  Check(not APCHXIEncodeDigit(10, Cell), 'digit ten is rejected');
  Check(not APCHXIDecodeDigit($2B, DecodedDigit),
    'plus key is not decoded as a digit');
end;

procedure TestPacking;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
  I: Integer;
begin
  SetLength(Cells, 1);
  Cells[0] := $55;
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'single-cell pack');
  Check(BitLength = 7, 'one cell is seven bits');
  Check((Length(PackedBytes) = 1) and (PackedBytes[0] = $AA),
    'single-cell MSB-first vector');
  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'single-cell unpack');
  Check((Length(Restored) = 1) and (Restored[0] = $55),
    'single-cell round-trip');

  SetLength(Cells, 8);
  for I := 0 to 7 do
    Cells[I] := Byte(I);
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'eight-cell pack');
  Check((BitLength = 56) and (Length(PackedBytes) = 7),
    'eight cells occupy exactly seven bytes');
  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'eight-cell unpack');
  for I := 0 to 7 do
    Check(Restored[I] = Cells[I], 'eight-cell byte-exact round-trip');

  SetLength(Cells, 128);
  for I := 0 to 127 do
    Cells[I] := Byte(I);
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'all coordinates pack');
  Check((BitLength = 896) and (Length(PackedBytes) = 112),
    '128 coordinates occupy 896 bits / 112 bytes');
  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'all coordinates unpack');
  for I := 0 to 127 do
    Check(Restored[I] = Cells[I], 'all-coordinate round-trip');

  SetLength(Cells, 0);
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength), apchxiOK,
    'empty stream pack');
  Check((BitLength = 0) and (Length(PackedBytes) = 0),
    'empty stream is empty');
  CheckStatus(APCHXIUnpack(PackedBytes, BitLength, Restored), apchxiOK,
    'empty stream unpack');
  Check(Length(Restored) = 0, 'empty stream round-trip');
end;

procedure TestRejectMalformedStreams;
var
  Cells, Restored: TAPCHXICells;
  PackedBytes: TAPCHXIBytes;
  BitLength: QWord;
begin
  SetLength(Cells, 1);
  Cells[0] := $80;
  CheckStatus(APCHXIPack(Cells, PackedBytes, BitLength),
    apchxiCellOutOfRange, '8-bit coordinate rejected');
  Check((Length(PackedBytes) = 0) and (BitLength = 0),
    'failed pack leaks no partial result');

  SetLength(PackedBytes, 1);
  PackedBytes[0] := 0;
  CheckStatus(APCHXIUnpack(PackedBytes, 8, Restored),
    apchxiInvalidBitLength, 'bit length not divisible by seven rejected');
  Check(Length(Restored) = 0, 'unaligned stream leaks no partial result');

  SetLength(PackedBytes, 0);
  CheckStatus(APCHXIUnpack(PackedBytes, 7, Restored),
    apchxiWrongByteLength, 'missing physical byte rejected');
  Check(Length(Restored) = 0, 'missing byte leaks no partial result');

  SetLength(PackedBytes, 1);
  PackedBytes[0] := $AB;
  CheckStatus(APCHXIUnpack(PackedBytes, 7, Restored),
    apchxiNonzeroPadding, 'nonzero final padding rejected');
  Check(Length(Restored) = 0, 'bad padding leaks no partial result');
end;

begin
  WriteLn(APCHXI_VERSION, ' self-test');
  TestD7KeyboardCoordinates;
  TestSymbolPositions;
  TestDigits;
  TestPacking;
  TestRejectMalformedStreams;
  WriteLn('All APCHXI tests passed.');
end.
