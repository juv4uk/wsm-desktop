{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 block-layer self-test: framing, bounds, corruption and failure propagation. }
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

program wsm_block_selftest;

uses
  wsm_block;

const
  TestBlockCount = 4;

type
  TMemoryMedium = record
    Blocks: array[0..TestBlockCount - 1] of TBlockBuffer;
    ReadCalls: LongInt;
    WriteCalls: LongInt;
    FlushCalls: LongInt;
    FailRead: Boolean;
    FailWrite: Boolean;
    FailFlush: Boolean;
  end;
  PMemoryMedium = ^TMemoryMedium;

var
  Medium: TMemoryMedium;
  Device: TBlockDevice;
  Checks: LongInt;
  Failures: LongInt;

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
  MemoryRead := False;
  M := PMemoryMedium(Context);
  if M = nil then
    Exit;
  Inc(M^.ReadCalls);
  if M^.FailRead or (Index >= TestBlockCount) then
    Exit;
  Move(M^.Blocks[LongInt(Index)][0], Buffer[0], WSM_BLOCK_SIZE);
  MemoryRead := True;
end;

function MemoryWrite(Context: Pointer; Index: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  M: PMemoryMedium;
begin
  MemoryWrite := False;
  M := PMemoryMedium(Context);
  if M = nil then
    Exit;
  Inc(M^.WriteCalls);
  if M^.FailWrite or (Index >= TestBlockCount) then
    Exit;
  Move(Buffer[0], M^.Blocks[LongInt(Index)][0], WSM_BLOCK_SIZE);
  MemoryWrite := True;
end;

function MemoryFlush(Context: Pointer): Boolean;
var
  M: PMemoryMedium;
begin
  MemoryFlush := False;
  M := PMemoryMedium(Context);
  if M = nil then
    Exit;
  Inc(M^.FlushCalls);
  MemoryFlush := not M^.FailFlush;
end;

procedure Reset;
begin
  FillChar(Medium, SizeOf(Medium), 0);
  FillChar(Device, SizeOf(Device), 0);
  Device.BlockCount := TestBlockCount;
  Device.BlockSize := WSM_BLOCK_SIZE;
  Device.Context := @Medium;
  Device.ReadBlock := @MemoryRead;
  Device.WriteBlock := @MemoryWrite;
  Device.Flush := @MemoryFlush;
  Checks := 0;
  Failures := 0;
end;

function BuffersEqual(const A, B: TBlockBuffer): Boolean;
var
  I: LongInt;
begin
  for I := 0 to WSM_BLOCK_SIZE - 1 do
    if A[I] <> B[I] then
      begin BuffersEqual := False; Exit; end;
  BuffersEqual := True;
end;

procedure PutLength(var Buffer: TBlockBuffer; Value: LongWord);
begin
  Buffer[8] := Byte(Value and $FF);
  Buffer[9] := Byte((Value shr 8) and $FF);
  Buffer[10] := Byte((Value shr 16) and $FF);
  Buffer[11] := Byte((Value shr 24) and $FF);
end;

procedure TestRoundTripAndEncoding;
var
  Payload, ReadBack: TBlockPayload;
  LengthRead: LongWord;
  Error: TBlockError;
  FirstImage: TBlockBuffer;
begin
  FillChar(Payload, SizeOf(Payload), 0);
  Payload[0] := Ord('h');
  Payload[1] := Ord('e');
  Payload[2] := Ord('l');
  Payload[3] := Ord('l');
  Payload[4] := Ord('o');

  Check('write payload and flush',
    WsmBlockWrite(Device, 0, Payload, 5, Error) and (Error = beNone));
  Check('write callback and flush each run once',
    (Medium.WriteCalls = 1) and (Medium.FlushCalls = 1));
  Check('header is WSMB version 1',
    (Medium.Blocks[0][0] = Ord('W')) and
    (Medium.Blocks[0][1] = Ord('S')) and
    (Medium.Blocks[0][2] = Ord('M')) and
    (Medium.Blocks[0][3] = Ord('B')) and
    (Medium.Blocks[0][4] = 1));
  Check('reserved header bytes are zero',
    (Medium.Blocks[0][5] = 0) and
    (Medium.Blocks[0][6] = 0) and
    (Medium.Blocks[0][7] = 0));
  Check('payload length is little-endian 5',
    (Medium.Blocks[0][8] = 5) and
    (Medium.Blocks[0][9] = 0) and
    (Medium.Blocks[0][10] = 0) and
    (Medium.Blocks[0][11] = 0));
  { FNV-1a-32("hello") = 0x4f9f2cab; bytes are stored little-endian. }
  Check('checksum matches FNV-1a hello vector',
    (Medium.Blocks[0][12] = $AB) and
    (Medium.Blocks[0][13] = $2C) and
    (Medium.Blocks[0][14] = $9F) and
    (Medium.Blocks[0][15] = $4F));

  FillChar(ReadBack, SizeOf(ReadBack), $A5);
  LengthRead := 99;
  Check('read a valid block',
    WsmBlockRead(Device, 0, ReadBack, LengthRead, Error) and (Error = beNone));
  Check('round-trip returns exact length and bytes',
    (LengthRead = 5) and
    (ReadBack[0] = Ord('h')) and
    (ReadBack[1] = Ord('e')) and
    (ReadBack[2] = Ord('l')) and
    (ReadBack[3] = Ord('l')) and
    (ReadBack[4] = Ord('o')) and
    (ReadBack[5] = 0));

  FirstImage := Medium.Blocks[0];
  Check('same payload produces deterministic sector bytes',
    WsmBlockWrite(Device, 1, Payload, 5, Error) and
    (Error = beNone) and BuffersEqual(FirstImage, Medium.Blocks[1]));
  Check('caller payload remains unchanged',
    (Payload[0] = Ord('h')) and (Payload[4] = Ord('o')));
end;

procedure TestUnwrittenAndBounds;
var
  Payload: TBlockPayload;
  PayloadLength: LongWord;
  Error: TBlockError;
  ReadsBefore, WritesBefore: LongInt;
begin
  Check('all-zero block is explicitly unwritten',
    not WsmBlockRead(Device, 2, Payload, PayloadLength, Error) and
    (Error = beUnwritten) and (PayloadLength = 0));

  ReadsBefore := Medium.ReadCalls;
  Check('out-of-range read is refused before device access',
    not WsmBlockRead(Device, TestBlockCount, Payload, PayloadLength, Error) and
    (Error = beOutOfRange) and (Medium.ReadCalls = ReadsBefore));

  WritesBefore := Medium.WriteCalls;
  Check('out-of-range write is refused before device access',
    not WsmBlockWrite(Device, TestBlockCount, Payload, 0, Error) and
    (Error = beOutOfRange) and (Medium.WriteCalls = WritesBefore));

  WritesBefore := Medium.WriteCalls;
  Check('oversized payload is refused',
    not WsmBlockWrite(Device, 2, Payload, WSM_BLOCK_PAYLOAD_SIZE + 1, Error) and
    (Error = bePayloadTooLarge));
  Check('oversized payload never reaches device',
    Medium.WriteCalls = WritesBefore);

  Device.BlockCount := 0;
  Check('zero block count is invalid geometry',
    not WsmBlockRead(Device, 0, Payload, PayloadLength, Error) and
    (Error = beBadGeometry));
  Device.BlockCount := TestBlockCount;

  Device.BlockSize := 4096;
  Check('non-512 geometry is rejected by Q6b profile',
    not WsmBlockRead(Device, 0, Payload, PayloadLength, Error) and
    (Error = beBadGeometry));
  Device.BlockSize := WSM_BLOCK_SIZE;
end;

procedure TestCorruptHeaders;
var
  Payload, ReadBack: TBlockPayload;
  PayloadLength: LongWord;
  Error: TBlockError;
  Good: TBlockBuffer;
begin
  FillChar(Payload, SizeOf(Payload), 0);
  Payload[0] := Ord('x');
  Check('create corruption fixture',
    WsmBlockWrite(Device, 0, Payload, 1, Error) and (Error = beNone));
  Good := Medium.Blocks[0];

  Medium.Blocks[0][0] := Ord('X');
  Check('bad magic is rejected',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beBadMagic));
  Medium.Blocks[0] := Good;

  Medium.Blocks[0][4] := 2;
  Check('unsupported version is rejected',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beUnsupportedVersion));
  Medium.Blocks[0] := Good;

  Medium.Blocks[0][5] := 1;
  Check('non-zero reserved header byte is rejected',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beReservedBytesSet));
  Medium.Blocks[0] := Good;

  PutLength(Medium.Blocks[0], WSM_BLOCK_PAYLOAD_SIZE + 1);
  Check('declared payload above capacity is rejected',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = bePayloadTooLarge));
  Medium.Blocks[0] := Good;

  Medium.Blocks[0][WSM_BLOCK_HEADER_SIZE] := Ord('y');
  Check('payload corruption is rejected by checksum',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beChecksumMismatch));
  Medium.Blocks[0] := Good;

  Medium.Blocks[0][WSM_BLOCK_HEADER_SIZE + 1] := 1;
  Check('non-zero padding is rejected',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beNonZeroPadding));
  Medium.Blocks[0] := Good;
end;

procedure TestCallbackFailures;
var
  Payload, ReadBack: TBlockPayload;
  PayloadLength: LongWord;
  Error: TBlockError;
  WritesBefore, FlushesBefore: LongInt;
begin
  FillChar(Payload, SizeOf(Payload), 0);

  Medium.FailRead := True;
  Check('device read failure is propagated',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beDeviceReadFailed));
  Medium.FailRead := False;

  WritesBefore := Medium.WriteCalls;
  FlushesBefore := Medium.FlushCalls;
  Medium.FailWrite := True;
  Check('device write failure is propagated',
    not WsmBlockWrite(Device, 0, Payload, 0, Error) and
    (Error = beDeviceWriteFailed));
  Check('failed write is not followed by flush',
    (Medium.WriteCalls = WritesBefore + 1) and
    (Medium.FlushCalls = FlushesBefore));
  Medium.FailWrite := False;

  Medium.FailFlush := True;
  Check('flush failure is propagated after a successful write',
    not WsmBlockWrite(Device, 0, Payload, 0, Error) and
    (Error = beFlushFailed));
  Medium.FailFlush := False;

  Device.ReadBlock := nil;
  Check('missing read callback is refused',
    not WsmBlockRead(Device, 0, ReadBack, PayloadLength, Error) and
    (Error = beReadUnavailable));
  Device.ReadBlock := @MemoryRead;

  Device.WriteBlock := nil;
  Check('missing write callback is refused',
    not WsmBlockWrite(Device, 0, Payload, 0, Error) and
    (Error = beWriteUnavailable));
  Device.WriteBlock := @MemoryWrite;

  Device.Flush := nil;
  Check('missing flush callback fails closed',
    not WsmBlockWrite(Device, 0, Payload, 0, Error) and
    (Error = beFlushFailed));
  Device.Flush := @MemoryFlush;
end;

begin
  Reset;
  WriteLn('WSM K5 block-layer self-test');
  TestRoundTripAndEncoding;
  TestUnwrittenAndBounds;
  TestCorruptHeaders;
  TestCallbackFailures;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_BLOCK_SELFTEST_OK');
end.
