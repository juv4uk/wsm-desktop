{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit apchxi;

{$mode objfpc}{$H+}

interface

const
  APCHXI_VERSION = 'APCHXI/1';
  APCHXI_CELL_BITS = 7;
  APCHXI_COORDINATE_COUNT = 128;
  APCHXI_ALPHABET_SIZE = 33;
  APCHXI_UPPER_FIRST = $00;
  APCHXI_UPPER_LAST = $20;
  APCHXI_LOWER_FIRST = $40;
  APCHXI_LOWER_LAST = $60;

type
  TAPCHXICells = array of Byte;
  TAPCHXIBytes = array of Byte;

  TAPCHXICellKind = (
    apchxiInvalidCell,
    apchxiUpperLetter,
    apchxiDigit,
    apchxiPunctuation,
    apchxiLowerLetter,
    apchxiControl,
    apchxiReserved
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

{ AIndex follows the canonical 33-letter Ukrainian alphabet order.
  Uppercase cells are 0x00..0x20; lowercase cells are 0x40..0x60.
  The low six bits hold the alphabet index; bit 6 is the lowercase flag. }
function APCHXILetterCell(AIndex: Byte; AUpper: Boolean;
  out ACell: Byte): Boolean;

function APCHXIDecodeLetter(ACell: Byte; out AIndex: Byte;
  out AUpper: Boolean): Boolean;

{ Packs exact seven-bit cells MSB-first. The exact bit length is returned
  separately. Cell 0x00 is a valid letter (capital A), not a terminator. }
function APCHXIPack(const ACells: TAPCHXICells;
  out APacked: TAPCHXIBytes; out ABitLength: QWord): TAPCHXIStatus;

{ Reconstructs cells only when bit length is divisible by seven, byte length
  is exact, and all unused low bits in the final byte are zero. }
function APCHXIUnpack(const APacked: TAPCHXIBytes; ABitLength: QWord;
  out ACells: TAPCHXICells): TAPCHXIStatus;

function APCHXIStatusText(AStatus: TAPCHXIStatus): ShortString;

implementation

function APCHXIClassify(ACell: Byte): TAPCHXICellKind;
begin
  if ACell > $7F then
    Exit(apchxiInvalidCell);

  if ACell <= APCHXI_UPPER_LAST then
    Exit(apchxiUpperLetter);

  if ACell <= $2A then
    Exit(apchxiDigit);

  if ACell <= $3F then
    Exit(apchxiPunctuation);

  if ACell <= APCHXI_LOWER_LAST then
    Exit(apchxiLowerLetter);

  if ACell <= $6B then
    Exit(apchxiPunctuation);

  if ACell <= $73 then
    Exit(apchxiControl);

  Result := apchxiReserved;
end;

function APCHXILetterCell(AIndex: Byte; AUpper: Boolean;
  out ACell: Byte): Boolean;
begin
  ACell := 0;
  if AIndex >= APCHXI_ALPHABET_SIZE then
    Exit(False);

  if AUpper then
    ACell := AIndex
  else
    ACell := APCHXI_LOWER_FIRST + AIndex;

  Result := True;
end;

function APCHXIDecodeLetter(ACell: Byte; out AIndex: Byte;
  out AUpper: Boolean): Boolean;
begin
  AIndex := 0;
  AUpper := False;

  if ACell <= APCHXI_UPPER_LAST then
  begin
    AIndex := ACell;
    AUpper := True;
    Exit(True);
  end;

  if (ACell >= APCHXI_LOWER_FIRST) and
    (ACell <= APCHXI_LOWER_LAST) then
  begin
    AIndex := ACell - APCHXI_LOWER_FIRST;
    AUpper := False;
    Exit(True);
  end;

  Result := False;
end;

function APCHXIPack(const ACells: TAPCHXICells;
  out APacked: TAPCHXIBytes; out ABitLength: QWord): TAPCHXIStatus;
var
  I, J: SizeInt;
  CellCount, ByteCount, BitPosition: QWord;
  ByteIndex, BitInByte: SizeInt;
begin
  SetLength(APacked, 0);
  ABitLength := 0;

  for I := 0 to High(ACells) do
    if ACells[I] > $7F then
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
        BitInByte := 7 - Integer(BitPosition mod 8);
        APacked[ByteIndex] := APacked[ByteIndex] or Byte(1 shl BitInByte);
      end;
    end;

  Result := apchxiOK;
end;

function APCHXIUnpack(const APacked: TAPCHXIBytes; ABitLength: QWord;
  out ACells: TAPCHXICells): TAPCHXIStatus;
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
    PadBits := 8 - Integer(ABitLength mod 8);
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
      BitInByte := 7 - Integer(BitPosition mod 8);
      BitValue := (APacked[ByteIndex] shr BitInByte) and 1;
      Cell := Byte((Cell shl 1) or BitValue);
    end;
    ACells[I] := Cell;
  end;

  Result := apchxiOK;
end;

function APCHXIStatusText(AStatus: TAPCHXIStatus): ShortString;
begin
  case AStatus of
    apchxiOK: Result := 'ok';
    apchxiCellOutOfRange: Result := 'cell-out-of-range';
    apchxiLengthOverflow: Result := 'length-overflow';
    apchxiInvalidBitLength: Result := 'invalid-bit-length';
    apchxiWrongByteLength: Result := 'wrong-byte-length';
    apchxiNonzeroPadding: Result := 'nonzero-padding';
  else
    Result := 'unknown-status';
  end;
end;

end.
