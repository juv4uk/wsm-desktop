{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_komora_commit: нове покоління наявного тому «Комори» (ADR 0044, P4).

  Без SysUtils і без купи, над зворотними викликами «прочитати, записати блок,
  flush», тож той самий код працює на хості й у ядрі.

  Уміє покласти (або замінити) файл у пакеті й вилучити його; решта файлів пакета
  переходять у нове покоління без копіювання. Файл до 3840 байтів
  лягає вбудованим у свій блок; більший пише блоки даних і дерево хешів за
  форматом KmPtrMerkle, тим самим розкладом, що його перевіряє читач.
  Старі блоки не змінюються: все нове лягає після NextFree, а чинним стає лише
  з новим слотом.

  Порядок: дані, flush, слот у L0 і L1, flush, слот у L2 і L3, flush.

  KmRollback публікує нове покоління, корінь індексу якого — корінь старшого
  кільця. Це відкат, який переживає перезавантаження: KmSelectRing міняє вибір
  лише в пам'яті, а новий слот читач побачить і після reboot.

  KmCompact звільняє місце копіюванням (P5): переписує живе чинного покоління
  туди, де ним нічого не зайнято, і лише тоді публікує новий слот. Жоден блок
  чинного покоління не перезаписується, тож обрив живлення лишає старий стан.
  Історія відкатів після ущільнення починається заново.

  Ущільнення переносить і те, чого ядро саме не пише: підтеки, символьні
  посилання й теки з будь-якою кількістю записів (пакети, покладені з хоста).

  Межі запису: до 63 файлів у пакеті (плоска тека, без підтек), до 42 пакетів (один
  листок індексу), пам'ятаються останні 32 покоління. Вилучення теж займає нові
  блоки; місце повертає лише KmCompact.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm_komora_commit;

interface

uses
  wsm_sha256, wsm_komora_types, wsm_komora_read;

const
  KmCommitMaxRings = KmBlockSize div KmRingRecordSize;   { 32 }
  { Чотири блоки теки: заголовок і 63 записи. }
  KmCommitMaxEntries = 63;
  { Стеля об'єкта формату: об'єкт v0 не більший за 4 ГіБ - 1
    (docs/KOMORA-FORMAT.md, «Довжина об'єкта»). }
  { 4 ГіБ - 1, те саме, що QWord(High(LongWord)): Кісточка відмовляла
    High(LongWord) у сталій (ceTypeMismatch), а сталий літерал дає те саме
    значення 4294967295. }
  KmCommitMaxObjectBytes = QWord($FFFFFFFF);

type
  TKmWriteBlockFn = function(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
  TKmFlushFn = function(Ctx: Pointer): Boolean;

  { Робочі буфери. Тримати поза стеком: у ядрі він малий.
    Tree і TreeCount — по одному блоку на рівень дерева хешів: рівень
    заповнюється потоково, тож пам'ять не залежить від розміру файла. }
  TKmCommitWork = record
    Block: TKmBlock;
    Keys: array[0..KmIndexCapacity - 1] of TKmHash;
    Ptrs: array[0..KmIndexCapacity - 1] of TKmBlockPtr;
    Rings: array[0..KmCommitMaxRings - 1] of TKmRingRecord;
    Tree: array[0..KmMaxTreeLevels - 1] of TKmBlock;
    TreeCount: array[0..KmMaxTreeLevels - 1] of LongInt;
    Count: LongInt;
    TooMany: Boolean;
    Entries: array[0..KmCommitMaxEntries - 1] of TKmDirEntry;
    EntryCount: LongInt;
    TooManyEntries: Boolean;
    { Блок теки на кожному рівні вкладеності: лише для ущільнення. }
    Dirs: array[0..KmMaxPathDepth] of TKmBlock;
  end;

  { Покажчик на робочий стан запису. Був локальним типом усередині
    CollectEntry; Кісточка локальних типів не приймає, а зміст той самий. }
  TKmCommitWorkPtr = ^TKmCommitWork;

{ V має бути відкритий KmOpen. Після KmOk том V треба відкрити знову. }
function KmPutFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: LongInt; Data: Pointer; Len: LongWord;
  var Work: TKmCommitWork): LongInt;

{ Вилучає файл із пакета новим поколінням. KmErrNotFound, якщо пакета чи файла
  нема. Старе покоління лишається доступним відкатом. }
function KmRemoveFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: LongInt;
  var Work: TKmCommitWork): LongInt;

{ Відкат на покоління кільця TargetRing: публікує нове покоління з тим самим
  коренем індексу, тож старий вміст стає чинним і після перезавантаження.
  TargetRing = RingCount - 1 дає ту саму вміст під новим поколінням (redo).
  V має бути відкритий KmOpen. Після KmOk том V треба відкрити знову. }
function KmRollback(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  TargetRing: QWord; var Work: TKmCommitWork): LongInt;

{ Ущільнення. Після KmOk том V треба відкрити знову. AtStart = False означає,
  що копію покладено в кінець (початок був зайнятий) і ще один виклик перенесе
  її на початок. KmErrLimit: вільного шматка під копію нема, нічого не змінено. }
function KmCompact(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  var Work: TKmCommitWork; var AtStart: Boolean): LongInt;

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
  CollectPackage := True;
end;

{ ---------- спільні кроки публікації ---------- }

{ Записати Work.Block у наступний вільний блок. }
function AppendBlock(WriteBlock: TKmWriteBlockFn; Ctx: Pointer;
  var NextFree, Limit: QWord; var Work: TKmCommitWork; var Where: QWord): LongInt;
begin
  if NextFree >= Limit then
    Exit(KmErrLimit);
  Where := NextFree;
  if not WriteBlock(Ctx, Where, @Work.Block) then
    Exit(KmErrIo);
  Inc(NextFree);
  AppendBlock := KmOk;
end;

{ Початок мітки L: 0 і 1 на початку тому, 2 і 3 у кінці. }
function LabelStart(TotalBlocks: QWord; L: LongInt): QWord;
begin
  case L of
    0: LabelStart := 0;
    1: LabelStart := KmLabelBlocks;
    2: LabelStart := TotalBlocks - 2 * KmLabelBlocks;
  else
    LabelStart := TotalBlocks - KmLabelBlocks;
  end;
end;

{ Дописати таблицю кілець: спершу блок записів, потім блок заголовка.
  Flush тут не робиться — його робить той, хто публікує слоти. }
function PublishRings(WriteBlock: TKmWriteBlockFn; Ctx: Pointer;
  var NextFree, Limit: QWord; Gen: QWord; R: LongInt; var Work: TKmCommitWork;
  var RingsPtr: TKmBlockPtr): LongInt;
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
  PublishRings := AppendBlock(WriteBlock, Ctx, NextFree, Limit, Work, TableHead.DataBlock);
  if PublishRings <> KmOk then
    Exit;
  Move(KmTableMagic[0], TableHead.Magic[0], 8);
  TableHead.RecordSize := KmRingRecordSize;
  TableHead.RecordCount := QWord(R);
  KmRingFingerprint(TableHead.TypeFingerprint);
  TableHead.DataBlocks := 1;
  FillChar(Work.Block, KmBlockSize, 0);
  Move(TableHead, Work.Block[0], SizeOf(TableHead));
  PublishRings := AppendBlock(WriteBlock, Ctx, NextFree, Limit, Work, RingsPtr.Offset);
end;

{ Опублікувати покоління: flush даних, слот у L0 і L1, flush, слот у L2 і L3,
  flush. Порядок живе тут один раз, а не в двох копіях. }
function PublishSlots(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  Gen, NextFree: QWord; const IndexPtr, RingsPtr: TKmBlockPtr;
  var Work: TKmCommitWork): LongInt;
var
  Slot: TKmSlot;
  SlotBlock, Base: QWord;
  At, Label_: LongInt;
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
  At := LongInt(Gen mod KmSlotsPerBlock) * KmSlotSize;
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
  PublishSlots := KmOk;
end;

{ Геометрія дерева хешів: та сама арифметика, що в читачі (TreeGeometry). }
function TreeGeometry(DataBlocks: QWord; var N: array of QWord; var L: LongWord): Boolean;
var
  Cur: QWord;
begin
  L := 0;
  TreeGeometry := True;
  if DataBlocks <= 1 then
    Exit;
  Cur := DataBlocks;
  while True do
  begin
    if L >= KmMaxTreeLevels then
      Exit(False);
    N[L] := Cur;
    Inc(L);
    if Cur <= KmHashFanout then
      Break;
    Cur := (Cur + (KmHashFanout - 1)) div KmHashFanout;
  end;
end;

{ Блоків на рівні L для N хешів. }
function LevelBlocks(Hashes: QWord): QWord;
begin
  LevelBlocks := (Hashes + (KmHashFanout - 1)) div KmHashFanout;
end;

{ ---------- запис великого файла ---------- }

{ Файл довший за KmMaxInlineBytes: блоки даних, дерево хешів, заголовок.
  Блоки вже вийшли за NextFree, тож пишемо за точними адресами, а не через
  AppendBlock; публікація слота лишається за KmPutFile. }
function WriteMerkleFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn;
  var NextFree, Limit: QWord; Gen: QWord; Data: Pointer; Len: QWord;
  var Work: TKmCommitWork; var FilePtr: TKmBlockPtr): LongInt;
var
  N, Start: array[0..KmMaxTreeLevels - 1] of QWord;
  Filled: array[0..KmMaxTreeLevels - 1] of QWord;
  Pushed: array[0..KmMaxTreeLevels - 1] of QWord;
  { Невдалий запис блока дерева: Push виходить лише з себе, тож без цього
    прапорця KmPutFile опублікував би покоління з нульовим коренем. }
  Failed: Boolean;
  Levels, K: LongWord;
  DataBlocks, TotalTree, DataBlock, TreeBlock, HeaderBlock, I, Take: QWord;
  H, Root: TKmHash;
  FileHead: TKmFileHeader;
  Left: QWord;

  { Покласти хеш на рівень: заповнити блок, а коли він повний або це останній
    хеш рівня — записати його й підняти його хеш на рівень вище. }
  procedure Push(Level: LongInt; const Hash: TKmHash);
  var
    Count: LongInt;
    BlockHash: TKmHash;
    At: QWord;
  begin
    Count := Work.TreeCount[Level];
    Move(Hash, Work.Tree[Level][Count * KmHashSize], KmHashSize);
    Inc(Count);
    Work.TreeCount[Level] := Count;
    Inc(Pushed[Level]);
    { Блок пишеться, коли буфер повний або коли це останній хеш рівня. }
    if (Count < KmHashFanout) and (Pushed[Level] < N[Level]) then
      Exit;
    FillChar(Work.Block, KmBlockSize, 0);
    Move(Work.Tree[Level][0], Work.Block[0], Count * KmHashSize);
    At := TreeBlock + Start[Level] + Filled[Level];
    Inc(Filled[Level]);
    if not WriteBlock(V.Ctx, At, @Work.Block) then
    begin
      { Буфер скидаємо завжди: інакше наступний Push писав би за межами
        Work.Tree[Level], а Count = 129 дав би 4128 байтів у 4096-байтовий блок. }
      Failed := True;
      Work.TreeCount[Level] := 0;
      Exit;
    end;
    Work.TreeCount[Level] := 0;
    Sha256Buf(@Work.Block[0], Count * KmHashSize, BlockHash);
    if Level = Levels - 1 then
      Root := BlockHash
    else
      Push(Level + 1, BlockHash);
  end;

begin
  WriteMerkleFile := KmErrArg;
  if (Len = 0) or (Data = nil) then
    Exit;
  if Len > KmCommitMaxObjectBytes then
    Exit(KmErrLimit);
  DataBlocks := (Len + KmBlockSize - 1) div KmBlockSize;
  if not TreeGeometry(DataBlocks, N, Levels) then
    Exit(KmErrLimit);
  if Levels = 0 then
    N[0] := DataBlocks;
  TotalTree := 0;
  if Levels > 0 then
    for K := 0 to Levels - 1 do
      TotalTree := TotalTree + LevelBlocks(N[K]);

  { Місце: дані, дерево, заголовок. Рахуємо без переповнення. }
  if NextFree >= Limit then
    Exit(KmErrLimit);
  if DataBlocks + TotalTree + 1 > Limit - NextFree then
    Exit(KmErrLimit);
  DataBlock := NextFree;
  Inc(NextFree, DataBlocks);
  TreeBlock := NextFree;
  Inc(NextFree, TotalTree);
  HeaderBlock := NextFree;
  Inc(NextFree);

  if Levels > 0 then
  begin
    Start[0] := 0;
    for K := 1 to Levels - 1 do
      Start[K] := Start[K - 1] + LevelBlocks(N[K - 1]);
    for K := 0 to Levels - 1 do
    begin
      Work.TreeCount[K] := 0;
      Filled[K] := 0;
      Pushed[K] := 0;
    end;
  end;
  FillChar(Root, SizeOf(Root), 0);
  Failed := False;

  Left := Len;
  for I := 0 to DataBlocks - 1 do
  begin
    FillChar(Work.Block, KmBlockSize, 0);
    Take := KmBlockSize;
    if Left < Take then
      Take := Left;
    Move(PByte(Data)[I * KmBlockSize], Work.Block[0], Take);
    Left := Left - Take;
    if not WriteBlock(V.Ctx, DataBlock + I, @Work.Block) then
      Exit(KmErrIo);
    Sha256Buf(@Work.Block[0], KmBlockSize, H);
    if Levels = 0 then
      Root := H
    else
    begin
      Push(0, H);
      if Failed then
        Exit(KmErrIo);
    end;
  end;
  { Останній блок кожного рівня пишеться з Push; перевіряємо його результат
    до заголовка, щоб корінь не лишився нульовим. }
  if Failed then
    Exit(KmErrIo);

  { Заголовок файла: ті самі поля, що пише wsm_komora_write для KmPtrMerkle. }
  FillChar(FileHead, SizeOf(FileHead), 0);
  Move(KmFileMagic[0], FileHead.Magic[0], 8);
  FileHead.Size := Len;
  FileHead.Flags := KmPtrMerkle;
  FileHead.DataBlock := DataBlock;
  FileHead.DataBlocks := DataBlocks;
  FileHead.TreeLevels := Levels;
  if Levels > 0 then
    FileHead.TreeBlock := TreeBlock;
  FillChar(Work.Block, KmBlockSize, 0);
  Move(FileHead, Work.Block[0], KmFileHeaderSize);
  if not WriteBlock(V.Ctx, HeaderBlock, @Work.Block) then
    Exit(KmErrIo);

  FillChar(FilePtr, SizeOf(FilePtr), 0);
  FilePtr.Length := Len;
  FilePtr.Kind := KmKindFile;
  FilePtr.Flags := KmPtrMerkle;
  FilePtr.Birth := Gen;
  FilePtr.Offset := HeaderBlock;
  FilePtr.Hash := Root;
  WriteMerkleFile := KmOk;
end;

{ ---------- запис файла ---------- }

function CollectEntry(Ctx: Pointer; const E: TKmDirEntry): Boolean;
var
  Work: TKmCommitWorkPtr;
begin
  { Без `with`: Кісточка його не розбирає, а переписати тут простіше, ніж
    розширювати мову (#2760). Семантика та сама. }
  Work := TKmCommitWorkPtr(Ctx);
  if Work^.EntryCount >= KmCommitMaxEntries then
  begin
    Work^.TooManyEntries := True;
    Exit(False);
  end;
  Work^.Entries[Work^.EntryCount] := E;
  Inc(Work^.EntryCount);
  CollectEntry := True;
end;

{ -1, 0 чи 1: порядок імен у теці, той самий, що перевіряє читач. }
function EntryOrder(const E: TKmDirEntry; Name: PByte; NameLen: LongInt): LongInt;
var
  I, M: LongInt;
begin
  M := E.NameLen;
  if NameLen < M then
    M := NameLen;
  for I := 0 to M - 1 do
    if E.Name[I] <> Name[I] then
    begin
      if E.Name[I] < Name[I] then
        Exit(-1);
      Exit(1);
    end;
  if E.NameLen < NameLen then
    EntryOrder := -1
  else if E.NameLen > NameLen then
    EntryOrder := 1
  else
    EntryOrder := 0;
end;

{ Тека з Work.Entries: заголовок і записи по 256 байтів у суміжних блоках. }
function WriteDir(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; var NextFree: QWord;
  Limit, Gen: QWord; var Work: TKmCommitWork; var DirPtr: TKmBlockPtr): LongInt;
const
  PerBlock = KmBlockSize div KmDirEntrySize;
var
  DirHead: TKmDirHeader;
  Hash: TSha256Ctx;
  Slot, InBlock, Total: LongInt;
  Offset, Left, Take: QWord;
begin
  FillChar(DirPtr, SizeOf(DirPtr), 0);
  DirPtr.Length := KmDirHeaderSize + QWord(Work.EntryCount) * KmDirEntrySize;
  DirPtr.Kind := KmKindDir;
  DirPtr.Birth := Gen;
  Total := Work.EntryCount + 1;
  Left := DirPtr.Length;
  Sha256Init(Hash);
  Slot := 0;
  while Slot < Total do
  begin
    FillChar(Work.Block, KmBlockSize, 0);
    for InBlock := 0 to PerBlock - 1 do
    begin
      if Slot >= Total then
        Break;
      if Slot = 0 then
      begin
        FillChar(DirHead, SizeOf(DirHead), 0);
        Move(KmDirMagic[0], DirHead.Magic[0], 8);
        DirHead.Count := Work.EntryCount;
        Move(DirHead, Work.Block[0], KmDirHeaderSize);
      end
      else
        Move(Work.Entries[Slot - 1], Work.Block[InBlock * KmDirEntrySize], KmDirEntrySize);
      Inc(Slot);
    end;
    Take := Left;
    if Take > KmBlockSize then
      Take := KmBlockSize;
    Sha256Update(Hash, @Work.Block[0], Take);
    Left := Left - Take;
    WriteDir := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, Offset);
    if WriteDir <> KmOk then
      Exit;
    if Slot <= PerBlock then
      DirPtr.Offset := Offset;
  end;
  Sha256Final(Hash, DirPtr.Hash);
  WriteDir := KmOk;
end;

{ Листок індексу з Work.Keys і Work.Ptrs. }
function WriteIndex(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; var NextFree: QWord;
  Limit, Gen: QWord; var Work: TKmCommitWork; var IndexPtr: TKmBlockPtr): LongInt;
var
  IndexHead: TKmIndexHeader;
  IndexEntry: TKmIndexEntry;
  J, N: LongInt;
begin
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
  WriteIndex := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, IndexPtr.Offset);
end;

{ Спільне для запису й вилучення: нове покоління пакета Key. }
function CommitFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: LongInt; Data: Pointer; Len: LongWord;
  Remove: Boolean; var Work: TKmCommitWork): LongInt;
var
  Gen, NextFree, Limit, RingCount, First, I: QWord;
  FileHead: TKmFileHeader;
  Entry: TKmDirEntry;
  Pos_: LongInt;
  Exists_: Boolean;
  FilePtr, DirPtr, IndexPtr, RingsPtr: TKmBlockPtr;
  At, J, R: LongInt;

begin
  if (not Assigned(WriteBlock)) or (not Assigned(Flush)) or (Name = nil) or
     (NameLen < 1) or (NameLen > KmMaxNameLen) or ((Data = nil) and (Len > 0)) then
    Exit(KmErrArg);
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
    CommitFile := KmIndexEach(V, @CollectPackage, @Work);
    if Work.TooMany then
      Exit(KmErrLimit);
    if CommitFile <> KmOk then
      Exit;
  end;
  CommitFile := KmRingCount(V, RingCount);
  if CommitFile <> KmOk then
    Exit;
  First := 0;
  if RingCount >= KmCommitMaxRings then
    First := RingCount - (KmCommitMaxRings - 1);
  R := 0;
  I := First;
  while I < RingCount do
  begin
    CommitFile := KmRingGet(V, I, Work.Rings[R]);
    if CommitFile <> KmOk then
      Exit;
    Inc(R);
    Inc(I);
  end;

  { Чинні файли пакета: без них новий корінь мовчки загубив би сусідів. }
  Work.EntryCount := 0;
  Work.TooManyEntries := False;
  At := 0;
  while (At < Work.Count) and (CompareByte(Work.Keys[At][0], Key[0], KmHashSize) <> 0) do
    Inc(At);
  if At < Work.Count then
  begin
    CommitFile := KmDirEach(V, Work.Ptrs[At], @CollectEntry, @Work);
    if Work.TooManyEntries then
      Exit(KmErrLimit);
    if CommitFile <> KmOk then
      Exit;
  end;
  Pos_ := 0;
  while (Pos_ < Work.EntryCount) and (EntryOrder(Work.Entries[Pos_], Name, NameLen) < 0) do
    Inc(Pos_);
  Exists_ := (Pos_ < Work.EntryCount) and (EntryOrder(Work.Entries[Pos_], Name, NameLen) = 0);
  if Remove then
  begin
    if not Exists_ then
      Exit(KmErrNotFound);
    for J := Pos_ to Work.EntryCount - 2 do
      Work.Entries[J] := Work.Entries[J + 1];
    Dec(Work.EntryCount);
  end
  else if not Exists_ and (Work.EntryCount >= KmCommitMaxEntries) then
    Exit(KmErrLimit);

  if not Remove then
  begin
  { Файл: вбудований у свій блок або блоки даних і дерево хешів. }
  if Len > KmMaxInlineBytes then
  begin
    CommitFile := WriteMerkleFile(V, WriteBlock, NextFree, Limit, Gen, Data, Len, Work, FilePtr);
    if CommitFile <> KmOk then
      Exit;
  end
  else
  begin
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
    CommitFile := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, FilePtr.Offset);
    if CommitFile <> KmOk then
      Exit;
  end;

  if not Exists_ then
  begin
    for J := Work.EntryCount - 1 downto Pos_ do
      Work.Entries[J + 1] := Work.Entries[J];
    Inc(Work.EntryCount);
  end;
  FillChar(Entry, SizeOf(Entry), 0);
  Entry.Child := FilePtr;
  Entry.Kind := KmKindFile;
  Entry.NameLen := NameLen;
  Move(Name^, Entry.Name[0], NameLen);
  Work.Entries[Pos_] := Entry;
  end;

  CommitFile := WriteDir(V, WriteBlock, NextFree, Limit, Gen, Work, DirPtr);
  if CommitFile <> KmOk then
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
  CommitFile := WriteIndex(V, WriteBlock, NextFree, Limit, Gen, Work, IndexPtr);
  if CommitFile <> KmOk then
    Exit;

  { Кільця: старі й нове. }
  FillChar(Work.Rings[R], KmRingRecordSize, 0);
  Work.Rings[R].Generation := Gen;
  Work.Rings[R].IndexRoot := IndexPtr;
  Inc(R);
  CommitFile := PublishRings(WriteBlock, V.Ctx, NextFree, Limit, Gen, R, Work, RingsPtr);
  if CommitFile <> KmOk then
    Exit;
  CommitFile := PublishSlots(V, WriteBlock, Flush, Gen, NextFree, IndexPtr, RingsPtr, Work);
end;

function KmPutFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: LongInt; Data: Pointer; Len: LongWord;
  var Work: TKmCommitWork): LongInt;
begin
  KmPutFile := CommitFile(V, WriteBlock, Flush, Key, Name, NameLen, Data, Len, False, Work);
end;

function KmRemoveFile(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  const Key: TKmHash; Name: PByte; NameLen: LongInt;
  var Work: TKmCommitWork): LongInt;
begin
  KmRemoveFile := CommitFile(V, WriteBlock, Flush, Key, Name, NameLen, nil, 0, True, Work);
end;

{ ---------- відкат ---------- }

const
  KmRollbackRingName = 'rollback';

function KmRollback(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  TargetRing: QWord; var Work: TKmCommitWork): LongInt;
var
  Gen, NextFree, Limit, RingCount, First, I, R: QWord;
  Target, Rec: TKmRingRecord;
  RingsPtr: TKmBlockPtr;
begin
  if (not Assigned(WriteBlock)) or (not Assigned(Flush)) then
    Exit(KmErrArg);
  if V.Slot.Generation = High(QWord) then
    Exit(KmErrLimit);
  KmRollback := KmRingCount(V, RingCount);
  if KmRollback <> KmOk then
    Exit;
  if TargetRing >= RingCount then
    Exit(KmErrArg);
  KmRollback := KmRingGet(V, TargetRing, Target);
  if KmRollback <> KmOk then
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
    KmRollback := KmRingGet(V, I, Work.Rings[R]);
    if KmRollback <> KmOk then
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

  KmRollback := PublishRings(WriteBlock, V.Ctx, NextFree, Limit, Gen, LongInt(R), Work, RingsPtr);
  if KmRollback <> KmOk then
    Exit;
  KmRollback := PublishSlots(V, WriteBlock, Flush, Gen, NextFree, Target.IndexRoot, RingsPtr, Work);
end;

{ ---------- ущільнення (P5) ---------- }

type
  PKmHead = ^TKmTableHeader;
  TKmLive = record
    Need: QWord;      { скільки блоків займе копія }
    Lowest: QWord;    { найнижчий зайнятий блок чинного покоління }
  end;

procedure Occupy(var Live: TKmLive; Block, Blocks: QWord; Copied: Boolean);
begin
  if Blocks = 0 then
    Exit;
  if Block < Live.Lowest then
    Live.Lowest := Block;
  if Copied then
    Live.Need := Live.Need + Blocks;
end;

function BytesBlocks(Len: QWord): QWord;
begin
  BytesBlocks := (Len + KmBlockSize - 1) div KmBlockSize;
end;

{ Скільки блоків дерева хешів має файл із DataBlocks блоками даних. }
function TreeBlocks(DataBlocks: QWord; var Total: QWord): Boolean;
var
  N: array[0..KmMaxTreeLevels - 1] of QWord;
  L, K: LongWord;
begin
  Total := 0;
  TreeBlocks := TreeGeometry(DataBlocks, N, L);
  if TreeBlocks and (L > 0) then
    for K := 0 to L - 1 do
      Total := Total + LevelBlocks(N[K]);
end;

{ Прочитати заголовок файла в Work.Block. }
function ReadHead(var V: TKmVolume; const P: TKmBlockPtr; var Work: TKmCommitWork;
  var Head: TKmFileHeader): LongInt;
begin
  if not V.ReadBlock(V.Ctx, P.Offset, @Work.Block) then
    Exit(KmErrIo);
  Move(Work.Block[0], Head, SizeOf(Head));
  if CompareByte(Head.Magic[0], KmFileMagic[0], 8) <> 0 then
    Exit(KmErrCorrupt);
  ReadHead := KmOk;
end;

{ Переписати DataBlocks блоків поспіль через Work.Tree[0]. }
function CopyBlocks(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; From, Blocks: QWord;
  var NextFree, Limit: QWord; var Work: TKmCommitWork; var Where: QWord): LongInt;
var
  I: QWord;
begin
  Where := 0;
  if Blocks = 0 then
    Exit(KmOk);
  if (NextFree > Limit) or (Blocks > Limit - NextFree) then
    Exit(KmErrLimit);
  Where := NextFree;
  for I := 0 to Blocks - 1 do
  begin
    if not V.ReadBlock(V.Ctx, From + I, @Work.Tree[0]) then
      Exit(KmErrIo);
    if not WriteBlock(V.Ctx, NextFree, @Work.Tree[0]) then
      Exit(KmErrIo);
    Inc(NextFree);
  end;
  CopyBlocks := KmOk;
end;

{ Копія одного файла; хеші не міняються, бо вміст той самий. }
function CopyObject(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; var P: TKmBlockPtr;
  var NextFree, Limit: QWord; var Work: TKmCommitWork): LongInt;
var
  Head: TKmFileHeader;
  Tree, DataAt, TreeAt, HeadAt: QWord;
begin
  if P.Flags <> KmPtrMerkle then
  begin
    CopyObject := CopyBlocks(V, WriteBlock, P.Offset, 1, NextFree, Limit, Work, HeadAt);
    P.Offset := HeadAt;
    Exit;
  end;
  CopyObject := ReadHead(V, P, Work, Head);
  if CopyObject <> KmOk then
    Exit;
  if not TreeBlocks(Head.DataBlocks, Tree) then
    Exit(KmErrCorrupt);
  CopyObject := CopyBlocks(V, WriteBlock, Head.DataBlock, Head.DataBlocks, NextFree, Limit,
    Work, DataAt);
  if CopyObject <> KmOk then
    Exit;
  CopyObject := CopyBlocks(V, WriteBlock, Head.TreeBlock, Tree, NextFree, Limit, Work, TreeAt);
  if CopyObject <> KmOk then
    Exit;
  Head.DataBlock := DataAt;
  Head.TreeBlock := TreeAt;
  { решта блока заголовка переходить як є }
  if not V.ReadBlock(V.Ctx, P.Offset, @Work.Block) then
    Exit(KmErrIo);
  Move(Head, Work.Block[0], SizeOf(Head));
  CopyObject := AppendBlock(WriteBlock, V.Ctx, NextFree, Limit, Work, HeadAt);
  P.Offset := HeadAt;
end;

type
  PKmEntry = ^TKmDirEntry;

const
  KmEntriesPerBlock = KmBlockSize div KmDirEntrySize;   { 16, заголовок теж запис }

function SkipEntry(Ctx: Pointer; const E: TKmDirEntry): Boolean;
begin
  SkipEntry := True;
end;

{ Файл або символьне посилання: заголовок, а за великого вмісту дані й дерево. }
function MeasureObject(var V: TKmVolume; const P: TKmBlockPtr; var Work: TKmCommitWork;
  var Live: TKmLive): LongInt;
var
  Head: TKmFileHeader;
  Tree: QWord;
begin
  Occupy(Live, P.Offset, 1, True);
  if P.Flags <> KmPtrMerkle then
    Exit(KmOk);
  MeasureObject := ReadHead(V, P, Work, Head);
  if MeasureObject <> KmOk then
    Exit;
  if not TreeBlocks(Head.DataBlocks, Tree) then
    Exit(KmErrCorrupt);
  Occupy(Live, Head.DataBlock, Head.DataBlocks, True);
  Occupy(Live, Head.TreeBlock, Tree, True);
end;

{ Тека з усім, що під нею. KmDirEach спершу перевіряє її цілком (хеш, записи,
  вказівники); далі записи беруться з буфера свого рівня. }
function MeasureTree(var V: TKmVolume; const Dir: TKmBlockPtr; Depth: LongInt;
  var Work: TKmCommitWork; var Live: TKmLive): LongInt;
var
  I, Count, Slot: QWord;
  E: PKmEntry;
begin
  if Depth > KmMaxPathDepth then
    Exit(KmErrLimit);
  MeasureTree := KmDirEach(V, Dir, @SkipEntry, nil);
  if MeasureTree <> KmOk then
    Exit;
  Occupy(Live, Dir.Offset, BytesBlocks(Dir.Length), True);
  Count := (Dir.Length - KmDirHeaderSize) div KmDirEntrySize;
  I := 0;
  while I < Count do
  begin
    Slot := I + 1;
    if (I = 0) or (Slot mod KmEntriesPerBlock = 0) then
      if not V.ReadBlock(V.Ctx, Dir.Offset + Slot div KmEntriesPerBlock,
           @Work.Dirs[Depth]) then
        Exit(KmErrIo);
    E := PKmEntry(@Work.Dirs[Depth][(Slot mod KmEntriesPerBlock) * KmDirEntrySize]);
    if E^.Kind = KmKindDir then
      MeasureTree := MeasureTree(V, E^.Child, Depth + 1, Work, Live)
    else if (E^.Kind = KmKindFile) or (E^.Kind = KmKindSymlink) then
      MeasureTree := MeasureObject(V, E^.Child, Work, Live)
    else
      MeasureTree := KmErrType;
    if MeasureTree <> KmOk then
      Exit;
    Inc(I);
  end;
  MeasureTree := KmOk;
end;

{ Копія теки з усім вмістом. Місце під саму теку займається наперед, діти
  лягають за нею, а блоки теки пишуться вже з новими вказівниками. }
function CopyTree(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; var Dir: TKmBlockPtr;
  Depth: LongInt; Gen: QWord; var NextFree, Limit: QWord; var Work: TKmCommitWork): LongInt;
var
  Hash: TSha256Ctx;
  Blocks, Bi, Slot, Total, Where, Left, Take: QWord;
  E: PKmEntry;
begin
  if Depth > KmMaxPathDepth then
    Exit(KmErrLimit);
  Blocks := BytesBlocks(Dir.Length);
  if (NextFree > Limit) or (Blocks > Limit - NextFree) then
    Exit(KmErrLimit);
  Where := NextFree;
  NextFree := NextFree + Blocks;
  Total := (Dir.Length - KmDirHeaderSize) div KmDirEntrySize + 1;
  Left := Dir.Length;
  Sha256Init(Hash);
  Slot := 1;                              { запис 0 це заголовок теки }
  for Bi := 0 to Blocks - 1 do
  begin
    if not V.ReadBlock(V.Ctx, Dir.Offset + Bi, @Work.Dirs[Depth]) then
      Exit(KmErrIo);
    while (Slot < Total) and (Slot div KmEntriesPerBlock = Bi) do
    begin
      E := PKmEntry(@Work.Dirs[Depth][(Slot mod KmEntriesPerBlock) * KmDirEntrySize]);
      if E^.Kind = KmKindDir then
        CopyTree := CopyTree(V, WriteBlock, E^.Child, Depth + 1, Gen, NextFree, Limit, Work)
      else
        CopyTree := CopyObject(V, WriteBlock, E^.Child, NextFree, Limit, Work);
      if CopyTree <> KmOk then
        Exit;
      Inc(Slot);
    end;
    Take := Left;
    if Take > KmBlockSize then
      Take := KmBlockSize;
    Sha256Update(Hash, @Work.Dirs[Depth], Take);
    Left := Left - Take;
    if not WriteBlock(V.Ctx, Where + Bi, @Work.Dirs[Depth]) then
      Exit(KmErrIo);
  end;
  Sha256Final(Hash, Dir.Hash);
  Dir.Offset := Where;
  Dir.Birth := Gen;
  CopyTree := KmOk;
end;

function MeasureLive(var V: TKmVolume; var Work: TKmCommitWork; var Live: TKmLive): LongInt;
var
  At: LongInt;
begin
  Live.Need := 0;
  Live.Lowest := High(QWord);
  { індекс і таблиця кілець копіюються заново: по одному й двох блоках }
  Occupy(Live, V.Slot.IndexRoot.Offset, BytesBlocks(V.Slot.IndexRoot.Length), False);
  Occupy(Live, V.Slot.RingsRoot.Offset, 1, False);
  if not V.ReadBlock(V.Ctx, V.Slot.RingsRoot.Offset, @Work.Block) then
    Exit(KmErrIo);
  Occupy(Live, PKmHead(@Work.Block)^.DataBlock,
    PKmHead(@Work.Block)^.DataBlocks, False);
  Live.Need := 3;
  for At := 0 to Work.Count - 1 do
  begin
    if Work.Ptrs[At].Kind <> KmKindDir then
      Exit(KmErrType);
    MeasureLive := MeasureTree(V, Work.Ptrs[At], 0, Work, Live);
    if MeasureLive <> KmOk then
      Exit;
  end;
  MeasureLive := KmOk;
end;

function KmCompact(var V: TKmVolume; WriteBlock: TKmWriteBlockFn; Flush: TKmFlushFn;
  var Work: TKmCommitWork; var AtStart: Boolean): LongInt;
var
  Live: TKmLive;
  Gen, NextFree, Limit: QWord;
  At: LongInt;
  IndexPtr, RingsPtr: TKmBlockPtr;
begin
  AtStart := False;
  if (not Assigned(WriteBlock)) or (not Assigned(Flush)) then
    Exit(KmErrArg);
  if V.Slot.Generation = High(QWord) then
    Exit(KmErrLimit);
  V.Index := V.Slot.IndexRoot;
  V.IndexGeneration := V.Slot.Generation;
  if V.Index.Kind = KmKindNone then
    Exit(KmErrNotFound);
  Work.Count := 0;
  Work.TooMany := False;
  KmCompact := KmIndexEach(V, @CollectPackage, @Work);
  if Work.TooMany then
    Exit(KmErrLimit);
  if KmCompact <> KmOk then
    Exit;
  KmCompact := MeasureLive(V, Work, Live);
  if KmCompact <> KmOk then
    Exit;

  { На початок, якщо там нема нічого чинного; інакше в кінець. Limit не дає
    дійти до жодного чинного блока. }
  if (Live.Lowest >= KmFirstDataBlock) and (Live.Need <= Live.Lowest - KmFirstDataBlock) then
  begin
    AtStart := True;
    NextFree := KmFirstDataBlock;
    Limit := Live.Lowest;
  end
  else
  begin
    NextFree := V.Slot.NextFree;
    Limit := V.Slot.TotalBlocks - KmTailReservedBlocks;
    if Live.Need > Limit - NextFree then
      Exit(KmErrLimit);
  end;

  Gen := V.Slot.Generation + 1;
  for At := 0 to Work.Count - 1 do
  begin
    KmCompact := CopyTree(V, WriteBlock, Work.Ptrs[At], 0, Gen, NextFree, Limit, Work);
    if KmCompact <> KmOk then
      Exit;
  end;
  KmCompact := WriteIndex(V, WriteBlock, NextFree, Limit, Gen, Work, IndexPtr);
  if KmCompact <> KmOk then
    Exit;
  FillChar(Work.Rings[0], KmRingRecordSize, 0);
  Work.Rings[0].Generation := Gen;
  Work.Rings[0].IndexRoot := IndexPtr;
  KmCompact := PublishRings(WriteBlock, V.Ctx, NextFree, Limit, Gen, 1, Work, RingsPtr);
  if KmCompact <> KmOk then
    Exit;
  KmCompact := PublishSlots(V, WriteBlock, Flush, Gen, NextFree, IndexPtr, RingsPtr, Work);
end;

end.
