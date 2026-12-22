{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: перевірка мосту з восьми секторів 512 байтів у блок «Комори» 4096 байтів.
  Тільки пам'ять; жодного пристрою чи запису.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_kernel_komora_selftest;

uses
  SysUtils,
  wsm_block,
  wsm.kernel_gpt,
  wsm.kernel_komora,
  wsm_komora_read,
  wsm_komora_build,
  wsm_komora_fixture,
  wsm_komora_types,
  wsm_virtio_blk;

const
  { Геометрія GPT-образу в пам'яті для шляху «GPT -> Комора». }
  GptDeviceSectors = 8192;
  GptFirstUsableLba = 34;
  GptLinuxFirstLba = 2048;
  GptEntries = 128;
  GptEntryBytes = 128;
  LinuxDataGuid: array[0..15] of Byte = (
    $AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4
  );

type
  TSectors = array[0..15] of TBlockBuffer;
  PSectors = ^TSectors;
  { Пристрій у пам'яті: сирі сектори 512 байтів плюс заявлена місткість.
    Читання за місткістю відмовляє, як це робить VirtIO-шлях у ядрі. }
  TMemDevice = record
    Data: array of Byte;
    Sectors: QWord;
  end;

var
  Sectors: TSectors;
  Source: TKomoraSectorSource;
  Block: array[0..4095] of Byte;
  Checks, Failures: LongInt;
  FailLba: LongInt;
  ReadCalls: LongInt;
  MemDevice: TMemDevice;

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

function FakeReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Inc(ReadCalls);
  Result := False;
  if (Context = nil) or (Lba >= 16) then
    Exit;
  if (FailLba >= 0) and (Lba = QWord(FailLba)) then
    Exit;
  Buffer := PSectors(Context)^[Lba];
  Result := True;
end;

{ Хостовий секторний адаптер для того самого API, який у ядрі викликає VirtIO. }
function FakeImageReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Builder: TKomoraBuilder;
  Offset: QWord;
begin
  Result := False;
  if Context = nil then
    Exit;
  Builder := TKomoraBuilder(Context);
  if Lba >= Builder.Total * 8 then
    Exit;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(Builder.Image)) then
    Exit;
  Move(Builder.Image[PtrUInt(Offset)], Buffer[0], SizeOf(Buffer));
  Result := True;
end;

function BufferEqualsText(const Data: array of Byte;
  const Expected: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := Length(Data) >= Length(Expected);
  if not Result then
    Exit;
  for I := 1 to Length(Expected) do
    if Data[I - 1] <> Byte(Expected[I]) then
      Exit(False);
  Result := True;
end;

{ ---------- GPT-образ у пам'яті: справжній шлях GPT -> «Комора» ---------- }

procedure DeviceAllocate(Sectors: QWord);
begin
  MemDevice.Sectors := Sectors;
  SetLength(MemDevice.Data, Sectors * 512);
  if Length(MemDevice.Data) > 0 then
    FillChar(MemDevice.Data[0], Length(MemDevice.Data), 0);
end;

procedure PutAbsLe32(Offset: QWord; Value: LongWord);
begin
  MemDevice.Data[Offset] := Byte(Value);
  MemDevice.Data[Offset + 1] := Byte(Value shr 8);
  MemDevice.Data[Offset + 2] := Byte(Value shr 16);
  MemDevice.Data[Offset + 3] := Byte(Value shr 24);
end;

procedure PutAbsLe64(Offset: QWord; Value: QWord);
begin
  PutAbsLe32(Offset, LongWord(Value));
  PutAbsLe32(Offset + 4, LongWord(Value shr 32));
end;

function CrcByte(Crc: LongWord; Value: Byte): LongWord;
var
  I: LongWord;
begin
  Result := Crc xor Value;
  for I := 0 to 7 do
    if (Result and 1) <> 0 then
      Result := (Result shr 1) xor LongWord($EDB88320)
    else
      Result := Result shr 1;
end;

function DeviceTableCrc: LongWord;
var
  Crc: LongWord;
  I: LongWord;
begin
  Crc := LongWord($FFFFFFFF);
  for I := 0 to GptEntries * GptEntryBytes - 1 do
    Crc := CrcByte(Crc, MemDevice.Data[2 * 512 + I]);
  Result := Crc xor LongWord($FFFFFFFF);
end;

function DeviceHeaderCrc: LongWord;
var
  Crc: LongWord;
  I: LongWord;
begin
  Crc := LongWord($FFFFFFFF);
  for I := 0 to 91 do
    if (I >= 16) and (I <= 19) then
      Crc := CrcByte(Crc, 0)
    else
      Crc := CrcByte(Crc, MemDevice.Data[512 + I]);
  Result := Crc xor LongWord($FFFFFFFF);
end;

{ Захисний MBR, основний заголовок і таблиця з Parts. Резервна GPT не потрібна:
  wsm.kernel_gpt читає лише первинну. }
procedure GptBuildDevice(TotalSectors: QWord;
  const Parts: array of TGptPartition);
var
  I, E: LongInt;
  Off: QWord;
begin
  DeviceAllocate(TotalSectors);
  MemDevice.Data[450] := $EE;
  PutAbsLe32(454, 1);
  PutAbsLe32(458, $FFFFFFFF);
  MemDevice.Data[510] := $55;
  MemDevice.Data[511] := $AA;

  MemDevice.Data[512] := Ord('E');
  MemDevice.Data[513] := Ord('F');
  MemDevice.Data[514] := Ord('I');
  MemDevice.Data[515] := Ord(' ');
  MemDevice.Data[516] := Ord('P');
  MemDevice.Data[517] := Ord('A');
  MemDevice.Data[518] := Ord('R');
  MemDevice.Data[519] := Ord('T');
  PutAbsLe32(512 + 8, $00010000);
  PutAbsLe32(512 + 12, 92);
  PutAbsLe64(512 + 24, 1);
  PutAbsLe64(512 + 32, TotalSectors - 1);
  PutAbsLe64(512 + 40, GptFirstUsableLba);
  PutAbsLe64(512 + 48, TotalSectors - 34);
  for I := 0 to 15 do
    MemDevice.Data[512 + 56 + I] := Byte(I + 1);
  PutAbsLe64(512 + 72, 2);
  PutAbsLe32(512 + 80, GptEntries);
  PutAbsLe32(512 + 84, GptEntryBytes);

  for E := 0 to High(Parts) do
  begin
    Off := 2 * 512 + QWord(E) * GptEntryBytes;
    for I := 0 to 15 do
      MemDevice.Data[Off + I] := LinuxDataGuid[I];
    for I := 0 to 15 do
      MemDevice.Data[Off + 16 + I] := Byte($40 + E + I);
    PutAbsLe64(Off + 32, Parts[E].FirstLba);
    PutAbsLe64(Off + 40, Parts[E].LastLba);
  end;

  PutAbsLe32(512 + 88, DeviceTableCrc);
  PutAbsLe32(512 + 16, DeviceHeaderCrc);
end;

procedure DevicePutVolume(FirstLba: QWord; const Image: array of Byte);
begin
  if Length(Image) = 0 then
    Exit;
  Move(Image[0], MemDevice.Data[FirstLba * 512], Length(Image));
end;

function DeviceReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Result := False;
  if Context = nil then
    Exit;
  if Lba >= MemDevice.Sectors then
    Exit;
  Move(MemDevice.Data[Lba * 512], Buffer[0], SizeOf(Buffer));
  Result := True;
end;

function DeviceSource(SectorCount: QWord): TKomoraSectorSource;
begin
  Result.ReadSector := @DeviceReadSector;
  Result.Context := @MemDevice;
  Result.SectorCount := SectorCount;
end;

function OpenGptPartition(const SectorSource: TKomoraSectorSource;
  out FirstLba, PartitionSectors, Generation, RingCount: QWord;
  out GptError: TGptError): Integer;
begin
  Result := WsmKernelKomoraOpenGptPartition(SectorSource, FirstLba,
    PartitionSectors, Generation, RingCount, GptError);
end;

{ GPT-шлях: відкриття справжнього розділу, межі, хвіст і всі відмови.
  Кожен випадок звіряє точний код «Комори» й точний код GPT. }
procedure CheckGptPartitionOpen;
var
  Builder: TKomoraBuilder;
  Volume: array of Byte;
  Parts: array of TGptPartition;
  Gen, Rings, FirstLba, PartSectors, Got: QWord;
  GptError: TGptError;
  Rc: Integer;
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  Path, Expected: RawByteString;
  FileData: array[0..8191] of Byte;
  Dev: TVirtioBlkDevice;
  NilSource: TKomoraSectorSource;
  BoundarySource: TKomoraSectorSource;
begin
  { Спільний образ: 256 блоків, три покоління, три кільця. }
  Builder := TKomoraBuilder.Create(256);
  try
    Builder.IndexFanout := 3;
    Builder.AddPackage(KbKey(1), BuildFirstTree);
    Builder.Commit('first');
    Builder.Commit('second');
    Builder.Commit('third');
    Volume := Builder.Image;
  finally
    Builder.Free;
  end;
  Key := KbKey(1);

  { 1. Один справжній розділ Linux data, образ рівно 256 блоків (2048 секторів). }
  SetLength(Parts, 1);
  Parts[0].FirstLba := GptLinuxFirstLba;
  Parts[0].LastLba := GptLinuxFirstLba + 256 * 8 - 1;
  GptBuildDevice(GptDeviceSectors, Parts);
  DevicePutVolume(GptLinuxFirstLba, Volume);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('GPT path opens a single Linux data partition', Rc = KmOk);
  Check('GPT path reports gpeOk', GptError = gpeOk);
  Check('GPT path reports the exact partition LBA range',
    (FirstLba = GptLinuxFirstLba) and (PartSectors = 256 * 8));
  Check('GPT path selects generation 3 and all three rings',
    (Gen = 3) and (Rings = 3));

  Rc := WsmKernelKomoraPackage(Key, Root);
  Check('GPT path looks up a package by content hash', Rc = KmOk);
  if Rc = KmOk then
  begin
    Path := 'README';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('GPT path resolves an inline file', Rc = KmOk);
    if Rc = KmOk then
    begin
      Expected := 'readme text';
      FillChar(FileData, SizeOf(FileData), $AA);
      Got := 0;
      Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
        @FileData[0], Got);
      Check('GPT path reads file bytes intact',
        (Rc = KmOk) and (Got = QWord(Length(Expected))) and
        BufferEqualsText(FileData, Expected));
      Got := 1;
      Rc := WsmKernelKomoraReadFile(Entry, Length(Expected), 64,
        @FileData[0], Got);
      Check('read at the file end clamps to zero bytes', (Rc = KmOk) and
        (Got = 0));
      Got := 0;
      Rc := WsmKernelKomoraReadFile(Entry, Length(Expected) - 1, 64,
        @FileData[0], Got);
      Check('read straddling the file end returns only the byte inside',
        (Rc = KmOk) and (Got = 1) and (FileData[0] = Byte('t')));
    end;
  end;

  { 2. Хвіст розділу коротший за блок 4096 байтів: 2053 = 256*8 + 5 секторів. }
  Parts[0].LastLba := GptLinuxFirstLba + 256 * 8 + 4;
  GptBuildDevice(GptDeviceSectors, Parts);
  DevicePutVolume(GptLinuxFirstLba, Volume);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('opens a partition whose tail is shorter than one 4096-byte block',
    Rc = KmOk);
  Check('short-tail case reports gpeOk', GptError = gpeOk);
  Check('short-tail case reports the whole partition, not whole blocks only',
    (FirstLba = GptLinuxFirstLba) and (PartSectors = 256 * 8 + 5));
  Check('short-tail case still selects generation 3 and three rings',
    (Gen = 3) and (Rings = 3));

  { 3. Межа розділу в блоках: останній повний блок є, наступного немає. }
  BoundarySource := DeviceSource(256 * 8);
  Check('last whole block inside the partition is readable',
    WsmKomoraReadBlockFromSectors(@BoundarySource, 255, @Block[0]));
  Check('block one past the partition boundary is rejected',
    not WsmKomoraReadBlockFromSectors(@BoundarySource, 256, @Block[0]));
  BoundarySource := DeviceSource(256 * 8 + 5);
  Check('a partial tail does not become an extra block',
    not WsmKomoraReadBlockFromSectors(@BoundarySource, 256, @Block[0]));

  { 4. Неготовий пристрій: відмова й скидання попереднього тому. }
  FillChar(Dev, SizeOf(Dev), 0);
  Rc := WsmKernelKomoraOpenGptDevice(Dev, FirstLba, PartSectors, Gen, Rings,
    GptError);
  Check('rejects a device that is not ready', Rc = KmErrArg);
  Check('not-ready device reports gpeArgument', GptError = gpeArgument);
  Check('not-ready device zeroes every reported value',
    (FirstLba = 0) and (PartSectors = 0) and (Gen = 0) and (Rings = 0));
  Check('not-ready device drops the previously open volume',
    WsmKernelKomoraPackage(Key, Root) = KmErrNoVolume);

  { 5. Немає джерела секторів: відмова до будь-якого читання. }
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('reopens the volume through the GPT path', Rc = KmOk);
  NilSource.ReadSector := @DeviceReadSector;
  NilSource.Context := nil;
  NilSource.SectorCount := GptDeviceSectors;
  Rc := OpenGptPartition(NilSource, FirstLba, PartSectors, Gen, Rings,
    GptError);
  Check('rejects a nil sector context', Rc = KmErrArg);
  Check('nil sector context reports gpeArgument', GptError = gpeArgument);

  { 6. Розділ, менший за мінімум «Комори» 256 блоків: 2040 секторів = 255 блоків. }
  Parts[0].FirstLba := GptLinuxFirstLba;
  Parts[0].LastLba := GptLinuxFirstLba + 255 * 8 - 1;
  GptBuildDevice(GptDeviceSectors, Parts);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('rejects a partition smaller than 256 Komora blocks',
    Rc = KmErrArg);
  Check('small-partition case still reports gpeOk from the GPT reader',
    GptError = gpeOk);
  Check('small-partition case reports the exact partition range',
    (FirstLba = GptLinuxFirstLba) and (PartSectors = 255 * 8));
  Check('a failed open leaves no volume behind',
    WsmKernelKomoraPackage(Key, Root) = KmErrNoVolume);

  { 7. Жодного розділу Linux data. }
  SetLength(Parts, 0);
  GptBuildDevice(GptDeviceSectors, Parts);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('reports zero Linux data partitions as KmErrNotFound',
    Rc = KmErrNotFound);
  Check('zero-partition case reports gpeNotFound', GptError = gpeNotFound);

  { 8. Два розділи Linux data. }
  SetLength(Parts, 2);
  Parts[0].FirstLba := GptLinuxFirstLba;
  Parts[0].LastLba := GptLinuxFirstLba + 2047;
  Parts[1].FirstLba := GptLinuxFirstLba + 2048;
  Parts[1].LastLba := GptLinuxFirstLba + 4095;
  GptBuildDevice(GptDeviceSectors, Parts);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('reports two Linux data partitions as KmErrNotFound',
    Rc = KmErrNotFound);
  Check('two-partition case reports gpeMultiple', GptError = gpeMultiple);

  { 9. Межа розділу за межами пристрою: LastLba = останній LBA диска. }
  SetLength(Parts, 1);
  Parts[0].FirstLba := GptLinuxFirstLba;
  Parts[0].LastLba := GptDeviceSectors - 1;
  GptBuildDevice(GptDeviceSectors, Parts);
  Rc := OpenGptPartition(DeviceSource(GptDeviceSectors), FirstLba,
    PartSectors, Gen, Rings, GptError);
  Check('reports a partition outside the device as KmErrNotFound',
    Rc = KmErrNotFound);
  Check('out-of-device case reports gpeBounds', GptError = gpeBounds);
end;

procedure CheckKomoraFileRead;
var
  Builder: TKomoraBuilder;
  Generation, Rings, Got: QWord;
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  Path, Expected: RawByteString;
  FileData: array[0..8191] of Byte;
  Rc: Integer;
begin
  Builder := TKomoraBuilder.Create(256);
  try
    Builder.IndexFanout := 3;
    Builder.AddPackage(KbKey(1), BuildFirstTree);
    Builder.Commit('first');
    Builder.Commit('second');
    Builder.Commit('third');

    Source.ReadSector := @FakeImageReadSector;
    Source.Context := Builder;
    Source.SectorCount := Builder.Total * 8;

    Rc := WsmKernelKomoraOpenSource(Source, Generation, Rings);
    Check('opens a Komora volume through the kernel sector API', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    Check('selects generation 3 and all three rings',
      (Generation = 3) and (Rings = 3));

    Key := KbKey(1);
    Rc := WsmKernelKomoraPackage(Key, Root);
    Check('looks up package by its content hash', Rc = KmOk);
    if Rc <> KmOk then
      Exit;

    Path := 'README';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves an inline file path', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    FillChar(FileData, SizeOf(FileData), $AA);
    Expected := 'readme text';
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads inline file with exact bytes',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));

    Path := 'bin/run';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves a nested file path', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    Expected := Pseudo(1, 5000);
    FillChar(FileData, SizeOf(FileData), $AA);
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads and verifies a two-block Merkle file',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));
  finally
    Builder.Free;
  end;
end;

function SectorHasByte(const Data: array of Byte; Start, Count: LongInt;
  Value: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := Start to Start + Count - 1 do
    if Data[I] <> Value then
      Exit;
  Result := True;
end;

var
  I: LongInt;

begin
  Checks := 0;
  Failures := 0;
  FailLba := -1;
  ReadCalls := 0;
  FillChar(Sectors, SizeOf(Sectors), 0);
  for I := 0 to High(Sectors) do
    FillChar(Sectors[I], SizeOf(TBlockBuffer), I + 1);

  Source.ReadSector := @FakeReadSector;
  Source.Context := @Sectors;
  Source.SectorCount := 16;

  Check('8 sectors become one 4096-byte block',
    WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
  for I := 0 to 7 do
    Check('sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 1)));

  Check('second 4096-byte block is readable',
    WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));
  for I := 0 to 7 do
    Check('second block sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 9)));

  { Failure at each LBA must not publish any part of the 4-KiB block. }
  for I := 0 to 7 do
  begin
    FillChar(Block, SizeOf(Block), $AA);
    FailLba := I;
    ReadCalls := 0;
    Check('rejects failed sector ' + IntToStr(I),
      not WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
    Check('failed sector ' + IntToStr(I) + ' leaves caller buffer unchanged',
      SectorHasByte(Block, 0, SizeOf(Block), $AA));
    Check('stops after failed sector ' + IntToStr(I),
      ReadCalls = I + 1);
  end;
  FailLba := -1;

  Check('rejects a block outside device capacity',
    not WsmKomoraReadBlockFromSectors(@Source, 2, @Block[0]));
  Check('rejects overflowing block number',
    not WsmKomoraReadBlockFromSectors(@Source, High(QWord), @Block[0]));
  Check('rejects missing callback',
    not WsmKomoraReadBlockFromSectors(nil, 0, @Block[0]));
  Check('rejects nil output buffer',
    not WsmKomoraReadBlockFromSectors(@Source, 0, nil));

  Source.SectorCount := 15;
  Check('rejects a truncated final block',
    not WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));

  CheckKomoraFileRead;
  CheckGptPartitionOpen;

  WriteLn('WSM_KERNEL_KOMORA_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
