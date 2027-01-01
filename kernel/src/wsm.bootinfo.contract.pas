{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Версіонований контракт BootInfo v1.
  Заголовок і опис масиву карти пам'яті перевіряються до читання їхніх полів
  споживачами. Усі числа в транспортному блоці — little-endian.
  Модуль не використовує RTL і не розіменовує адресу зовнішнього масиву.
}
unit wsm.bootinfo.contract;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

type
  TWsmBootInfoContractStatus = type Byte;

  TWsmBootInfoContractHeader = packed record
    Version: Byte;
    HeaderBytes: Byte;
    TotalBytes: Word;
  end;

  TWsmBootInfoContractRegions = packed record
    Data: PByte;
    Count: QWord;
    Capacity: Word;
    StrideBytes: Word;
    BufferBytes: LongWord;
  end;

const
  WSM_BOOTINFO_CONTRACT_OK: TWsmBootInfoContractStatus = 0;
  WSM_BOOTINFO_CONTRACT_MISSING: TWsmBootInfoContractStatus = 1;
  WSM_BOOTINFO_CONTRACT_TRUNCATED: TWsmBootInfoContractStatus = 2;
  WSM_BOOTINFO_CONTRACT_BAD_MAGIC: TWsmBootInfoContractStatus = 3;
  WSM_BOOTINFO_CONTRACT_UNSUPPORTED_VERSION: TWsmBootInfoContractStatus = 4;
  WSM_BOOTINFO_CONTRACT_BAD_HEADER_SIZE: TWsmBootInfoContractStatus = 5;
  WSM_BOOTINFO_CONTRACT_BAD_TOTAL_SIZE: TWsmBootInfoContractStatus = 6;
  WSM_BOOTINFO_CONTRACT_REGION_POINTER_ZERO: TWsmBootInfoContractStatus = 7;
  WSM_BOOTINFO_CONTRACT_REGION_COUNT_INVALID: TWsmBootInfoContractStatus = 8;
  WSM_BOOTINFO_CONTRACT_REGION_CAPACITY_INVALID: TWsmBootInfoContractStatus = 9;
  WSM_BOOTINFO_CONTRACT_REGION_STRIDE_INVALID: TWsmBootInfoContractStatus = 10;
  WSM_BOOTINFO_CONTRACT_REGION_BUFFER_SIZE_INVALID: TWsmBootInfoContractStatus = 11;
  WSM_BOOTINFO_CONTRACT_REGION_BUFFER_TOO_SMALL: TWsmBootInfoContractStatus = 12;
  WSM_BOOTINFO_CONTRACT_REGION_POINTER_UNALIGNED: TWsmBootInfoContractStatus = 13;
  WSM_BOOTINFO_CONTRACT_REGION_ADDRESS_OVERFLOW: TWsmBootInfoContractStatus = 14;

  { На машині байти мають бути: 'W', 'S', 'B', 'I'. }
  WSM_BOOTINFO_CONTRACT_MAGIC = $49425357;
  WSM_BOOTINFO_CONTRACT_VERSION = 1;
  WSM_BOOTINFO_CONTRACT_HEADER_OFFSET = $00;
  WSM_BOOTINFO_CONTRACT_MAGIC_OFFSET = $00;
  WSM_BOOTINFO_CONTRACT_VERSION_OFFSET = $04;
  WSM_BOOTINFO_CONTRACT_HEADER_BYTES_OFFSET = $05;
  WSM_BOOTINFO_CONTRACT_TOTAL_BYTES_OFFSET = $06;
  WSM_BOOTINFO_CONTRACT_HEADER_BYTES = 8;
  { $80 — останнє поле BootInfo v1, байт вибору USB. }
  WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES = $81;

  { Чинні поля BootInfo не зсуваються. }
  WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET = $08;
  WSM_BOOTINFO_CONTRACT_REGIONS_COUNT_OFFSET = $10;
  WSM_BOOTINFO_CONTRACT_REGIONS_CAPACITY_OFFSET = $68;
  WSM_BOOTINFO_CONTRACT_REGIONS_STRIDE_OFFSET = $6A;
  WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET = $6C;

  WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT = 256;
  WSM_BOOTINFO_CONTRACT_REGION_STRIDE_BYTES = 24;
  WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES = 8192;

{ Перевіряє лише заголовок. AvailableBytes — фактичний розмір буфера,
  виділеного завантажувачем, а не значення з самого BootInfo. }
function WsmBootInfoContractReadHeader(BootInfo: Pointer; AvailableBytes: PtrUInt;
  var Header: TWsmBootInfoContractHeader): TWsmBootInfoContractStatus; cdecl;

{ Перевіряє межі масиву карти пам'яті, не читаючи сам масив. Адресу Data
  можна розіменовувати лише після успішного результату та окремої перевірки
  самої карти пам'яті. }
function WsmBootInfoContractReadRegions(BootInfo: Pointer; AvailableBytes: PtrUInt;
  var Regions: TWsmBootInfoContractRegions): TWsmBootInfoContractStatus; cdecl;

implementation

type
  TBytePtr = ^Byte;

procedure ClearHeader(var Header: TWsmBootInfoContractHeader);
begin
  Header.Version := 0;
  Header.HeaderBytes := 0;
  Header.TotalBytes := 0;
end;

procedure ClearRegions(var Regions: TWsmBootInfoContractRegions);
begin
  Regions.Data := nil;
  Regions.Count := 0;
  Regions.Capacity := 0;
  Regions.StrideBytes := 0;
  Regions.BufferBytes := 0;
end;

function ReadByte(Base: TBytePtr; Offset: PtrUInt): Byte; inline;
begin
  ReadByte := (Base + Offset)^;
end;

function ReadUInt16LE(Base: TBytePtr; Offset: PtrUInt): Word;
begin
  ReadUInt16LE := Word(ReadByte(Base, Offset)) or
    (Word(ReadByte(Base, Offset + 1)) shl 8);
end;

function ReadUInt32LE(Base: TBytePtr; Offset: PtrUInt): LongWord;
begin
  ReadUInt32LE := LongWord(ReadByte(Base, Offset)) or
    (LongWord(ReadByte(Base, Offset + 1)) shl 8) or
    (LongWord(ReadByte(Base, Offset + 2)) shl 16) or
    (LongWord(ReadByte(Base, Offset + 3)) shl 24);
end;

function ReadUInt64LE(Base: TBytePtr; Offset: PtrUInt): QWord;
begin
  ReadUInt64LE := QWord(ReadUInt32LE(Base, Offset)) or
    (QWord(ReadUInt32LE(Base, Offset + 4)) shl 32);
end;

function WsmBootInfoContractReadHeader(BootInfo: Pointer; AvailableBytes: PtrUInt;
  var Header: TWsmBootInfoContractHeader): TWsmBootInfoContractStatus; cdecl;
var
  Base: TBytePtr;
begin
  ClearHeader(Header);
  if BootInfo = nil then
    Exit(WSM_BOOTINFO_CONTRACT_MISSING);
  if AvailableBytes < WSM_BOOTINFO_CONTRACT_HEADER_BYTES then
    Exit(WSM_BOOTINFO_CONTRACT_TRUNCATED);

  Base := TBytePtr(BootInfo);
  if ReadUInt32LE(Base, WSM_BOOTINFO_CONTRACT_MAGIC_OFFSET) <>
    WSM_BOOTINFO_CONTRACT_MAGIC then
    Exit(WSM_BOOTINFO_CONTRACT_BAD_MAGIC);

  Header.Version := ReadByte(Base, WSM_BOOTINFO_CONTRACT_VERSION_OFFSET);
  Header.HeaderBytes := ReadByte(Base, WSM_BOOTINFO_CONTRACT_HEADER_BYTES_OFFSET);
  Header.TotalBytes := ReadUInt16LE(Base, WSM_BOOTINFO_CONTRACT_TOTAL_BYTES_OFFSET);

  if Header.Version <> WSM_BOOTINFO_CONTRACT_VERSION then
  begin
    ClearHeader(Header);
    Exit(WSM_BOOTINFO_CONTRACT_UNSUPPORTED_VERSION);
  end;

  if Header.HeaderBytes <> WSM_BOOTINFO_CONTRACT_HEADER_BYTES then
  begin
    ClearHeader(Header);
    Exit(WSM_BOOTINFO_CONTRACT_BAD_HEADER_SIZE);
  end;

  { Версія 1 має фіксований префікс і фіксований набір полів. Розширення
    структури оформлюється новою версією, а не мовчазним збільшенням v1. }
  if Header.TotalBytes <> WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES then
  begin
    ClearHeader(Header);
    Exit(WSM_BOOTINFO_CONTRACT_BAD_TOTAL_SIZE);
  end;

  if PtrUInt(Header.TotalBytes) > AvailableBytes then
  begin
    ClearHeader(Header);
    Exit(WSM_BOOTINFO_CONTRACT_TRUNCATED);
  end;

  WsmBootInfoContractReadHeader := WSM_BOOTINFO_CONTRACT_OK;
end;

function WsmBootInfoContractReadRegions(BootInfo: Pointer; AvailableBytes: PtrUInt;
  var Regions: TWsmBootInfoContractRegions): TWsmBootInfoContractStatus; cdecl;
var
  Base: TBytePtr;
  Header: TWsmBootInfoContractHeader;
  Address, RequiredBytes, PtrMax: QWord;
begin
  ClearRegions(Regions);
  WsmBootInfoContractReadRegions := WsmBootInfoContractReadHeader(BootInfo, AvailableBytes, Header);
  if WsmBootInfoContractReadRegions <> WSM_BOOTINFO_CONTRACT_OK then
    Exit;

  Base := TBytePtr(BootInfo);
  Address := ReadUInt64LE(Base, WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET);
  Regions.Count := ReadUInt64LE(Base, WSM_BOOTINFO_CONTRACT_REGIONS_COUNT_OFFSET);
  Regions.Capacity := ReadUInt16LE(Base, WSM_BOOTINFO_CONTRACT_REGIONS_CAPACITY_OFFSET);
  Regions.StrideBytes := ReadUInt16LE(Base, WSM_BOOTINFO_CONTRACT_REGIONS_STRIDE_OFFSET);
  Regions.BufferBytes := ReadUInt32LE(Base, WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET);

  if Address = 0 then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_POINTER_ZERO);
  end;

  if (Regions.Capacity = 0) or
     (Regions.Capacity > WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT) then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_CAPACITY_INVALID);
  end;

  if (Regions.Count = 0) or (Regions.Count > QWord(Regions.Capacity)) then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_COUNT_INVALID);
  end;

  if Regions.StrideBytes <> WSM_BOOTINFO_CONTRACT_REGION_STRIDE_BYTES then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_STRIDE_INVALID);
  end;

  if (Regions.BufferBytes = 0) or
     (Regions.BufferBytes > WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES) then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_BUFFER_SIZE_INVALID);
  end;

  RequiredBytes := QWord(Regions.Capacity) * QWord(Regions.StrideBytes);
  if RequiredBytes > QWord(Regions.BufferBytes) then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_BUFFER_TOO_SMALL);
  end;

  if (Address and 7) <> 0 then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_POINTER_UNALIGNED);
  end;

  PtrMax := QWord(High(PtrUInt));
  if Address > PtrMax then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_ADDRESS_OVERFLOW);
  end;
  if QWord(Regions.BufferBytes) > PtrMax - Address then
  begin
    ClearRegions(Regions);
    Exit(WSM_BOOTINFO_CONTRACT_REGION_ADDRESS_OVERFLOW);
  end;

  Regions.Data := PByte(PtrUInt(Address));
  WsmBootInfoContractReadRegions := WSM_BOOTINFO_CONTRACT_OK;
end;

end.
