{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: read-only місток від 512-байтових секторів до блоків «Комори» 4096 байтів.

  wsm_komora_read лишається єдиним читачем формату. Цей модуль лише з'єднує його
  з VirtIO-blk, зберігає перевірений корінь і відкриває пакет/файл через API читача.
  Запису тут навмисно немає. Дані з диска віддаються лише після перевірки SHA-256.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm.kernel_komora;

interface

uses
  wsm_block,
  wsm_komora_read,
  wsm_komora_types,
  wsm.kernel_gpt,
  wsm_virtio_blk;

type
  TKomoraSectorRead = TGptReadSector;

  TKomoraSectorSource = record
    ReadSector: TKomoraSectorRead;
    Context: Pointer;
    SectorCount: QWord;
  end;

{ Читає один сирий блок «Комори» (8 послідовних секторів по 512 байтів). }
function WsmKomoraReadBlockFromSectors(Context: Pointer; Block: QWord;
  Buf: Pointer): Boolean;

{ Відкрити том через довільне джерело секторів. Джерело копіюється у стан модуля. }
function WsmKernelKomoraOpenSource(const SectorSource: TKomoraSectorSource;
  out Generation, RingCount: QWord): Integer;

{ Знайти Linux data GPT partition і відкрити Комору в його межах. }
function WsmKernelKomoraOpenGptPartition(const SectorSource: TKomoraSectorSource;
  out FirstLba, PartitionSectors, Generation, RingCount: QWord;
  out GptError: TGptError): Integer;

{ Відкрити том на VirtIO і перевірити чинний корінь та таблицю кілець. Тільки читання. }
function WsmKernelKomoraOpen(var Device: TVirtioBlkDevice;
  out Generation, RingCount: QWord): Integer;
function WsmKernelKomoraOpenGptDevice(var Device: TVirtioBlkDevice;
  out FirstLba, PartitionSectors, Generation, RingCount: QWord;
  out GptError: TGptError): Integer;

{ Доступ до вже перевіреного тому. Повертає коди Km*. }
function WsmKernelKomoraPackage(const Key: TKmHash;
  out Root: TKmBlockPtr): Integer;
function WsmKernelKomoraResolve(const Root: TKmBlockPtr;
  Path: PByte; PathLen: Integer; out Entry: TKmDirEntry): Integer;
function WsmKernelKomoraReadFile(const Entry: TKmDirEntry;
  Offset, Count: QWord; Buffer: Pointer; out Got: QWord): Integer;

implementation

type
  PKomoraSectorSource = ^TKomoraSectorSource;
  TKomoraPartitionSource = record
    Parent: TKomoraSectorSource;
    FirstLba: QWord;
    SectorCount: QWord;
  end;
  PKomoraPartitionSource = ^TKomoraPartitionSource;

var
  Source: TKomoraSectorSource;
  PartitionSource: TKomoraPartitionSource;
  Volume: TKmVolume;
  VolumeOpen: Boolean = False;

function WsmKomoraReadBlockFromSectors(Context: Pointer; Block: QWord;
  Buf: Pointer): Boolean;
var
  S: PKomoraSectorSource;
  FirstSector, Lba: QWord;
  I: LongWord;
  Sector: TBlockBuffer;
  StagedBlock: array[0..4095] of Byte;
begin
  Result := False;
  if (Context = nil) or (Buf = nil) then
    Exit;
  S := PKomoraSectorSource(Context);
  if not Assigned(S^.ReadSector) then
    Exit;
  if S^.SectorCount < 8 then
    Exit;
  if Block > High(QWord) div 8 then
    Exit;
  FirstSector := Block * 8;
  if FirstSector > S^.SectorCount then
    Exit;
  if (S^.SectorCount - FirstSector) < 8 then
    Exit;

  Lba := FirstSector;
  for I := 0 to 7 do
  begin
    if not S^.ReadSector(S^.Context, Lba, Sector) then
      Exit;
    Move(Sector[0], StagedBlock[PtrUInt(I) * WSM_BLOCK_SIZE], WSM_BLOCK_SIZE);
    Inc(Lba);
  end;

  { Не публікуємо частковий блок, якщо будь-яке секторне читання відмовило. }
  Move(StagedBlock[0], PByte(Buf)[0], SizeOf(StagedBlock));
  Result := True;
end;

function ReadPartitionSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  P: PKomoraPartitionSource;
  AbsoluteLba: QWord;
begin
  Result := False;
  if Context = nil then
    Exit;
  P := PKomoraPartitionSource(Context);
  if (Lba >= P^.SectorCount) or
    (P^.FirstLba > High(QWord) - Lba) then
    Exit;
  AbsoluteLba := P^.FirstLba + Lba;
  Result := P^.Parent.ReadSector(P^.Parent.Context, AbsoluteLba, Buffer);
end;

function ReadVirtioSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Error: TVirtioBlkError;
begin
  Result := False;
  if Context = nil then
    Exit;
  Result := WsmVirtioBlkReadSector(PVirtioBlkDevice(Context)^, Lba, Buffer, Error);
end;

function WsmKernelKomoraOpenSource(const SectorSource: TKomoraSectorSource;
  out Generation, RingCount: QWord): Integer;
begin
  Generation := 0;
  RingCount := 0;
  VolumeOpen := False;
  FillChar(Volume, SizeOf(Volume), 0);
  FillChar(Source, SizeOf(Source), 0);

  if not Assigned(SectorSource.ReadSector) then
    Exit(KmErrArg);
  { Кілька останніх секторів розділу можуть не складати повний блок;
    KmOpen бачить лише цілі блоки, хвіст лишається поза томом. }
  if SectorSource.SectorCount < 8 then
    Exit(KmErrArg);

  Source := SectorSource;
  Result := KmOpen(Volume, @WsmKomoraReadBlockFromSectors, @Source,
    SectorSource.SectorCount div 8);
  if Result <> KmOk then
    Exit;

  Result := KmRingCount(Volume, RingCount);
  if Result <> KmOk then
    Exit;

  Generation := Volume.Slot.Generation;
  VolumeOpen := True;
end;

function WsmKernelKomoraOpenGptPartition(const SectorSource: TKomoraSectorSource;
  out FirstLba, PartitionSectors, Generation, RingCount: QWord;
  out GptError: TGptError): Integer;
var
  Part: TGptPartition;
  PartSource: TKomoraSectorSource;
begin
  FirstLba := 0;
  PartitionSectors := 0;
  Generation := 0;
  RingCount := 0;
  GptError := gpeArgument;
  { Не лишаємо попередній том активним після невдалого пошуку/відкриття. }
  VolumeOpen := False;
  FillChar(Volume, SizeOf(Volume), 0);
  FillChar(Source, SizeOf(Source), 0);
  FillChar(PartitionSource, SizeOf(PartitionSource), 0);

  if not Assigned(SectorSource.ReadSector) or (SectorSource.Context = nil) then
    Exit(KmErrArg);

  GptError := WsmKernelGptFindLinuxDataPartition(SectorSource.ReadSector,
    SectorSource.Context, SectorSource.SectorCount, Part);
  if GptError <> gpeOk then
    Exit(KmErrNotFound);
  if Part.LastLba < Part.FirstLba then
    Exit(KmErrArg);

  FirstLba := Part.FirstLba;
  PartitionSectors := Part.LastLba - Part.FirstLba + 1;
  if PartitionSectors < 8 then
    Exit(KmErrArg);

  PartitionSource.Parent := SectorSource;
  PartitionSource.FirstLba := FirstLba;
  PartitionSource.SectorCount := PartitionSectors;
  FillChar(PartSource, SizeOf(PartSource), 0);
  PartSource.ReadSector := @ReadPartitionSector;
  PartSource.Context := @PartitionSource;
  PartSource.SectorCount := PartitionSectors;
  Result := WsmKernelKomoraOpenSource(PartSource, Generation, RingCount);
end;

function WsmKernelKomoraOpenGptDevice(var Device: TVirtioBlkDevice;
  out FirstLba, PartitionSectors, Generation, RingCount: QWord;
  out GptError: TGptError): Integer;
var
  DeviceSource: TKomoraSectorSource;
begin
  FirstLba := 0;
  PartitionSectors := 0;
  Generation := 0;
  RingCount := 0;
  GptError := gpeArgument;
  { Неготовий новий пристрій також скидає попередній відкритий том. }
  VolumeOpen := False;
  FillChar(Volume, SizeOf(Volume), 0);
  FillChar(Source, SizeOf(Source), 0);
  FillChar(PartitionSource, SizeOf(PartitionSource), 0);
  if not Device.Ready then
    Exit(KmErrArg);
  FillChar(DeviceSource, SizeOf(DeviceSource), 0);
  DeviceSource.ReadSector := @ReadVirtioSector;
  DeviceSource.Context := @Device;
  DeviceSource.SectorCount := Device.CapacitySectors;
  Result := WsmKernelKomoraOpenGptPartition(DeviceSource, FirstLba,
    PartitionSectors, Generation, RingCount, GptError);
end;

function WsmKernelKomoraOpen(var Device: TVirtioBlkDevice;
  out Generation, RingCount: QWord): Integer;
var
  FirstLba, PartitionSectors: QWord;
  GptError: TGptError;
begin
  Result := WsmKernelKomoraOpenGptDevice(Device, FirstLba,
    PartitionSectors, Generation, RingCount, GptError);
end;

function WsmKernelKomoraPackage(const Key: TKmHash;
  out Root: TKmBlockPtr): Integer;
begin
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  Result := KmIndexLookup(Volume, Key, Root);
end;

function WsmKernelKomoraResolve(const Root: TKmBlockPtr;
  Path: PByte; PathLen: Integer; out Entry: TKmDirEntry): Integer;
begin
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  Result := KmResolve(Volume, Root, Path, PathLen, Entry);
end;

function WsmKernelKomoraReadFile(const Entry: TKmDirEntry;
  Offset, Count: QWord; Buffer: Pointer; out Got: QWord): Integer;
var
  Extent: TKmExtent;
begin
  Got := 0;
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  if Entry.Kind <> KmKindFile then
    Exit(KmErrType);
  Result := KmOpenFile(Volume, Entry.Child, Entry.Mode, Extent);
  if Result <> KmOk then
    Exit;
  Result := KmExtentRead(Volume, Extent, Offset, Count, Buffer, Got);
end;

end.
