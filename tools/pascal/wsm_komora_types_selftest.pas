{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест формату "Комора" (P0): розміри й зміщення кожної структури, магії, порядок
  байтів і байтовий вектор слота, обчислений окремо (не цим кодом). Кожен байт слота
  зіпсовано по черзі: чинний слот має змінити хеш. }
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

program wsm_komora_types_selftest;

uses
  SysUtils, Classes, wsm_sha256, wsm_komora_types, bazar_sha256, cwstring;

var
  Total, Failed: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

function Hex(P: PByte; N: LongInt): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(P^, N);
    M.Position := 0;
    Result := Sha256Stream(M);
  finally
    M.Free;
  end;
end;

function Fill(First: Byte): TKmHash;
var
  I: LongInt;
begin
  for I := 0 to KmHashSize - 1 do
    Result[I] := First + I;
end;

var
  Ptr: TKmBlockPtr;
  Ring: TKmRingRecord;
  Slot, Copy_: TKmSlot;
  Entry: TKmDirEntry;
  Dir: TKmDirHeader;
  FileH: TKmFileHeader;
  Table: TKmTableHeader;
  IdxH: TKmIndexHeader;
  IdxE: TKmIndexEntry;
  I: LongInt;
  Base, Good: string;
  Raw: PByte;

function Off(Field: Pointer; Rec: Pointer): PtrUInt;
begin
  Result := PtrUInt(Field) - PtrUInt(Rec);
end;

begin
  Total := 0;
  Failed := 0;

  { --- розміри --- }
  Check('TKmBlockPtr = 64', SizeOf(TKmBlockPtr) = 64);
  Check('TKmSlot = 512', SizeOf(TKmSlot) = KmSlotSize);
  Check('TKmDirEntry = 256', SizeOf(TKmDirEntry) = KmDirEntrySize);
  Check('TKmDirHeader = 256', SizeOf(TKmDirHeader) = KmDirHeaderSize);
  Check('TKmFileHeader = 256', SizeOf(TKmFileHeader) = KmFileHeaderSize);
  Check('TKmTableHeader = 256', SizeOf(TKmTableHeader) = 256);
  Check('TKmIndexHeader = 64', SizeOf(TKmIndexHeader) = KmIndexHeaderSize);
  Check('TKmIndexEntry = 96', SizeOf(TKmIndexEntry) = KmIndexEntrySize);
  Check('TKmHash = 32', SizeOf(TKmHash) = 32);
  Check('TKmRingRecord = 128', SizeOf(TKmRingRecord) = KmRingRecordSize);
  FillChar(Ring, SizeOf(Ring), 0);
  Check('Ring.IndexRoot @16', Off(@Ring.IndexRoot, @Ring) = 16);
  Check('Ring.Name @80', Off(@Ring.Name, @Ring) = 80);
  Check('Ring.Reserved @112', Off(@Ring.Reserved, @Ring) = 112);

  { --- похідні сталі --- }
  Check('вбудований вміст до 3840', KmMaxInlineBytes = 3840);
  Check('вузол індексу вміщає 42 записи', KmIndexCapacity = 42);
  Check('42 запису й заголовок у блоці', KmIndexHeaderSize + KmIndexCapacity * KmIndexEntrySize <= KmBlockSize);
  Check('43 запису вже не вмістились би', KmIndexHeaderSize + 43 * KmIndexEntrySize > KmBlockSize);
  Check('блок 1 shl 12', KmBlockSize = 1 shl KmBlockShift);
  Check('слотів у мітці = блоки * на блок', KmSlotsPerLabel = KmLabelBlocks * KmSlotsPerBlock);
  Check('слотів на блок = 4096 / 512', KmSlotsPerBlock * KmSlotSize = KmBlockSize);
  Check('вузол дерева хешів = блок', KmHashFanout * KmHashSize = KmBlockSize);
  Check('дві мітки спереду', KmFirstDataBlock = 2 * KmLabelBlocks);
  Check('дві мітки ззаду', KmTailReservedBlocks = 2 * KmLabelBlocks);
  Check('ім''я займає решту запису теки',
    SizeOf(TKmBlockPtr) + 4 + (KmMaxNameLen + 1) = KmDirEntrySize);

  { --- зміщення полів --- }
  FillChar(Ptr, SizeOf(Ptr), 0);
  Check('Ptr.Offset @0', Off(@Ptr.Offset, @Ptr) = 0);
  Check('Ptr.Length @8', Off(@Ptr.Length, @Ptr) = 8);
  Check('Ptr.Kind @12', Off(@Ptr.Kind, @Ptr) = 12);
  Check('Ptr.Flags @13', Off(@Ptr.Flags, @Ptr) = 13);
  Check('Ptr.Level @14', Off(@Ptr.Level, @Ptr) = 14);
  Check('Ptr.Reserved @15', Off(@Ptr.Reserved, @Ptr) = 15);
  Check('Ptr.Birth @16', Off(@Ptr.Birth, @Ptr) = 16);
  Check('Ptr.Hash @24', Off(@Ptr.Hash, @Ptr) = 24);
  Check('Ptr.Reserved2 @56', Off(@Ptr.Reserved2, @Ptr) = 56);

  FillChar(Slot, SizeOf(Slot), 0);
  Check('Slot.Magic @0', Off(@Slot.Magic, @Slot) = 0);
  Check('Slot.Version @8', Off(@Slot.Version, @Slot) = 8);
  Check('Slot.BlockShift @12', Off(@Slot.BlockShift, @Slot) = 12);
  Check('Slot.Generation @16', Off(@Slot.Generation, @Slot) = 16);
  Check('Slot.TotalBlocks @24', Off(@Slot.TotalBlocks, @Slot) = 24);
  Check('Slot.NextFree @32', Off(@Slot.NextFree, @Slot) = 32);
  Check('Slot.Timestamp @40', Off(@Slot.Timestamp, @Slot) = 40);
  Check('Slot.IndexRoot @48', Off(@Slot.IndexRoot, @Slot) = 48);
  Check('Slot.RingsRoot @112', Off(@Slot.RingsRoot, @Slot) = 112);
  Check('Slot.VolumeId @176', Off(@Slot.VolumeId, @Slot) = 176);
  Check('Slot.Reserved @192', Off(@Slot.Reserved, @Slot) = 192);
  Check('Slot.Hash @480', Off(@Slot.Hash, @Slot) = 480);

  FillChar(Entry, SizeOf(Entry), 0);
  Check('DirEntry.Kind @64', Off(@Entry.Kind, @Entry) = 64);
  Check('DirEntry.Mode @65', Off(@Entry.Mode, @Entry) = 65);
  Check('DirEntry.NameLen @66', Off(@Entry.NameLen, @Entry) = 66);
  Check('DirEntry.Name @68', Off(@Entry.Name, @Entry) = 68);
  FillChar(Dir, SizeOf(Dir), 0);
  Check('DirHeader.Count @8', Off(@Dir.Count, @Dir) = 8);
  FillChar(FileH, SizeOf(FileH), 0);
  Check('FileHeader.Size @8', Off(@FileH.Size, @FileH) = 8);
  Check('FileHeader.Mode @16', Off(@FileH.Mode, @FileH) = 16);
  Check('FileHeader.Flags @17', Off(@FileH.Flags, @FileH) = 17);
  Check('FileHeader.DataBlock @24', Off(@FileH.DataBlock, @FileH) = 24);
  Check('FileHeader.DataBlocks @32', Off(@FileH.DataBlocks, @FileH) = 32);
  Check('FileHeader.TreeBlock @40', Off(@FileH.TreeBlock, @FileH) = 40);
  Check('FileHeader.TreeLevels @48', Off(@FileH.TreeLevels, @FileH) = 48);
  FillChar(Table, SizeOf(Table), 0);
  Check('Table.RecordSize @8', Off(@Table.RecordSize, @Table) = 8);
  Check('Table.RecordCount @16', Off(@Table.RecordCount, @Table) = 16);
  Check('Table.TypeFingerprint @24', Off(@Table.TypeFingerprint, @Table) = 24);
  Check('Table.DataBlock @56', Off(@Table.DataBlock, @Table) = 56);
  Check('Table.DataBlocks @64', Off(@Table.DataBlocks, @Table) = 64);
  FillChar(IdxH, SizeOf(IdxH), 0);
  Check('Table.TreeBlock @72', Off(@Table.TreeBlock, @Table) = 72);
  Check('Table.TreeLevels @80', Off(@Table.TreeLevels, @Table) = 80);
  Check('Table.Padding @84', Off(@Table.Padding, @Table) = 84);
  Check('IndexHeader.Level @8', Off(@IdxH.Level, @IdxH) = 8);
  Check('IndexHeader.Count @10', Off(@IdxH.Count, @IdxH) = 10);
  FillChar(IdxE, SizeOf(IdxE), 0);
  Check('IndexEntry.Ptr @32', Off(@IdxE.Ptr, @IdxE) = 32);

  { --- порядок байтів: LE --- }
  Ptr.Offset := $0102030405060708;
  Raw := PByte(@Ptr);
  Check('Offset записано little-endian', (Raw[0] = 8) and (Raw[7] = 1));
  Ptr.Length := $A1B2C3D4;
  Check('Length записано little-endian', (Raw[8] = $D4) and (Raw[11] = $A1));

  { --- байтовий вектор слота (обчислено окремо) --- }
  FillChar(Slot, SizeOf(Slot), 0);
  Move(KmSlotMagic[0], Slot.Magic[0], 8);
  Slot.Version := 1;
  Slot.BlockShift := 12;
  Slot.Generation := 7;
  Slot.TotalBlocks := 65536;
  Slot.NextFree := 1234;
  Slot.Timestamp := 0;
  Slot.IndexRoot.Offset := 100;
  Slot.IndexRoot.Length := 4032;
  Slot.IndexRoot.Kind := KmKindIndex;
  Slot.IndexRoot.Level := 1;
  Slot.IndexRoot.Birth := 7;
  Slot.IndexRoot.Hash := Fill(1);
  Slot.RingsRoot.Offset := 200;
  Slot.RingsRoot.Length := 512;
  Slot.RingsRoot.Kind := KmKindRings;
  Slot.RingsRoot.Birth := 7;
  Slot.RingsRoot.Hash := Fill(33);
  for I := 0 to 15 do
    Slot.VolumeId[I] := $A0 + I;
  Good := '971bc9778d996b0caa997f0a74ee5e3cb9a2c00bc68ecfafdc97da607131daa0';
  Check('вектор слота: SHA-256 перших 480 байтів збігається з окремим розрахунком',
    Hex(PByte(@Slot), 480) = Good);

  { --- кожен байт перших 480 змінює хеш (жоден байт слота не ігнорується) --- }
  Base := Hex(PByte(@Slot), 480);
  Raw := PByte(@Copy_);
  Move(Slot, Copy_, SizeOf(Slot));
  Failed := Failed;
  for I := 0 to 479 do
  begin
    Raw[I] := Raw[I] xor $01;
    if Hex(PByte(@Copy_), 480) = Base then
    begin
      Check('байт ' + IntToStr(I) + ' слота входить у хеш', False);
      Break;
    end;
    Raw[I] := Raw[I] xor $01;
  end;
  Check('усі 480 байтів слота входять у хеш', Failed = 0);

  Check('магія слота KOMORA00',
    (KmSlotMagic[0] = Ord('K')) and (KmSlotMagic[5] = Ord('A')) and (KmSlotMagic[7] = Ord('0')));
  Check('магії різних об''єктів різні',
    (KmDirMagic[3] <> KmFileMagic[3]) and (KmFileMagic[3] <> KmTableMagic[3]) and
    (KmTableMagic[3] <> KmIndexMagic[3]) and (KmIndexMagic[3] <> KmDirMagic[3]));

  WriteLn;
  WriteLn('Перевірок: ', Total, ', провалів: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_KOMORA_TYPES_SELFTEST_OK');
end.
