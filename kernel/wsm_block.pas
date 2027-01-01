{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5 / WSM block framing v1 - freestanding FPC-зріз.

  Походження специфікації:
    juv4uk/wsm-os-lisp @ f5b78005d448d91bb3f1e3688e49cd47bc49ea88
    docs/BLOCK-MECHANISM.md і docs/Q6B-VIRTUAL-DISK-DESIGN.md.

  Реалізація тут - оригінальна FPC-адаптація контракту, а не перенесений
  код. Вона не використовує SysUtils, Classes чи динамічну пам'ять.
  Транспорт блока передається через явні callback-и; virtio/MMIO тут немає.

  Профіль Q6b фіксує сектор 512 байтів:
    0..3    "WSMB"
    4       версія 1
    5..7    зарезервовано, нулі
    8..11   довжина payload, little-endian u32
    12..15  FNV-1a-32(payload), little-endian u32
    16..511 payload і нульове доповнення.

  FNV-1a виявляє випадкове пошкодження, але не є автентифікацією.
  Успішний flush не доводить power-loss durability.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

unit wsm_block;

interface

const
  WSM_BLOCK_SIZE = 512;
  WSM_BLOCK_HEADER_SIZE = 16;
  WSM_BLOCK_PAYLOAD_SIZE = WSM_BLOCK_SIZE - WSM_BLOCK_HEADER_SIZE;
  WSM_BLOCK_VERSION = 1;

type
  TBlockBuffer = array[0..WSM_BLOCK_SIZE - 1] of Byte;
  TBlockPayload = array[0..WSM_BLOCK_PAYLOAD_SIZE - 1] of Byte;

  TBlockError = (
    beNone,
    beBadGeometry,
    beReadUnavailable,
    beWriteUnavailable,
    beOutOfRange,
    beDeviceReadFailed,
    beDeviceWriteFailed,
    beFlushFailed,
    beUnwritten,
    beBadMagic,
    beUnsupportedVersion,
    beReservedBytesSet,
    bePayloadTooLarge,
    beChecksumMismatch,
    beNonZeroPadding
  );

  TBlockReadProc = function(Context: Pointer; Index: QWord;
    var Buffer: TBlockBuffer): Boolean;
  TBlockWriteProc = function(Context: Pointer; Index: QWord;
    const Buffer: TBlockBuffer): Boolean;
  TBlockFlushProc = function(Context: Pointer): Boolean;

  TBlockDevice = record
    BlockCount: QWord;
    BlockSize: LongWord;
    Context: Pointer;
    ReadBlock: TBlockReadProc;
    WriteBlock: TBlockWriteProc;
    Flush: TBlockFlushProc;
  end;

function WsmBlockRead(const Device: TBlockDevice; Index: QWord;
  var Payload: TBlockPayload; var PayloadLength: LongWord;
  var Error: TBlockError): Boolean;

function WsmBlockWrite(const Device: TBlockDevice; Index: QWord;
  const Payload: TBlockPayload; PayloadLength: LongWord;
  var Error: TBlockError): Boolean;

implementation

function GeometryValid(const Device: TBlockDevice): Boolean;
begin
  GeometryValid := (Device.BlockCount > 0) and
            (Device.BlockSize = WSM_BLOCK_SIZE);
end;

function Fnv1a32(Data: PByte; DataLength: LongWord): LongWord;
var
  I: LongWord;
begin
  Fnv1a32 := $811C9DC5;
  I := 0;
  while I < DataLength do
  begin
    Fnv1a32 := (Fnv1a32 xor LongWord(Data[I])) * $01000193;
    Inc(I);
  end;
end;

function ReadLe32(const Buffer: TBlockBuffer; Offset: LongWord): LongWord;
begin
  ReadLe32 := LongWord(Buffer[Offset]) or
            (LongWord(Buffer[Offset + 1]) shl 8) or
            (LongWord(Buffer[Offset + 2]) shl 16) or
            (LongWord(Buffer[Offset + 3]) shl 24);
end;

procedure WriteLe32(var Buffer: TBlockBuffer; Offset, Value: LongWord);
begin
  Buffer[Offset] := Byte(Value and $FF);
  Buffer[Offset + 1] := Byte((Value shr 8) and $FF);
  Buffer[Offset + 2] := Byte((Value shr 16) and $FF);
  Buffer[Offset + 3] := Byte((Value shr 24) and $FF);
end;

function IsZeroBlock(const Buffer: TBlockBuffer): Boolean;
var
  I: LongWord;
begin
  for I := 0 to WSM_BLOCK_SIZE - 1 do
    if Buffer[I] <> 0 then
      begin IsZeroBlock := False; Exit; end;
  IsZeroBlock := True;
end;

function WsmBlockRead(const Device: TBlockDevice; Index: QWord;
  var Payload: TBlockPayload; var PayloadLength: LongWord;
  var Error: TBlockError): Boolean;
var
  Raw: TBlockBuffer;
  I, StoredLength: LongWord;
  StoredChecksum, ActualChecksum: LongWord;
begin
  WsmBlockRead := False;
  Error := beNone;
  PayloadLength := 0;
  FillChar(Payload, SizeOf(Payload), 0);
  FillChar(Raw, SizeOf(Raw), 0);

  if not GeometryValid(Device) then
  begin
    Error := beBadGeometry;
    Exit;
  end;
  if not Assigned(Device.ReadBlock) then
  begin
    Error := beReadUnavailable;
    Exit;
  end;
  if Index >= Device.BlockCount then
  begin
    Error := beOutOfRange;
    Exit;
  end;
  if not Device.ReadBlock(Device.Context, Index, Raw) then
  begin
    Error := beDeviceReadFailed;
    Exit;
  end;

  { Незаписаний сектор - окремий стан, а не порожній запис. }
  if IsZeroBlock(Raw) then
  begin
    Error := beUnwritten;
    Exit;
  end;

  if (Raw[0] <> Ord('W')) or (Raw[1] <> Ord('S')) or
     (Raw[2] <> Ord('M')) or (Raw[3] <> Ord('B')) then
  begin
    Error := beBadMagic;
    Exit;
  end;
  if Raw[4] <> WSM_BLOCK_VERSION then
  begin
    Error := beUnsupportedVersion;
    Exit;
  end;
  if (Raw[5] <> 0) or (Raw[6] <> 0) or (Raw[7] <> 0) then
  begin
    Error := beReservedBytesSet;
    Exit;
  end;

  StoredLength := ReadLe32(Raw, 8);
  if StoredLength > WSM_BLOCK_PAYLOAD_SIZE then
  begin
    Error := bePayloadTooLarge;
    Exit;
  end;

  StoredChecksum := ReadLe32(Raw, 12);
  ActualChecksum := Fnv1a32(@Raw[WSM_BLOCK_HEADER_SIZE], StoredLength);
  if StoredChecksum <> ActualChecksum then
  begin
    Error := beChecksumMismatch;
    Exit;
  end;

  for I := WSM_BLOCK_HEADER_SIZE + StoredLength to WSM_BLOCK_SIZE - 1 do
    if Raw[I] <> 0 then
    begin
      Error := beNonZeroPadding;
      Exit;
    end;

  if StoredLength > 0 then
    Move(Raw[WSM_BLOCK_HEADER_SIZE], Payload[0], StoredLength);
  PayloadLength := StoredLength;
  WsmBlockRead := True;
end;

function WsmBlockWrite(const Device: TBlockDevice; Index: QWord;
  const Payload: TBlockPayload; PayloadLength: LongWord;
  var Error: TBlockError): Boolean;
var
  Raw: TBlockBuffer;
  Checksum: LongWord;
begin
  WsmBlockWrite := False;
  Error := beNone;

  if not GeometryValid(Device) then
  begin
    Error := beBadGeometry;
    Exit;
  end;
  if Index >= Device.BlockCount then
  begin
    Error := beOutOfRange;
    Exit;
  end;
  if PayloadLength > WSM_BLOCK_PAYLOAD_SIZE then
  begin
    Error := bePayloadTooLarge;
    Exit;
  end;
  if not Assigned(Device.WriteBlock) then
  begin
    Error := beWriteUnavailable;
    Exit;
  end;
  if not Assigned(Device.Flush) then
  begin
    Error := beFlushFailed;
    Exit;
  end;

  FillChar(Raw, SizeOf(Raw), 0);
  Raw[0] := Ord('W');
  Raw[1] := Ord('S');
  Raw[2] := Ord('M');
  Raw[3] := Ord('B');
  Raw[4] := WSM_BLOCK_VERSION;
  WriteLe32(Raw, 8, PayloadLength);

  if PayloadLength > 0 then
  begin
    Move(Payload[0], Raw[WSM_BLOCK_HEADER_SIZE], PayloadLength);
    Checksum := Fnv1a32(@Payload[0], PayloadLength);
  end
  else
    Checksum := Fnv1a32(nil, 0);
  WriteLe32(Raw, 12, Checksum);

  if not Device.WriteBlock(Device.Context, Index, Raw) then
  begin
    Error := beDeviceWriteFailed;
    Exit;
  end;
  if not Device.Flush(Device.Context) then
  begin
    Error := beFlushFailed;
    Exit;
  end;

  WsmBlockWrite := True;
end;

end.
