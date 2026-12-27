{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест сирого містка Комори: лише пам'ять, жодного реального диска. }
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_komora_blk_io_selftest;

uses
  wsm_block,
  wsm_virtio_blk,
  wsm_komora_blk_io;

const
  FakeDiskSectors = 40;
  KomoraBaseLba = 8;
  KomoraSectors = 24;

type
  TFakeDisk = record
    Sectors: array[0..FakeDiskSectors - 1] of TBlockBuffer;
    ReadCalls: LongInt;
    WriteCalls: LongInt;
    FlushCalls: LongInt;
    FailRead: Boolean;
    FailWrite: Boolean;
    FailFlush: Boolean;
    ReadFailLba: QWord;
    WriteFailLba: QWord;
  end;
  PFakeDisk = ^TFakeDisk;

var
  Disk: TFakeDisk;
  Raw: TKomoraRawDevice;
  Device: TKomoraBlockDevice;
  Bad: TKomoraRawDevice;
  Block: array[0..WSM_KOMORA_BLOCK_SIZE - 1] of Byte;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function FakeRead(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  D: PFakeDisk;
begin
  FakeRead := False;
  if Context = nil then
    Exit;
  D := PFakeDisk(Context);
  Inc(D^.ReadCalls);
  if Lba >= FakeDiskSectors then
    Exit;
  if D^.FailRead and (Lba = D^.ReadFailLba) then
    Exit;
  Buffer := D^.Sectors[LongInt(Lba)];
  FakeRead := True;
end;

function FakeWrite(Context: Pointer; Lba: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  D: PFakeDisk;
begin
  FakeWrite := False;
  if Context = nil then
    Exit;
  D := PFakeDisk(Context);
  Inc(D^.WriteCalls);
  if Lba >= FakeDiskSectors then
    Exit;
  if D^.FailWrite and (Lba = D^.WriteFailLba) then
    Exit;
  D^.Sectors[LongInt(Lba)] := Buffer;
  FakeWrite := True;
end;

function FakeFlush(Context: Pointer): Boolean;
var
  D: PFakeDisk;
begin
  FakeFlush := False;
  if Context = nil then
    Exit;
  D := PFakeDisk(Context);
  Inc(D^.FlushCalls);
  FakeFlush := not D^.FailFlush;
end;

procedure ResetDisk;
var
  I: LongInt;
begin
  FillChar(Disk, SizeOf(Disk), 0);
  for I := 0 to FakeDiskSectors - 1 do
    FillChar(Disk.Sectors[I], SizeOf(TBlockBuffer), Byte(I));
  Raw.Context := @Disk;
  Raw.SectorCount := FakeDiskSectors;
  Raw.ReadSector := @FakeRead;
  Raw.WriteSector := @FakeWrite;
  Raw.Flush := @FakeFlush;
end;

function SectorHasByte(const Data: array of Byte; Start, Count: LongInt;
  Value: Byte): Boolean;
var
  I: LongInt;
begin
  SectorHasByte := False;
  for I := Start to Start + Count - 1 do
    if Data[I] <> Value then
      Exit;
  SectorHasByte := True;
end;

function SectorsMatchBlock(const D: TFakeDisk; FirstLba: LongInt;
  const Data: array of Byte): Boolean;
var
  I, J: LongInt;
begin
  SectorsMatchBlock := False;
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
    for J := 0 to WSM_KOMORA_SECTOR_SIZE - 1 do
      if D.Sectors[FirstLba + I][J] <>
        Data[I * WSM_KOMORA_SECTOR_SIZE + J] then
        Exit;
  SectorsMatchBlock := True;
end;

procedure TestMappingAndRead;
var
  I: LongInt;
begin
  Check('three-block partition initializes',
    WsmKomoraBlockDeviceInit(Device, Raw, KomoraBaseLba, KomoraSectors) and
    (Device.BlockCount = 3));

  Check('block zero maps to sectors 8..15',
    WsmKomoraIoReadBlock(@Device, 0, @Block[0]));
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
    Check('block zero sector ' + Chr(Ord('0') + I) + ' is byte-exact',
      SectorHasByte(Block, I * WSM_KOMORA_SECTOR_SIZE,
        WSM_KOMORA_SECTOR_SIZE, Byte(KomoraBaseLba + I)));

  Check('block one maps to sectors 16..23',
    WsmKomoraIoReadBlock(@Device, 1, @Block[0]));
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
    Check('block one sector ' + Chr(Ord('0') + I) + ' is byte-exact',
      SectorHasByte(Block, I * WSM_KOMORA_SECTOR_SIZE,
        WSM_KOMORA_SECTOR_SIZE, Byte(KomoraBaseLba + WSM_KOMORA_SECTORS_PER_BLOCK + I)));

  Check('last block maps to sectors 24..31',
    WsmKomoraIoReadBlock(@Device, 2, @Block[0]));
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
    Check('last block sector ' + Chr(Ord('0') + I) + ' is byte-exact',
      SectorHasByte(Block, I * WSM_KOMORA_SECTOR_SIZE,
        WSM_KOMORA_SECTOR_SIZE, Byte(KomoraBaseLba + 2 * WSM_KOMORA_SECTORS_PER_BLOCK + I)));
end;

procedure TestAtomicReadFailure;
var
  I: LongInt;
begin
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
  begin
    FillChar(Block, SizeOf(Block), $AA);
    Disk.FailRead := True;
    Disk.ReadFailLba := KomoraBaseLba + QWord(I);
    Disk.ReadCalls := 0;
    Check('read failure at sector ' + Chr(Ord('0') + I) + ' is returned',
      not WsmKomoraIoReadBlock(@Device, 0, @Block[0]));
    Check('failed read at sector ' + Chr(Ord('0') + I) + ' leaves buffer unchanged',
      SectorHasByte(Block, 0, SizeOf(Block), $AA));
    Check('read stops at first failure ' + Chr(Ord('0') + I),
      Disk.ReadCalls = I + 1);
  end;
  Disk.FailRead := False;
end;

procedure TestWriteAndFlush;
var
  I: LongInt;
begin
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
    FillChar(Block[I * WSM_KOMORA_SECTOR_SIZE],
      WSM_KOMORA_SECTOR_SIZE, Byte($A0 + I));

  Disk.WriteCalls := 0;
  Disk.FlushCalls := 0;
  Check('write emits exactly eight raw sectors',
    WsmKomoraIoWriteBlock(@Device, 1, @Block[0]) and
    (Disk.WriteCalls = WSM_KOMORA_SECTORS_PER_BLOCK));
  Check('write is byte-exact at sectors 16..23',
    SectorsMatchBlock(Disk, 16, Block));
  Check('block write does not flush implicitly', Disk.FlushCalls = 0);

  Check('transaction can request explicit flush',
    WsmKomoraIoFlush(@Device) and (Disk.FlushCalls = 1));
  Disk.FailFlush := True;
  Check('flush failure is propagated', not WsmKomoraIoFlush(@Device));
  Check('failed flush is counted once', Disk.FlushCalls = 2);
  Disk.FailFlush := False;
end;

procedure TestWriteFailureStops;
var
  I: LongInt;
begin
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
  begin
    Disk.FailWrite := True;
    Disk.WriteFailLba := KomoraBaseLba + QWord(I);
    Disk.WriteCalls := 0;
    Disk.FlushCalls := 0;
    Check('write failure at sector ' + Chr(Ord('0') + I) + ' is returned',
      not WsmKomoraIoWriteBlock(@Device, 0, @Block[0]));
    Check('write stops at first failure ' + Chr(Ord('0') + I),
      Disk.WriteCalls = I + 1);
    Check('failed block write does not flush ' + Chr(Ord('0') + I),
      Disk.FlushCalls = 0);
  end;
  Disk.FailWrite := False;
end;

procedure TestBoundsAndGeometry;
var
  Calls: LongInt;
begin
  Calls := Disk.ReadCalls + Disk.WriteCalls;
  Check('block past partition is rejected before I/O',
    not WsmKomoraIoReadBlock(@Device, Device.BlockCount, @Block[0]));
  Check('write past partition is rejected before I/O',
    not WsmKomoraIoWriteBlock(@Device, Device.BlockCount, @Block[0]));
  Check('overflowing block index is rejected before I/O',
    not WsmKomoraIoWriteBlock(@Device, High(QWord), @Block[0]));
  Check('out-of-range requests made no callbacks',
    Calls = Disk.ReadCalls + Disk.WriteCalls);
  Check('nil read buffer is rejected',
    not WsmKomoraIoReadBlock(@Device, 0, nil));
  Check('nil device context is rejected',
    not WsmKomoraIoReadBlock(nil, 0, @Block[0]));

  Check('unaligned partition base is rejected',
    not WsmKomoraBlockDeviceInit(Device, Raw, 9, 24));
  Check('partition starting at device end is rejected',
    not WsmKomoraBlockDeviceInit(Device, Raw, FakeDiskSectors, 8));
  Check('partition extending beyond capacity is rejected',
    not WsmKomoraBlockDeviceInit(Device, Raw, 32, 16));
  Check('partial 4-KiB final block is rejected',
    not WsmKomoraBlockDeviceInit(Device, Raw, 8, 17));

  Bad := Raw;
  Bad.ReadSector := nil;
  Check('missing raw read callback is rejected',
    not WsmKomoraBlockDeviceInit(Device, Bad, 8, 24));
  Bad := Raw;
  Bad.WriteSector := nil;
  Check('missing raw write callback is rejected',
    not WsmKomoraBlockDeviceInit(Device, Bad, 8, 24));
  Bad := Raw;
  Bad.Flush := nil;
  Check('missing FLUSH callback is rejected',
    not WsmKomoraBlockDeviceInit(Device, Bad, 8, 24));
  Bad := Raw;
  Bad.SectorCount := High(QWord);
  Check('base plus length overflow is rejected',
    not WsmKomoraBlockDeviceInit(Device, Bad, High(QWord) - 7, 16));
  Bad := Raw;
  Bad.Context := nil;
  Check('missing raw device context is rejected',
    not WsmKomoraBlockDeviceInit(Device, Bad, 8, 24));
end;

var
  Virtio: TVirtioBlkDevice;
  EmptyRaw: TKomoraRawDevice;

begin
  Checks := 0;
  Failures := 0;
  ResetDisk;

  Check('raw VirtIO bridge refuses an uninitialized device',
    not WsmKomoraRawDeviceFromVirtio(Virtio, EmptyRaw));
  Check('failed VirtIO bridge clears its output',
    (EmptyRaw.Context = nil) and (EmptyRaw.SectorCount = 0) and
    (not Assigned(EmptyRaw.ReadSector)));

  Check('valid test partition initializes',
    WsmKomoraBlockDeviceInit(Device, Raw, KomoraBaseLba, KomoraSectors));
  TestBoundsAndGeometry;
  ResetDisk;
  Check('valid test partition reinitializes after negative geometry tests',
    WsmKomoraBlockDeviceInit(Device, Raw, KomoraBaseLba, KomoraSectors));
  TestMappingAndRead;
  TestAtomicReadFailure;
  TestWriteAndFlush;
  TestWriteFailureStops;

  WriteLn('WSM_KOMORA_BLK_IO_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
