{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit apchxi;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  APCHXI_VERSION = 'APCHXI/1';
  APCHXI_CELL_BITS = 7;
  APCHXI_COORDINATE_COUNT = 128;
  APCHXI_MAX_COORDINATE = $7F;
  APCHXI_LETTER_COUNT = 33;
  APCHXI_CONTROL_COUNT = 33;
  APCHXI_DIGIT_COUNT = 10;
  APCHXI_PUNCTUATION_COUNT = 19;

type
  TAPCHXICells = array of Byte;
  TAPCHXIBytes = array of Byte;

  { The ordinal of every symbol is its exact APCHXI/1 keyboard coordinate.
    The order mirrors the 128-position UK keyboard projection of SENS D7 v2,
    but these are APCHXI-owned symbol identities, not SENS domain values. }
  TAPCHXISymbolId = (
    apchxiNul, apchxiSoh, apchxiStx, apchxiEtx,
    apchxiEot, apchxiEnq, apchxiAck, apchxiBell,
    apchxiBackspace, apchxiHorizontalTab, apchxiLineFeed, apchxiVerticalTab,
    apchxiFormFeed, apchxiCarriageReturn, apchxiShiftOut, apchxiShiftIn,
    apchxiDataLinkEscape, apchxiDeviceControl1, apchxiDeviceControl2,
    apchxiDeviceControl3, apchxiDeviceControl4, apchxiNegativeAcknowledge,
    apchxiSynchronousIdle, apchxiEndTransmissionBlock, apchxiCancel,
    apchxiEndOfMedium, apchxiSubstitute, apchxiEscape, apchxiFileSeparator,
    apchxiGroupSeparator, apchxiRecordSeparator, apchxiUnitSeparator,
    apchxiSpace, apchxiExclamation, apchxiQuotation, apchxiNumero,
    apchxiSemicolon, apchxiPercent, apchxiQuestion, apchxiApostrophe,
    apchxiLeftParenthesis, apchxiRightParenthesis, apchxiAsterisk,
    apchxiPlus, apchxiBeLower, apchxiHyphen, apchxiYuLower, apchxiPeriod,
    apchxiDigit0, apchxiDigit1, apchxiDigit2, apchxiDigit3, apchxiDigit4,
    apchxiDigit5, apchxiDigit6, apchxiDigit7, apchxiDigit8, apchxiDigit9,
    apchxiZheUpper, apchxiZheLower, apchxiBeUpper, apchxiEquals,
    apchxiYuUpper, apchxiComma, apchxiHryvnia,
    apchxiFeUpper, apchxiYeryUpper, apchxiEsUpper, apchxiVeUpper,
    apchxiUUpper, apchxiAUpper, apchxiPeUpper, apchxiErUpper,
    apchxiShaUpper, apchxiOUpper, apchxiElUpper, apchxiDeUpper,
    apchxiSoftSignUpper, apchxiTeUpper, apchxiShchaUpper, apchxiZeUpper,
    apchxiShortIUpper, apchxiKaUpper, apchxiIUpper, apchxiEUpper,
    apchxiGheUpper, apchxiEmUpper, apchxiTseUpper, apchxiCheUpper,
    apchxiEnUpper, apchxiYaUpper, apchxiKhaLower, apchxiGheWithUpturnLower,
    apchxiYiLower, apchxiColon, apchxiUnderscore, apchxiYeLower,
    apchxiFeLower, apchxiYeryLower, apchxiEsLower, apchxiVeLower,
    apchxiULower, apchxiALower, apchxiPeLower, apchxiErLower,
    apchxiShaLower, apchxiOLower, apchxiElLower, apchxiDeLower,
    apchxiSoftSignLower, apchxiTeLower, apchxiShchaLower, apchxiZeLower,
    apchxiShortILower, apchxiKaLower, apchxiILower, apchxiELower,
    apchxiGheLower, apchxiEmLower, apchxiTseLower, apchxiCheLower,
    apchxiEnLower, apchxiYaLower, apchxiKhaUpper, apchxiGheWithUpturnUpper,
    apchxiYiUpper, apchxiYeUpper, apchxiDelete
  );

  TAPCHXILetter = (
    apchxiLetterA, apchxiLetterBe, apchxiLetterVe, apchxiLetterHe,
    apchxiLetterGe, apchxiLetterDe, apchxiLetterE, apchxiLetterYe,
    apchxiLetterZhe, apchxiLetterZe, apchxiLetterYery, apchxiLetterI,
    apchxiLetterYi, apchxiLetterShortI, apchxiLetterKa, apchxiLetterEl,
    apchxiLetterEm, apchxiLetterEn, apchxiLetterO, apchxiLetterPe,
    apchxiLetterEr, apchxiLetterEs, apchxiLetterTe, apchxiLetterU,
    apchxiLetterEf, apchxiLetterKha, apchxiLetterTse, apchxiLetterChe,
    apchxiLetterSha, apchxiLetterShcha, apchxiLetterSoftSign,
    apchxiLetterYu, apchxiLetterYa
  );

  TAPCHXICellKind = (
    apchxiInvalidCell,
    apchxiControlCell,
    apchxiPunctuationCell,
    apchxiDigitCell,
    apchxiUpperLetterCell,
    apchxiLowerLetterCell
  );

  TAPCHXIStatus = (
    apchxiOK,
    apchxiCellOutOfRange,
    apchxiLengthOverflow,
    apchxiInvalidBitLength,
    apchxiWrongByteLength,
    apchxiNonzeroPadding
  );

function APCHXIClassify(ACell: Byte): TAPCHXICellKind;

{ APCHXI/1 uses the same 128 keyboard coordinates as the D7 v2 UK layout:
  numeric coordinate = ASCII key-position value, not an ASCII/Unicode glyph.
  Every symbol identity has exactly one coordinate and every coordinate has
  exactly one symbol identity. The renderer resolves SymbolId to APCHXI font. }
function APCHXISymbolForCell(ACell: Byte;
  var ASymbol: TAPCHXISymbolId): Boolean;
function APCHXICellForSymbol(ASymbol: TAPCHXISymbolId): Byte;

{ Letter indices follow the canonical Ukrainian alphabet order.
  The coordinate lookup is keyboard-position based, not a contiguous alphabet
  range. AUpper selects the distinct uppercase/lowercase key-position cell. }
function APCHXIEncodeLetter(ALetter: TAPCHXILetter; AUpper: Boolean;
  var ACell: Byte): Boolean;
function APCHXIDecodeLetter(ACell: Byte; var ALetter: TAPCHXILetter;
  var AUpper: Boolean): Boolean;

function APCHXIEncodeDigit(ADigit: Byte; var ACell: Byte): Boolean;
function APCHXIDecodeDigit(ACell: Byte; var ADigit: Byte): Boolean;

{ Dense MSB-first W7 transport. Exact bit length is external to the byte array.
  0x00 is NUL and 0x7F is DEL, so length must never be inferred from a terminator. }
function APCHXIPack(const ACells: TAPCHXICells;
  var APacked: TAPCHXIBytes; var ABitLength: QWord): TAPCHXIStatus;
function APCHXIUnpack(const APacked: TAPCHXIBytes; ABitLength: QWord;
  var ACells: TAPCHXICells): TAPCHXIStatus;

function APCHXIStatusText(AStatus: TAPCHXIStatus): ShortString;

implementation

const
  UpperLetterCells: array[0..32] of Byte = (
    $46, $3C, $44, $55, $7C, $4C, $54, $7E, $3A, $50, $42,
    $53, $7D, $51, $52, $4B, $56, $59, $4A, $47, $48, $43,
    $4E, $45, $41, $7B, $57, $58, $49, $4F, $4D, $3E, $5A
  );

  LowerLetterCells: array[0..32] of Byte = (
    $66, $2C, $64, $75, $5C, $6C, $74, $60, $3B, $70, $62,
    $73, $5D, $71, $72, $6B, $76, $79, $6A, $67, $68, $63,
    $6E, $65, $61, $5B, $77, $78, $69, $6F, $6D, $2E, $7A
  );

function APCHXIClassify(ACell: Byte): TAPCHXICellKind;
var
  Letter: TAPCHXILetter;
  IsUpper: Boolean;
  Digit: Byte;
begin
  if ACell > APCHXI_MAX_COORDINATE then
    Exit(apchxiInvalidCell);

  if (ACell <= $1F) or (ACell = $7F) then
    Exit(apchxiControlCell);

  if APCHXIDecodeLetter(ACell, Letter, IsUpper) then
  begin
    if IsUpper then
      Exit(apchxiUpperLetterCell);
    Exit(apchxiLowerLetterCell);
  end;

  if APCHXIDecodeDigit(ACell, Digit) then
    Exit(apchxiDigitCell);

  APCHXIClassify := apchxiPunctuationCell;
end;

function APCHXISymbolForCell(ACell: Byte;
  var ASymbol: TAPCHXISymbolId): Boolean;
begin
  ASymbol := apchxiNul;
  if ACell > APCHXI_MAX_COORDINATE then
    Exit(False);
  ASymbol := TAPCHXISymbolId(ACell);
  APCHXISymbolForCell := True;
end;

function APCHXICellForSymbol(ASymbol: TAPCHXISymbolId): Byte;
begin
  APCHXICellForSymbol := Byte(Ord(ASymbol));
end;

function APCHXIEncodeLetter(ALetter: TAPCHXILetter; AUpper: Boolean;
  var ACell: Byte): Boolean;
var
  LetterIndex: SizeInt;
begin
  ACell := 0;
  LetterIndex := Ord(ALetter);
  if LetterIndex > High(UpperLetterCells) then
    Exit(False);

  if AUpper then
    ACell := UpperLetterCells[LetterIndex]
  else
    ACell := LowerLetterCells[LetterIndex];

  APCHXIEncodeLetter := True;
end;

function APCHXIDecodeLetter(ACell: Byte; var ALetter: TAPCHXILetter;
  var AUpper: Boolean): Boolean;
var
  I: SizeInt;
begin
  ALetter := apchxiLetterA;
  AUpper := False;

  for I := Low(UpperLetterCells) to High(UpperLetterCells) do
    if ACell = UpperLetterCells[I] then
    begin
      ALetter := TAPCHXILetter(I);
      AUpper := True;
      Exit(True);
    end;

  for I := Low(LowerLetterCells) to High(LowerLetterCells) do
    if ACell = LowerLetterCells[I] then
    begin
      ALetter := TAPCHXILetter(I);
      AUpper := False;
      Exit(True);
    end;

  APCHXIDecodeLetter := False;
end;

function APCHXIEncodeDigit(ADigit: Byte; var ACell: Byte): Boolean;
begin
  ACell := 0;
  if ADigit > 9 then
    Exit(False);
  ACell := $30 + ADigit;
  APCHXIEncodeDigit := True;
end;

function APCHXIDecodeDigit(ACell: Byte; var ADigit: Byte): Boolean;
begin
  ADigit := 0;
  if (ACell < $30) or (ACell > $39) then
    Exit(False);
  ADigit := ACell - $30;
  APCHXIDecodeDigit := True;
end;

function APCHXIPack(const ACells: TAPCHXICells;
  var APacked: TAPCHXIBytes; var ABitLength: QWord): TAPCHXIStatus;
var
  I, J: SizeInt;
  CellCount, ByteCount, BitPosition: QWord;
  ByteIndex, BitInByte: SizeInt;
begin
  SetLength(APacked, 0);
  ABitLength := 0;

  for I := 0 to High(ACells) do
    if ACells[I] > APCHXI_MAX_COORDINATE then
      Exit(apchxiCellOutOfRange);

  CellCount := QWord(Length(ACells));
  if CellCount > (High(QWord) - 7) div 7 then
    Exit(apchxiLengthOverflow);

  ABitLength := CellCount * 7;
  ByteCount := (ABitLength + 7) div 8;
  if ByteCount > QWord(High(SizeInt)) then
  begin
    ABitLength := 0;
    Exit(apchxiLengthOverflow);
  end;

  SetLength(APacked, SizeInt(ByteCount));
  for I := 0 to High(ACells) do
    for J := 0 to 6 do
    begin
      BitPosition := QWord(I) * 7 + QWord(J);
      if ((ACells[I] shr (6 - J)) and 1) <> 0 then
      begin
        ByteIndex := SizeInt(BitPosition div 8);
        BitInByte := 7 - LongInt(BitPosition mod 8);
        APacked[ByteIndex] := APacked[ByteIndex] or Byte(1 shl BitInByte);
      end;
    end;

  APCHXIPack := apchxiOK;
end;

function APCHXIUnpack(const APacked: TAPCHXIBytes; ABitLength: QWord;
  var ACells: TAPCHXICells): TAPCHXIStatus;
var
  ByteCount, CellCount, BitPosition: QWord;
  I, J, ByteIndex, BitInByte, PadBits: SizeInt;
  Cell, BitValue, PadMask: Byte;
begin
  SetLength(ACells, 0);

  if (ABitLength mod 7) <> 0 then
    Exit(apchxiInvalidBitLength);

  if ABitLength > High(QWord) - 7 then
    Exit(apchxiLengthOverflow);

  ByteCount := (ABitLength + 7) div 8;
  if ByteCount > QWord(High(SizeInt)) then
    Exit(apchxiLengthOverflow);

  if QWord(Length(APacked)) <> ByteCount then
    Exit(apchxiWrongByteLength);

  if (ABitLength mod 8) <> 0 then
  begin
    PadBits := 8 - LongInt(ABitLength mod 8);
    PadMask := Byte((1 shl PadBits) - 1);
    if (APacked[SizeInt(ByteCount) - 1] and PadMask) <> 0 then
      Exit(apchxiNonzeroPadding);
  end;

  CellCount := ABitLength div 7;
  if CellCount > QWord(High(SizeInt)) then
    Exit(apchxiLengthOverflow);

  SetLength(ACells, SizeInt(CellCount));
  for I := 0 to High(ACells) do
  begin
    Cell := 0;
    for J := 0 to 6 do
    begin
      BitPosition := QWord(I) * 7 + QWord(J);
      ByteIndex := SizeInt(BitPosition div 8);
      BitInByte := 7 - LongInt(BitPosition mod 8);
      BitValue := (APacked[ByteIndex] shr BitInByte) and 1;
      Cell := Byte((Cell shl 1) or BitValue);
    end;
    ACells[I] := Cell;
  end;

  APCHXIUnpack := apchxiOK;
end;

function APCHXIStatusText(AStatus: TAPCHXIStatus): ShortString;
begin
  case AStatus of
    apchxiOK: APCHXIStatusText := 'ok';
    apchxiCellOutOfRange: APCHXIStatusText := 'cell-out-of-range';
    apchxiLengthOverflow: APCHXIStatusText := 'length-overflow';
    apchxiInvalidBitLength: APCHXIStatusText := 'invalid-bit-length';
    apchxiWrongByteLength: APCHXIStatusText := 'wrong-byte-length';
    apchxiNonzeroPadding: APCHXIStatusText := 'nonzero-padding';
  else
    APCHXIStatusText := 'unknown-status';
  end;
end;

end.
