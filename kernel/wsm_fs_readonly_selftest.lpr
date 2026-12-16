{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 read-only record-image adapter witness; no hosted file APIs or heap. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_fs_readonly_selftest;

uses wsm_block, wsm_fs_readonly;

const
  TEST_BLOCKS = 6;

type
  TMemoryMedium = record
    Blocks: array[0..TEST_BLOCKS - 1] of TBlockBuffer;
    FailReadIndex: LongInt;
    ReadCalls: LongInt;
    WriteCalls: LongInt;
    FlushCalls: LongInt;
  end;
  PMemoryMedium = ^TMemoryMedium;

  TValidatorContext = record
    RejectBlockIndex: LongInt;
    Calls: LongInt;
  end;
  PValidatorContext = ^TValidatorContext;

var
  Medium: TMemoryMedium;
  Device: TBlockDevice;
  Context: TValidatorContext;
  Image: TFSReadOnlyImage;
  Error: TFSReadOnlyError;
  BlockError: TBlockError;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function MemoryRead(Context: Pointer; Index: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  M: PMemoryMedium;
begin
  Result := False;
  if Context = nil then Exit;
  M := PMemoryMedium(Context);
  Inc(M^.ReadCalls);
  if (Index >= TEST_BLOCKS) or
     ((M^.FailReadIndex >= 0) and (Index = QWord(M^.FailReadIndex))) then Exit;
  Move(M^.Blocks[LongInt(Index)][0], Buffer[0], WSM_BLOCK_SIZE);
  Result := True;
end;

function MemoryWrite(Context: Pointer; Index: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  M: PMemoryMedium;
begin
  Result := False;
  if Context = nil then Exit;
  M := PMemoryMedium(Context);
  Inc(M^.WriteCalls);
  if Index >= TEST_BLOCKS then Exit;
  Move(Buffer[0], M^.Blocks[LongInt(Index)][0], WSM_BLOCK_SIZE);
  Result := True;
end;

function MemoryFlush(Context: Pointer): Boolean;
var
  M: PMemoryMedium;
begin
  Result := False;
  if Context = nil then Exit;
  M := PMemoryMedium(Context);
  Inc(M^.FlushCalls);
  Result := True;
end;

procedure Reset;
begin
  FillChar(Medium, SizeOf(Medium), 0);
  Medium.FailReadIndex := -1;
  FillChar(Device, SizeOf(Device), 0);
  Device.BlockCount := TEST_BLOCKS;
  Device.BlockSize := WSM_BLOCK_SIZE;
  Device.Context := @Medium;
  Device.ReadBlock := @MemoryRead;
  Device.WriteBlock := @MemoryWrite;
  Device.Flush := @MemoryFlush;
  FillChar(Context, SizeOf(Context), 0);
  Context.RejectBlockIndex := -1;
  FillChar(Image, SizeOf(Image), 0);
  Error := freNone;
  BlockError := beNone;
end;

function WriteRecord(BlockIndex: QWord; Tag: Byte): Boolean;
var
  Payload: TBlockPayload;
  E: TBlockError;
begin
  FillChar(Payload, SizeOf(Payload), 0);
  Payload[0] := Ord('R');
  Payload[1] := Ord('E');
  Payload[2] := Ord('C');
  Payload[3] := Ord('1');
  Payload[4] := Tag;
  Result := WsmBlockWrite(Device, BlockIndex, Payload, 5, E);
end;

function ValidateRecord(Context: Pointer; BlockIndex: QWord;
  const Payload: TBlockPayload; PayloadLength: LongWord): Boolean; cdecl;
var
  C: PValidatorContext;
begin
  Result := False;
  if Context = nil then Exit;
  C := PValidatorContext(Context);
  Inc(C^.Calls);
  if (C^.RejectBlockIndex >= 0) and
     (BlockIndex = QWord(C^.RejectBlockIndex)) then Exit;
  Result := (PayloadLength = 5) and
    (Payload[0] = Ord('R')) and
    (Payload[1] = Ord('E')) and
    (Payload[2] = Ord('C')) and
    (Payload[3] = Ord('1'));
end;

function ImageCleared: Boolean;
begin
  Result := (not Image.Valid) and (Image.FirstBlock = 0) and
    (Image.ScannedBlocks = 0) and (Image.RecordCount = 0) and
    (Image.Records[0].BlockIndex = 0) and
    (Image.Records[0].PayloadLength = 0) and
    (Image.Records[0].Payload[0] = 0);
end;

procedure TestSparseReadOnlyImage;
begin
  Reset;
  Check('seed first record', WriteRecord(1, $11));
  Check('seed second record', WriteRecord(4, $22));
  Check('sparse image validates as one complete result',
    WsmFsReadOnlyLoad(Device, 0, TEST_BLOCKS, @Context, @ValidateRecord,
      Image, Error, BlockError));
  Check('published image carries validated state',
    Image.Valid and (Error = freNone) and (BlockError = beNone));
  Check('unwritten blocks are skipped, not exposed',
    (Image.ScannedBlocks = TEST_BLOCKS) and (Image.RecordCount = 2));
  Check('record order and source block indices are preserved',
    (Image.Records[0].BlockIndex = 1) and
    (Image.Records[1].BlockIndex = 4));
  Check('record payload bytes are preserved',
    (Image.Records[0].Payload[4] = $11) and
    (Image.Records[1].Payload[4] = $22));
  Check('validator receives only non-empty framed records',
    Context.Calls = 2);
end;

procedure TestAtomicValidationFailure;
begin
  Reset;
  Check('seed record before invalid record', WriteRecord(1, $33));
  Check('seed second framed record', WriteRecord(3, $44));
  Context.RejectBlockIndex := 3;
  Check('later validation failure rejects the whole image',
    not WsmFsReadOnlyLoad(Device, 0, TEST_BLOCKS, @Context,
      @ValidateRecord, Image, Error, BlockError) and
      (Error = freValidationFailed));
  Check('failed result publishes no partial records', ImageCleared);
  Check('validator saw the failing record', Context.Calls = 2);
end;

procedure TestBlockAndDeviceFailures;
begin
  Reset;
  Check('seed record before damaged block', WriteRecord(1, $55));
  Medium.Blocks[3][12] := Medium.Blocks[3][12] xor $01;
  Check('framing checksum failure aborts image',
    not WsmFsReadOnlyLoad(Device, 0, TEST_BLOCKS, @Context,
      @ValidateRecord, Image, Error, BlockError) and
      (Error = freBlockReadFailed) and
      ((BlockError = beBadMagic) or (BlockError = beChecksumMismatch)));
  Check('corrupt block leaves no visible image', ImageCleared);

  Reset;
  Check('seed record before injected I/O error', WriteRecord(1, $66));
  Medium.FailReadIndex := 3;
  Check('device read failure aborts whole image',
    not WsmFsReadOnlyLoad(Device, 0, TEST_BLOCKS, @Context,
      @ValidateRecord, Image, Error, BlockError) and
      (Error = freBlockReadFailed) and (BlockError = beDeviceReadFailed));
  Check('I/O failure leaves no visible image', ImageCleared);
end;

procedure TestBoundsAndEmptyImage;
begin
  Reset;
  Check('missing record validator is rejected',
    not WsmFsReadOnlyLoad(Device, 0, 1, @Context, nil,
      Image, Error, BlockError) and (Error = freMissingValidator));
  Check('zero block count is rejected',
    not WsmFsReadOnlyLoad(Device, 0, 0, @Context, @ValidateRecord,
      Image, Error, BlockError) and (Error = freBadRange));
  Check('range beyond device is rejected',
    not WsmFsReadOnlyLoad(Device, 5, 2, @Context, @ValidateRecord,
      Image, Error, BlockError) and (Error = freBadRange));
  Check('range arithmetic overflow is rejected',
    not WsmFsReadOnlyLoad(Device, High(QWord), 1, @Context, @ValidateRecord,
      Image, Error, BlockError) and (Error = freBadRange));
  Device.BlockCount := 1000;
  Check('scan work is bounded before any large walk',
    not WsmFsReadOnlyLoad(Device, 0, WSM_FS_READONLY_MAX_SCAN_BLOCKS + 1,
      @Context, @ValidateRecord, Image, Error, BlockError) and
      (Error = freTooManyBlocks));
  Device.BlockCount := TEST_BLOCKS;
  Device.BlockSize := 4096;
  Check('unsupported block geometry is rejected',
    not WsmFsReadOnlyLoad(Device, 0, 1, @Context, @ValidateRecord,
      Image, Error, BlockError) and (Error = freBadGeometry));

  Reset;
  Check('image containing no framed records is not published',
    not WsmFsReadOnlyLoad(Device, 0, TEST_BLOCKS, @Context,
      @ValidateRecord, Image, Error, BlockError) and
      (Error = freNoRecords) and ImageCleared);
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM K5 read-only record-image self-test');
  TestSparseReadOnlyImage;
  TestAtomicValidationFailure;
  TestBlockAndDeviceFailures;
  TestBoundsAndEmptyImage;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_FS_READONLY_SELFTEST_OK');
end.
