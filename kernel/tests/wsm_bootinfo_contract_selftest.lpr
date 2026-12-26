{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест версіонованого BootInfo v1. Усі буфери локальні; адреса масиву
  карти пам'яті перевіряється арифметично, сам масив не читається. }
program wsm_bootinfo_contract_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.bootinfo.contract;

const
  InfoBytes = 4096;

var
  Failures: LongInt;
  InfoWords: array[0..(InfoBytes div 8) - 1] of QWord;
  MapWords: array[0..(WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES div 8) - 1] of QWord;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure PutU8(Base: PByte; Offset: PtrUInt; Value: Byte);
begin
  (Base + Offset)^ := Value;
end;

procedure PutU16(Base: PByte; Offset: PtrUInt; Value: Word);
begin
  PutU8(Base, Offset, Byte(Value));
  PutU8(Base, Offset + 1, Byte(Value shr 8));
end;

procedure PutU32(Base: PByte; Offset: PtrUInt; Value: LongWord);
begin
  PutU16(Base, Offset, Word(Value));
  PutU16(Base, Offset + 2, Word(Value shr 16));
end;

procedure PutU64(Base: PByte; Offset: PtrUInt; Value: QWord);
begin
  PutU32(Base, Offset, LongWord(Value));
  PutU32(Base, Offset + 4, LongWord(Value shr 32));
end;

procedure SetValidHeader;
var
  Base: PByte;
begin
  FillChar(InfoWords, SizeOf(InfoWords), 0);
  Base := PByte(@InfoWords[0]);
  PutU32(Base, WSM_BOOTINFO_CONTRACT_MAGIC_OFFSET, WSM_BOOTINFO_CONTRACT_MAGIC);
  PutU8(Base, WSM_BOOTINFO_CONTRACT_VERSION_OFFSET, WSM_BOOTINFO_CONTRACT_VERSION);
  PutU8(Base, WSM_BOOTINFO_CONTRACT_HEADER_BYTES_OFFSET, WSM_BOOTINFO_CONTRACT_HEADER_BYTES);
  PutU16(Base, WSM_BOOTINFO_CONTRACT_TOTAL_BYTES_OFFSET, WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES);
end;

procedure SetValidRegions;
var
  Base: PByte;
begin
  SetValidHeader;
  Base := PByte(@InfoWords[0]);
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET,
    QWord(PtrUInt(@MapWords[0])));
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_COUNT_OFFSET, 2);
  PutU16(Base, WSM_BOOTINFO_CONTRACT_REGIONS_CAPACITY_OFFSET,
    WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT);
  PutU16(Base, WSM_BOOTINFO_CONTRACT_REGIONS_STRIDE_OFFSET,
    WSM_BOOTINFO_CONTRACT_REGION_STRIDE_BYTES);
  PutU32(Base, WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET,
    WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES);
end;

procedure CheckHeader(Expected: TWsmBootInfoContractStatus; const What: string;
  AvailableBytes: PtrUInt);
var
  H: TWsmBootInfoContractHeader;
  Actual: TWsmBootInfoContractStatus;
begin
  H.Version := 99;
  H.HeaderBytes := 99;
  H.TotalBytes := 999;
  Actual := WsmBootInfoContractReadHeader(@InfoWords[0], AvailableBytes, H);
  Check(Actual = Expected, What + ' (код)');
  if Expected <> WSM_BOOTINFO_CONTRACT_OK then
    Check((H.Version = 0) and (H.HeaderBytes = 0) and (H.TotalBytes = 0),
      What + ' (вихід очищено)');
end;

procedure CheckRegions(Expected: TWsmBootInfoContractStatus; const What: string);
var
  R: TWsmBootInfoContractRegions;
  Actual: TWsmBootInfoContractStatus;
begin
  R.Data := @MapWords[0];
  R.Count := 999;
  R.Capacity := 999;
  R.StrideBytes := 999;
  R.BufferBytes := 999;
  Actual := WsmBootInfoContractReadRegions(@InfoWords[0], InfoBytes, R);
  Check(Actual = Expected, What + ' (код)');
  if Expected <> WSM_BOOTINFO_CONTRACT_OK then
    Check((R.Data = nil) and (R.Count = 0) and (R.Capacity = 0) and
      (R.StrideBytes = 0) and (R.BufferBytes = 0), What + ' (вихід очищено)');
end;

var
  Base: PByte;
  Header: TWsmBootInfoContractHeader;
  Regions: TWsmBootInfoContractRegions;
  Status: TWsmBootInfoContractStatus;
  Address: QWord;
begin
  Failures := 0;

  { 1. Заголовок: відсутній, обрізаний, зіпсований або невідомої версії. }
  Header.Version := 1;
  Header.HeaderBytes := 1;
  Header.TotalBytes := 1;
  Status := WsmBootInfoContractReadHeader(nil, InfoBytes, Header);
  Check(Status = WSM_BOOTINFO_CONTRACT_MISSING, 'nil BootInfo');
  Check((Header.Version = 0) and (Header.HeaderBytes = 0) and
    (Header.TotalBytes = 0), 'nil очищає вихід');

  SetValidHeader;
  CheckHeader(WSM_BOOTINFO_CONTRACT_TRUNCATED, 'обрізаний заголовок', 7);

  Base := PByte(@InfoWords[0]);
  PutU32(Base, WSM_BOOTINFO_CONTRACT_MAGIC_OFFSET, 0);
  CheckHeader(WSM_BOOTINFO_CONTRACT_BAD_MAGIC, 'хибний magic', InfoBytes);

  SetValidHeader;
  PutU8(Base, WSM_BOOTINFO_CONTRACT_VERSION_OFFSET, 2);
  CheckHeader(WSM_BOOTINFO_CONTRACT_UNSUPPORTED_VERSION, 'невідома версія', InfoBytes);

  SetValidHeader;
  PutU8(Base, WSM_BOOTINFO_CONTRACT_HEADER_BYTES_OFFSET, 7);
  CheckHeader(WSM_BOOTINFO_CONTRACT_BAD_HEADER_SIZE, 'хибний розмір заголовка', InfoBytes);

  SetValidHeader;
  PutU16(Base, WSM_BOOTINFO_CONTRACT_TOTAL_BYTES_OFFSET, WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES - 1);
  CheckHeader(WSM_BOOTINFO_CONTRACT_BAD_TOTAL_SIZE, 'замалий заявлений розмір', InfoBytes);

  SetValidHeader;
  CheckHeader(WSM_BOOTINFO_CONTRACT_TRUNCATED, 'буфер менший за заявлену структуру',
    WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES - 1);

  CheckHeader(WSM_BOOTINFO_CONTRACT_OK, 'коректний заголовок', InfoBytes);
  Status := WsmBootInfoContractReadHeader(@InfoWords[0], InfoBytes, Header);
  Check((Status = WSM_BOOTINFO_CONTRACT_OK) and
    (Header.Version = WSM_BOOTINFO_CONTRACT_VERSION) and
    (Header.HeaderBytes = WSM_BOOTINFO_CONTRACT_HEADER_BYTES) and
    (Header.TotalBytes = WSM_BOOTINFO_CONTRACT_V1_TOTAL_BYTES),
    'поля прочитаного заголовка точні');

  { 2. Карта пам'яті: коректний масив проходить, усі хибні межі fail-closed. }
  SetValidRegions;
  CheckRegions(WSM_BOOTINFO_CONTRACT_OK, 'коректний опис масиву');
  Status := WsmBootInfoContractReadRegions(@InfoWords[0], InfoBytes, Regions);
  Check((Status = WSM_BOOTINFO_CONTRACT_OK) and
    (Regions.Data = @MapWords[0]) and (Regions.Count = 2) and
    (Regions.Capacity = WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT) and
    (Regions.StrideBytes = WSM_BOOTINFO_CONTRACT_REGION_STRIDE_BYTES) and
    (Regions.BufferBytes = WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES),
    'усі поля масиву прочитані');

  SetValidRegions;
  Base := PByte(@InfoWords[0]);
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET, 0);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_POINTER_ZERO, 'нульовий вказівник');

  SetValidRegions;
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET,
    QWord(PtrUInt(@MapWords[0])) + 1);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_POINTER_UNALIGNED, 'невирівняний вказівник');

  SetValidRegions;
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_COUNT_OFFSET, 0);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_COUNT_INVALID, 'нуль записів');

  SetValidRegions;
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_COUNT_OFFSET,
    WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT + 1);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_COUNT_INVALID, 'кількість понад місткість');

  SetValidRegions;
  PutU16(Base, WSM_BOOTINFO_CONTRACT_REGIONS_CAPACITY_OFFSET, 0);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_CAPACITY_INVALID, 'нульова місткість');

  SetValidRegions;
  PutU16(Base, WSM_BOOTINFO_CONTRACT_REGIONS_CAPACITY_OFFSET,
    WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT + 1);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_CAPACITY_INVALID, 'місткість понад межу v1');

  SetValidRegions;
  PutU16(Base, WSM_BOOTINFO_CONTRACT_REGIONS_STRIDE_OFFSET, 16);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_STRIDE_INVALID, 'неочікуваний крок запису');

  SetValidRegions;
  PutU32(Base, WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET, 0);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_BUFFER_SIZE_INVALID, 'нульовий буфер');

  SetValidRegions;
  PutU32(Base, WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET,
    WSM_BOOTINFO_CONTRACT_MAX_REGION_BUFFER_BYTES + 1);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_BUFFER_SIZE_INVALID, 'буфер понад межу v1');

  SetValidRegions;
  PutU32(Base, WSM_BOOTINFO_CONTRACT_REGIONS_BUFFER_BYTES_OFFSET,
    (WSM_BOOTINFO_CONTRACT_MAX_REGION_COUNT * WSM_BOOTINFO_CONTRACT_REGION_STRIDE_BYTES) - 1);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_BUFFER_TOO_SMALL, 'буфер коротший за місткість');

  SetValidRegions;
  Address := High(QWord) - 4095;
  PutU64(Base, WSM_BOOTINFO_CONTRACT_REGIONS_POINTER_OFFSET, Address);
  CheckRegions(WSM_BOOTINFO_CONTRACT_REGION_ADDRESS_OVERFLOW, 'переповнення адреси буфера');

  WriteLn('wsm.bootinfo.contract selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
