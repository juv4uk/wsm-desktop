{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  wsm_komora_commit: нове покоління наявного тому «Комори» (ADR 0044, P4).

  Без SysUtils і без купи, над зворотними викликами «прочитати, записати блок,
  flush», тож той самий код працює на хості й у ядрі.

  Уміє одне: покласти (або замінити) пакет з одним вбудованим файлом, тобто
  саме те, що потрібно налаштуванням і малим документам. Старі блоки не
  змінюються: все нове лягає після NextFree, а чинним стає лише з новим слотом.

  Порядок: дані, flush, слот у L0 і L1, flush, слот у L2 і L3, flush.

  KmRollback публікує нове покоління, корінь індексу якого — корінь старшого
  кільця. Це відкат, який переживає перезавантаження: KmSelectRing міняє вибір
  лише в пам'яті, а новий слот читач побачить і після reboot.

  Межі: файл до 3840 байтів, до 42 пакетів (один листок індексу), пам'ятаються
  останні 32 покоління. Місце не звільняється (збирач сміття це P5).
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm_komora_commit;

interface

uses
  wsm_sha256, wsm_komora_types, wsm_komora_read;

const
  KmCommitMaxRings = KmBlockSize div KmRingRecordSize;   { 32 }

type
  TKmWriteBlockFn = function(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
  TKmFlushFn = function(Ctx: Pointer): Boolean;

  { Робочі буфери. Тримати поза стеком: у ядрі він малий. }
  TKmCommitWork = record
    Block: TKmBlock;
    Keys: array[0..KmIndexCapacity - 1] of TKmHash;
    Ptrs: array[0..KmIndexCapacity - 1] of TKmBlockPtr;
    Rings: array[0..KmCommitMaxRings - 1] of TKmRingRecord;
    Count: Integer;
    TooMany: Boolean;
  end;

{ V має бути відкритий KmOpen. Після KmOk том V треба відкрити знову. }
function KmPutFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: Integer; Data: Pointer; Len: LongWord;
  var Work: TKmCommitWork): Integer;

{ Відкат на покоління кільця TargetRing: публікує нове покоління з тим самим
  коренем індексу, тож старий вміст стає чинним і після перезавантаження.
  TargetRing = RingCount - 1 дає ту саму вміст під новим поколінням (redo).
  V має бути відкритий KmOpen. Після KmOk том V треба відкрити знову. }
function KmRollback(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  TargetRing: QWord; var Work: TKmCommitWork): Integer;

implementation

function CollectPackage(Ctx: Pointer; const Key: TKmHash; const P: TKmBlockPtr): Boolean;
var
  W: ^TKmCommitWork;
begin
  W := Ctx;
  if W^.Count >= KmIndexCapacity then
  begin
    W^.TooMany := True;
    Exit(False);
  end;
  W^.Keys[W^.Count] := Key;
  W^.Ptrs[W^.Count] := P;
  Inc(W^.Count);
  Result := True;
end;

{ ---------- спільні кроки публікації ---------- }

{ Записати Work.Block у наступний вільний блок. }
function AppendBlock(WriteBlock: TKmWriteBlockFn; Ctx: Pointer;
  var NextFree, Limit: QWord; var Work: TKmCommitWork; out Where: QWord): Integer;
begin
  if NextFree >= Limit then
    Exit(KmErrLimit);
  Where := NextFree;
  if not WriteBlock(Ctx, Where, @Work.Block) then
    Exit(KmErrIo);
  Inc(NextFree);
  Result := KmOk;
end;

{ Початок мітки L: 0 і 1 на початку тому, 2 і 3 у кінці. }
function LabelStart(TotalBlocks: QWord; L: Integer): QWord;
begin
  case L of
    0: Result := 0;
    1: Result := KmLabelBlocks;
    2: Result := TotalBlocks - 2 * KmLabelBlocks;
  else
    Result := TotalBlocks - KmLabelBlocks;
  end;
end;

{ Дописати таблицю кілець: спершу блок записів, потім блок заголовка.
  Flush тут не робиться — його робить той, хто публікує слоти. }
function PublishRings(WriteBlock: TKmWriteBlockFn; Ctx: Pointer;
  var NextFree, Limit: QWord; Gen: QWord; R: Integer; var Work: TKmCommitWork;
  out RingsPtr: TKmBlockPtr): Integer;
var
  TableHead: TKmTableHeader;
begin
  FillChar(Work.Block, KmBlockSize, 0);
  Move(Work.Rings[0], Work.Block[0], R * KmRingRecordSize);
  FillChar(RingsPtr, SizeOf(RingsPtr), 0);
  RingsPtr.Length := QWord(R) * KmRingRecordSize;
  RingsPtr.Kind := KmKindRings;
  RingsPtr.Flags := KmPtrMerkle;
  RingsPtr.Birth := Gen;
  Sha256Buf(@Work.Block[0], KmBlockSize, RingsPtr.Hash);
  FillChar(TableHead, SizeOf(TableHead), 0);
  Result := AppendBlock(WriteBlock, Ctx, NextFree, Limit, Work, TableHead.DataBlock);
  if Result <> KmOk then
    Exit;
  Move(KmTableMagic[0], TableHead.Magic[0], 8);
  TableHead.RecordSize := KmRingRecordSize;
  TableHead.RecordCount := QWord(R);
  KmRingFingerprint(TableHead.TypeFingerprint);
  TableHead.DataBlocks := 1;
  FillChar(Work.Block, KmBlockSize, 0);
  Move(TableHead, Work.Block[0], SizeOf(TableHead));
  Result := AppendBlock(WriteBlock, Ctx, NextFree, Limit, Work, RingsPtr.Offset);
end;

{ Опублікувати покоління: flush даних, слот у L0 і L1, flush, слот у L2 і L3,
  flush. Порядок живе тут один раз, а не в двох копіях. }
function PublishSlots(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  Gen, NextFree: QWord; const IndexPtr, RingsPtr: TKmBlockPtr;
  var Work: TKmCommitWork): Integer;
var
  Slot: TKmSlot;
  SlotBlock, Base: QWord;
  At, Label_: Integer;
begin
  if not Flush(V.Ctx) then
    Exit(KmErrIo);
  Slot := V.Slot;
  Slot.Generation := Gen;
  Slot.NextFree := NextFree;
  Slot.IndexRoot := IndexPtr;
  Slot.RingsRoot := RingsPtr;
  Sha256Buf(@Slot, 480, Slot.Hash);
  SlotBlock := (Gen mod KmSlotsPerLabel) div KmSlotsPerBlock;
  At := Integer(Gen mod KmSlotsPerBlock) * KmSlotSize;
  for Label_ := 0 to 3 do
  begin
    Base := LabelStart(V.Slot.TotalBlocks, Label_) + SlotBlock;
    if not V.ReadBlock(V.Ctx, Base, @Work.Block) then
      Exit(KmErrIo);
    Move(Slot, Work.Block[At], KmSlotSize);
    if not WriteBlock(V.Ctx, Base, @Work.Block) then
      Exit(KmErrIo);
    if (Label_ = 1) or (Label_ = 3) then
      if not Flush(V.Ctx) then
        Exit(KmErrIo);
  end;
  Result := KmOk;
end;

{ ---------- запис файла ---------- }

function KmPutFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: Integer; Data: Pointer; Len: LongWord;
  var Work: TKmCommitWork): Integer;
var
  Gen, NextFree, Limit, RingCount, First, I: QWord;
  FileHead: TKmFileHeader;
  DirHead: TKmDirHeader;
  Entry: TKmDirEntry;
  IndexHead: TKmIndexHeader;
  IndexEntry: TKmIndexEntry;
  FilePtr, DirPtr, IndexPtr, RingsPtr: TKmBlockPtr;
  At, N, J, R: Integer;

begin
  if (not Assigned(WriteBlock)) or (not Assigned(Flush)) or (Name = nil) or
     (NameLen < 1) or (NameLen > KmMaxNameLen) or ((Data = nil) and (Len > 0)) then
    Exit(KmErrArg);
  if Len > KmMaxInlineBytes then
    Exit(KmErrLimit);
  for J := 0 to NameLen - 1 do
    if (Name[J] = 0) or (Name[J] = Ord('/')) then
      Exit(KmErrArg);
  if ((NameLen = 1) and (Name[0] = Ord('.'))) or
     ((NameLen = 2) and (Name[0] = Ord('.')) and (Name[1] = Ord('.'))) then
    Exit(KmErrArg);
  if V.Slot.Generation = High(QWord) then
    Exit(KmErrLimit);

  Gen := V.Slot.Generation + 1;
  NextFree := V.Slot.NextFree;
  Limit := V.Slot.TotalBlocks - KmTailReservedBlocks;

  { Спершу все старе, що перейде в нове покоління. }
  Work.Count := 0;
  Work.TooMany := False;
  V.Index := V.Slot.IndexRoot;
  V.IndexGeneration := V.Slot.Generation;
  if V.Index.Kind <> KmKindNone then
  begin
    Result := KmIndexEach(V, @CollectPackage, @Work);
    if Work.TooMany then
      Exit(KmErrLimit);
    if Result <> KmOk then
      Exit;
  end;
  Result := KmRingCount(V, RingCount);
  if Result <> KmOk then
    Exit;
  First := 0;
  if RingCount >= KmCommitMaxRings then
    First := RingCount - (KmCommitMaxRings - 1);
  R := 0;
  I := First;
  while I < RingCount do
  begin
    Result := KmRingGet(V, I, Work.Rings[R]);
    if Result <> KmOk then
      Exit;
    Inc(R);
    Inc(I);
  end;

  { Файл. }
  FillChar(FileHead, SizeOf(FileHead), 0);
  Move(KmFileMagic[0], FileHead.Magic[0], 8);
  FileHead.Size := Len;
  FileHead.Flags := KmPtrInline;
  FillChar(Work.Block, KmBlockSize, 0);
  Move(FileHead, Work.Block[0], KmFileHeaderSize);
  if Len > 0 then
    Move(Data^, Work.Block[KmFileHeaderSize], Len);
  FillChar(FilePtr, SizeOf(FilePtr), 0);
  FilePtr.Length := Len;
  FilePtr.Kind := KmKindFile;
  FilePtr.Flags := KmPtrInline;
  FilePtr.Birth := Gen;
  Sha256Buf(@Work.Block[KmFileHeaderSize], Len, FilePtr.Hash);
  Result := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, FilePtr.Offset);
  if Result <> KmOk then
    Exit;

  { Тека з одного запису. }
  FillChar(DirHead, SizeOf(DirHead), 0);
  Move(KmDirMagic[0], DirHead.Magic[0], 8);
  DirHead.Count := 1;
  FillChar(Entry, SizeOf(Entry), 0);
  Entry.Child := FilePtr;
  Entry.Kind := KmKindFile;
  Entry.NameLen := NameLen;
  Move(Name^, Entry.Name[0], NameLen);
  FillChar(Work.Block, KmBlockSize, 0);
  Move(DirHead, Work.Block[0], KmDirHeaderSize);
  Move(Entry, Work.Block[KmDirHeaderSize], KmDirEntrySize);
  FillChar(DirPtr, SizeOf(DirPtr), 0);
  DirPtr.Length := KmDirHeaderSize + KmDirEntrySize;
  DirPtr.Kind := KmKindDir;
  DirPtr.Birth := Gen;
  Sha256Buf(@Work.Block[0], DirPtr.Length, DirPtr.Hash);
  Result := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, DirPtr.Offset);
  if Result <> KmOk then
    Exit;

  { Індекс: замінити той самий ключ або вставити за зростанням. }
  At := 0;
  while (At < Work.Count) and (CompareByte(Work.Keys[At][0], Key[0], KmHashSize) < 0) do
    Inc(At);
  if (At >= Work.Count) or (CompareByte(Work.Keys[At][0], Key[0], KmHashSize) <> 0) then
  begin
    if Work.Count >= KmIndexCapacity then
      Exit(KmErrLimit);
    for J := Work.Count - 1 downto At do
    begin
      Work.Keys[J + 1] := Work.Keys[J];
      Work.Ptrs[J + 1] := Work.Ptrs[J];
    end;
    Work.Keys[At] := Key;
    Inc(Work.Count);
  end;
  Work.Ptrs[At] := DirPtr;
  N := Work.Count;
  FillChar(IndexHead, SizeOf(IndexHead), 0);
  Move(KmIndexMagic[0], IndexHead.Magic[0], 8);
  IndexHead.Count := N;
  FillChar(Work.Block, KmBlockSize, 0);
  Move(IndexHead, Work.Block[0], KmIndexHeaderSize);
  for J := 0 to N - 1 do
  begin
    IndexEntry.Key := Work.Keys[J];
    IndexEntry.Ptr := Work.Ptrs[J];
    Move(IndexEntry, Work.Block[KmIndexHeaderSize + J * KmIndexEntrySize], KmIndexEntrySize);
  end;
  FillChar(IndexPtr, SizeOf(IndexPtr), 0);
  IndexPtr.Length := KmIndexHeaderSize + N * KmIndexEntrySize;
  IndexPtr.Kind := KmKindIndex;
  IndexPtr.Birth := Gen;
  Sha256Buf(@Work.Block[0], IndexPtr.Length, IndexPtr.Hash);
  Result := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, IndexPtr.Offset);
  if Result <> KmOk then
    Exit;

  { Кільця: старі й нове. }
  FillChar(Work.Rings[R], KmRingRecordSize, 0);
  Work.Rings[R].Generation := Gen;
  Work.Rings[R].IndexRoot := IndexPtr;
  Inc(R);
  Result := PublishRings(WriteBlock, V.Ctx, NextFree, Limit, Gen, R, Work, RingsPtr);
  if Result <> KmOk then
    Exit;
  Result := PublishSlots(V, WriteBlock, Flush, Gen, NextFree, IndexPtr, RingsPtr, Work);
end;

{ ---------- відкат ---------- }

const
  KmRollbackRingName = 'rollback';

function KmRollback(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  TargetRing: QWord; var Work: TKmCommitWork): Integer;
var
  Gen, NextFree, Limit, RingCount, First, I, R: QWord;
  Target, Rec: TKmRingRecord;
  RingsPtr: TKmBlockPtr;
begin
  if (not Assigned(WriteBlock)) or (not Assigned(Flush)) then
    Exit(KmErrArg);
  if V.Slot.Generation = High(QWord) then
    Exit(KmErrLimit);
  Result := KmRingCount(V, RingCount);
  if Result <> KmOk then
    Exit;
  if TargetRing >= RingCount then
    Exit(KmErrArg);
  Result := KmRingGet(V, TargetRing, Target);
  if Result <> KmOk then
    Exit;
  Gen := V.Slot.Generation + 1;
  NextFree := V.Slot.NextFree;
  Limit := V.Slot.TotalBlocks - KmTailReservedBlocks;

  { Кільця: ті самі останні KmCommitMaxRings - 1 і нове з коренем цілі. }
  First := 0;
  if RingCount >= KmCommitMaxRings then
    First := RingCount - (KmCommitMaxRings - 1);
  R := 0;
  I := First;
  while I < RingCount do
  begin
    Result := KmRingGet(V, I, Work.Rings[R]);
    if Result <> KmOk then
      Exit;
    Inc(R);
    Inc(I);
  end;
  FillChar(Rec, SizeOf(Rec), 0);
  Rec.Generation := Gen;
  Rec.IndexRoot := Target.IndexRoot;
  Move(KmRollbackRingName[0], Rec.Name[0], Length(KmRollbackRingName));
  Work.Rings[R] := Rec;
  Inc(R);

  Result := PublishRings(WriteBlock, V.Ctx, NextFree, Limit, Gen, Integer(R), Work, RingsPtr);
  if Result <> KmOk then
    Exit;
  Result := PublishSlots(V, WriteBlock, Flush, Gen, NextFree, Target.IndexRoot, RingsPtr, Work);
end;

end.
