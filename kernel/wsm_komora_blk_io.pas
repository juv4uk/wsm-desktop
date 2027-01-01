{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сирий місток між секторами VirtIO (512 байтів) і блоками Комори (4096 байтів).

  Цей модуль не використовує WSMB framing і не виконує FLUSH після кожного блока.
  Читання публікує буфер лише після восьми успішних секторів. Запис зупиняється
  на першій помилці; його виклик має отримувати тільки нові COW-блоки. Межі
  транзакції та порядок FLUSH належать записувачу Комори.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm_komora_blk_io;

interface

uses
  wsm_block,
  wsm_virtio_blk;

const
  WSM_KOMORA_SECTOR_SIZE = WSM_BLOCK_SIZE;
  WSM_KOMORA_SECTORS_PER_BLOCK = 8;
  WSM_KOMORA_BLOCK_SIZE = WSM_KOMORA_SECTOR_SIZE *
    WSM_KOMORA_SECTORS_PER_BLOCK;

type
  TKomoraSectorRead = function(Context: Pointer; Lba: QWord;
    var Buffer: TBlockBuffer): Boolean;
  TKomoraSectorWrite = function(Context: Pointer; Lba: QWord;
    const Buffer: TBlockBuffer): Boolean;
  TKomoraSectorFlush = function(Context: Pointer): Boolean;

  { Сирий пристрій: один сектор = 512 байтів, LBA абсолютний. }
  TKomoraRawDevice = record
    Context: Pointer;
    SectorCount: QWord;
    ReadSector: TKomoraSectorRead;
    WriteSector: TKomoraSectorWrite;
    Flush: TKomoraSectorFlush;
  end;

  { Область Комори всередині сирого пристрою. BaseLba заданий у секторах. }
  TKomoraBlockDevice = record
    Raw: TKomoraRawDevice;
    BaseLba: QWord;
    BlockCount: QWord;
  end;

{ Побудувати сирий інтерфейс над уже ініціалізованим VirtIO-пристроєм. }
function WsmKomoraRawDeviceFromVirtio(var VirtioDevice: TVirtioBlkDevice;
  var Raw: TKomoraRawDevice): Boolean;

{ Перевірити геометрію області до першого I/O. Розмір області має ділитися на 8. }
function WsmKomoraBlockDeviceInit(var Device: TKomoraBlockDevice;
  const Raw: TKomoraRawDevice; BaseLba, SectorCount: QWord): Boolean;

{ Сигнатури сумісні з TKmReadBlockFn та callback запису 4-КіБ блока. }
function WsmKomoraIoReadBlock(Context: Pointer; Block: QWord;
  Buffer: Pointer): Boolean;
function WsmKomoraIoWriteBlock(Context: Pointer; Block: QWord;
  Buffer: Pointer): Boolean;

{ Бар'єр викликається лише явно, на межі транзакції. }
function WsmKomoraIoFlush(Context: Pointer): Boolean;

implementation

type
  PKomoraBlockDevice = ^TKomoraBlockDevice;

function VirtioReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Error: TVirtioBlkError;
begin
  VirtioReadSector := False;
  if Context = nil then
    Exit;
  VirtioReadSector := WsmVirtioBlkReadSector(PVirtioBlkDevice(Context)^, Lba,
    Buffer, Error);
end;

function VirtioWriteSector(Context: Pointer; Lba: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  Error: TVirtioBlkError;
begin
  VirtioWriteSector := False;
  if Context = nil then
    Exit;
  VirtioWriteSector := WsmVirtioBlkWriteSector(PVirtioBlkDevice(Context)^, Lba,
    Buffer, Error);
end;

function VirtioFlush(Context: Pointer): Boolean;
var
  Error: TVirtioBlkError;
begin
  VirtioFlush := False;
  if Context = nil then
    Exit;
  VirtioFlush := WsmVirtioBlkFlush(PVirtioBlkDevice(Context)^, Error);
end;

function WsmKomoraRawDeviceFromVirtio(var VirtioDevice: TVirtioBlkDevice;
  var Raw: TKomoraRawDevice): Boolean;
begin
  FillChar(Raw, SizeOf(Raw), 0);
  WsmKomoraRawDeviceFromVirtio := False;
  if not VirtioDevice.Ready or not VirtioDevice.FlushSupported then
    Exit;
  if VirtioDevice.CapacitySectors = 0 then
    Exit;

  Raw.Context := @VirtioDevice;
  Raw.SectorCount := VirtioDevice.CapacitySectors;
  Raw.ReadSector := @VirtioReadSector;
  Raw.WriteSector := @VirtioWriteSector;
  Raw.Flush := @VirtioFlush;
  WsmKomoraRawDeviceFromVirtio := True;
end;

function WsmKomoraBlockDeviceInit(var Device: TKomoraBlockDevice;
  const Raw: TKomoraRawDevice; BaseLba, SectorCount: QWord): Boolean;
begin
  FillChar(Device, SizeOf(Device), 0);
  WsmKomoraBlockDeviceInit := False;

  if (Raw.Context = nil) or (Raw.SectorCount = 0) then
    Exit;
  if not Assigned(Raw.ReadSector) or not Assigned(Raw.WriteSector) or
    not Assigned(Raw.Flush) then
    Exit;
  if (BaseLba mod WSM_KOMORA_SECTORS_PER_BLOCK) <> 0 then
    Exit;
  if (SectorCount = 0) or
    ((SectorCount mod WSM_KOMORA_SECTORS_PER_BLOCK) <> 0) then
    Exit;
  if BaseLba > Raw.SectorCount then
    Exit;
  if SectorCount > (Raw.SectorCount - BaseLba) then
    Exit;

  Device.Raw := Raw;
  Device.BaseLba := BaseLba;
  Device.BlockCount := SectorCount div WSM_KOMORA_SECTORS_PER_BLOCK;
  WsmKomoraBlockDeviceInit := Device.BlockCount <> 0;
end;

function FirstSectorForBlock(Device: PKomoraBlockDevice; Block: QWord;
  var FirstLba: QWord): Boolean;
var
  SectorOffset: QWord;
begin
  FirstSectorForBlock := False;
  FirstLba := 0;
  if Device = nil then
    Exit;
  if Block >= Device^.BlockCount then
    Exit;
  if Block > High(QWord) div WSM_KOMORA_SECTORS_PER_BLOCK then
    Exit;

  SectorOffset := Block * WSM_KOMORA_SECTORS_PER_BLOCK;
  if Device^.BaseLba > High(QWord) - SectorOffset then
    Exit;
  FirstLba := Device^.BaseLba + SectorOffset;
  if FirstLba > Device^.Raw.SectorCount then
    Exit;
  if (Device^.Raw.SectorCount - FirstLba) <
    WSM_KOMORA_SECTORS_PER_BLOCK then
    Exit;
  FirstSectorForBlock := True;
end;

function WsmKomoraIoReadBlock(Context: Pointer; Block: QWord;
  Buffer: Pointer): Boolean;
var
  Device: PKomoraBlockDevice;
  FirstLba, Lba: QWord;
  I: LongWord;
  Sector: TBlockBuffer;
  Staged: array[0..WSM_KOMORA_BLOCK_SIZE - 1] of Byte;
begin
  WsmKomoraIoReadBlock := False;
  if (Context = nil) or (Buffer = nil) then
    Exit;
  Device := PKomoraBlockDevice(Context);
  if not Assigned(Device^.Raw.ReadSector) then
    Exit;
  if not FirstSectorForBlock(Device, Block, FirstLba) then
    Exit;

  Lba := FirstLba;
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
  begin
    if not Device^.Raw.ReadSector(Device^.Raw.Context, Lba, Sector) then
      Exit;
    Move(Sector[0], Staged[PtrUInt(I) * WSM_KOMORA_SECTOR_SIZE],
      WSM_KOMORA_SECTOR_SIZE);
    Inc(Lba);
  end;

  Move(Staged[0], PByte(Buffer)[0], SizeOf(Staged));
  WsmKomoraIoReadBlock := True;
end;

function WsmKomoraIoWriteBlock(Context: Pointer; Block: QWord;
  Buffer: Pointer): Boolean;
var
  Device: PKomoraBlockDevice;
  FirstLba, Lba: QWord;
  I: LongWord;
  Sector: TBlockBuffer;
begin
  WsmKomoraIoWriteBlock := False;
  if (Context = nil) or (Buffer = nil) then
    Exit;
  Device := PKomoraBlockDevice(Context);
  if not Assigned(Device^.Raw.WriteSector) then
    Exit;
  if not FirstSectorForBlock(Device, Block, FirstLba) then
    Exit;

  Lba := FirstLba;
  for I := 0 to WSM_KOMORA_SECTORS_PER_BLOCK - 1 do
  begin
    Move(PByte(Buffer)[PtrUInt(I) * WSM_KOMORA_SECTOR_SIZE],
      Sector[0], WSM_KOMORA_SECTOR_SIZE);
    if not Device^.Raw.WriteSector(Device^.Raw.Context, Lba, Sector) then
      Exit;
    Inc(Lba);
  end;
  WsmKomoraIoWriteBlock := True;
end;

function WsmKomoraIoFlush(Context: Pointer): Boolean;
var
  Device: PKomoraBlockDevice;
begin
  WsmKomoraIoFlush := False;
  if Context = nil then
    Exit;
  Device := PKomoraBlockDevice(Context);
  if not Assigned(Device^.Raw.Flush) then
    Exit;
  WsmKomoraIoFlush := Device^.Raw.Flush(Device^.Raw.Context);
end;

end.
