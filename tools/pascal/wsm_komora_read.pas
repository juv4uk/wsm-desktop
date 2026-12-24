{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_komora_read: читач "Комори" v0 (ADR 0044, docs/KOMORA-FORMAT.md), P1.

  Без SysUtils, Classes і купи: лише wsm_sha256 і wsm_komora_types. Пристрій
  задається одним зворотним викликом "прочитати блок 4 КіБ", тож той самий код
  читає файл-образ, virtio-blk у ядрі чи пам'ять.

  Правило: читач ніколи не віддає хибні дані. Усе, що віддається, пройшло перевірку
  хеша від слота до листка; будь-яка невідповідність дає код помилки. Попереднє
  покоління береться лише явно (KmSelectRing), мовчазного відкату нема.

  Не потокобезпечно: том має власні буфери (3 по 4 КіБ), одночасні виклики не можна.
  Читач нічого не пише.
}
{$mode objfpc}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm_komora_read;

interface

uses
  wsm_sha256, wsm_komora_types;

const
  KmOk = 0;
  KmErrIo = 1;         { пристрій не віддав блок }
  KmErrNoVolume = 2;   { жодного чинного слота }
  KmErrCorrupt = 3;    { структура недійсна }
  KmErrHash = 4;       { хеш не збігся }
  KmErrNotFound = 5;
  KmErrArg = 6;
  KmErrType = 7;       { не той вид об'єкта або відбиток типу }
  KmErrLimit = 8;

  KmMaxIndexLevel = 7;
  KmMaxPathDepth = 16;

type
  TKmReadBlockFn = function(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
  TKmBlock = array[0..KmBlockSize - 1] of Byte;

  TKmVolume = record
    ReadBlock: TKmReadBlockFn;
    Ctx: Pointer;
    DeviceBlocks: QWord;
    Slot: TKmSlot;            { чинний слот найбільшого покоління }
    ValidSlots: LongWord;     { скільки чинних слотів знайдено у 4 мітках }
    Index: TKmBlockPtr;       { поточний корінь індексу (KmSelectRing міняє) }
    IndexGeneration: QWord;
    Tree: TKmBlock;           { робочі буфери }
    Data: TKmBlock;
    Node: TKmBlock;
  end;

  { Безперервний вміст з деревом хешів, або вбудований. }
  TKmExtent = record
    Size: QWord;
    IsInline: Boolean;
    Root: TKmHash;
    HeaderBlock: QWord;
    DataBlock, DataBlocks, TreeBlock: QWord;
    TreeLevels: LongWord;
  end;

  TKmTableInfo = record
    RecordSize: LongWord;
    RecordCount: QWord;
    Extent: TKmExtent;
  end;

  { Кадр обходу індексу для KmIndexEach. Раніше був локальним типом
    усередині функції; Кісточка локальних типів не приймає, а зміст той
    самий - тому рівневий тип з унікальним ім'ям. }
  TKmIndexFrame = record
    P: TKmBlockPtr;
    Next: Integer;
    MinKey: TKmHash;
    HaveMin: Boolean;
  end;

  TKmIndexVisit = function(Ctx: Pointer; const Key: TKmHash; const P: TKmBlockPtr): Boolean;
  TKmDirVisit = function(Ctx: Pointer; const E: TKmDirEntry): Boolean;

{ Відбиток типу запису кілець: SHA-256 від ASCII-опису. }
procedure KmRingFingerprint(out H: TKmHash);

{ Відкрити том: переглянути всі слоти чотирьох міток, узяти чинний з найбільшим
  покоління. DeviceBlocks має збігатися з TotalBlocks слота. }
function KmOpen(var V: TKmVolume; ReadBlock: TKmReadBlockFn; Ctx: Pointer;
  DeviceBlocks: QWord): Integer;

{ Кільця (покоління). Кількість і запис за номером (0 = найстарше). }
function KmRingCount(var V: TKmVolume; out Count: QWord): Integer;
function KmRingGet(var V: TKmVolume; I: QWord; out R: TKmRingRecord): Integer;
{ Далі всі пошуки йдуть від індексу цього покоління. }
function KmSelectRing(var V: TKmVolume; I: QWord): Integer;

{ Індекс пакетів. }
function KmIndexLookup(var V: TKmVolume; const Key: TKmHash; out Root: TKmBlockPtr): Integer;
function KmIndexEach(var V: TKmVolume; Visit: TKmIndexVisit; VCtx: Pointer): Integer;

{ Теки. Хеш усієї теки перевіряється до того, як щось віддається. }
function KmDirFind(var V: TKmVolume; const Dir: TKmBlockPtr; Name: PByte; NameLen: Integer;
  out E: TKmDirEntry): Integer;
function KmDirEach(var V: TKmVolume; const Dir: TKmBlockPtr; Visit: TKmDirVisit;
  VCtx: Pointer): Integer;
{ Шлях з компонентів, розділених '/', від кореневої теки пакета; порожній шлях
  віддає синтетичний запис самої теки. }
function KmResolve(var V: TKmVolume; const Root: TKmBlockPtr; Path: PByte; PathLen: Integer;
  out E: TKmDirEntry): Integer;

{ Файли, символьні посилання, таблиці. Mode це біт із запису теки. }
function KmOpenFile(var V: TKmVolume; const P: TKmBlockPtr; Mode: Byte;
  out X: TKmExtent): Integer;
function KmOpenTable(var V: TKmVolume; const P: TKmBlockPtr; const Fingerprint: TKmHash;
  out T: TKmTableInfo): Integer;
{ Прочитати до Count байтів з Offset; Got = скільки віддано (усе перевірено). }
function KmExtentRead(var V: TKmVolume; const X: TKmExtent; Offset, Count: QWord;
  Buf: Pointer; out Got: QWord): Integer;

function KmErrorName(Code: Integer): PChar;

implementation

const
  RingFpText = 'komora.ring/1;gen:u64;ts:u64;index:ptr64;name:b32;rsv:b16;size=128';

type
  { Кадр обходу індексу в KmIndexEach. Раніше був локальним `type` усередині
    підпрограми: FPC це приймає, а Кісточка локальний type у підпрограмі не
    кодогенерує (ceUnsupported). Тип на рівні модуля дає той самий кадр. }
  TKmIndexFrame = record
    P: TKmBlockPtr;
    Next: Integer;
    MinKey: TKmHash;
    HaveMin: Boolean;
  end;

function KmErrorName(Code: Integer): PChar;
begin
  case Code of
    KmOk: Result := 'ok';
    KmErrIo: Result := 'io';
    KmErrNoVolume: Result := 'no-volume';
    KmErrCorrupt: Result := 'corrupt';
    KmErrHash: Result := 'hash';
    KmErrNotFound: Result := 'not-found';
    KmErrArg: Result := 'arg';
    KmErrType: Result := 'type';
    KmErrLimit: Result := 'limit';
  else
    Result := 'unknown';
  end;
end;

procedure KmRingFingerprint(out H: TKmHash);
begin
  Sha256Buf(@RingFpText[1], Length(RingFpText), H);
end;

function ZeroBytes(P: PByte; N: PtrUInt): Boolean;
var
  I: PtrUInt;
begin
  Result := True;
  I := 0;
  while I < N do
  begin
    if P[I] <> 0 then
    begin
      Result := False;
      Exit;
    end;
    Inc(I);
  end;
end;

function BytesEqual(A, B: PByte; N: PtrUInt): Boolean;
var
  I: PtrUInt;
begin
  Result := True;
  I := 0;
  while I < N do
  begin
    if A[I] <> B[I] then
    begin
      Result := False;
      Exit;
    end;
    Inc(I);
  end;
end;

procedure CopyBytes(Src, Dst: PByte; N: PtrUInt);
var
  I: PtrUInt;
begin
  I := 0;
  while I < N do
  begin
    Dst[I] := Src[I];
    Inc(I);
  end;
end;

function IsZeroPtr(const P: TKmBlockPtr): Boolean;
begin
  Result := ZeroBytes(PByte(@P), SizeOf(P));
end;

function ReadB(var V: TKmVolume; Block: QWord; var Buf: TKmBlock): Integer;
begin
  if Block >= V.DeviceBlocks then
    Exit(KmErrCorrupt);
  if not V.ReadBlock(V.Ctx, Block, @Buf[0]) then
    Exit(KmErrIo);
  Result := KmOk;
end;

function CeilBlocks(Len: QWord): QWord;
begin
  Result := (Len + (KmBlockSize - 1)) shr KmBlockShift;
end;

{ Скільки блоків займає екстент вказівника цього виду (для перевірки меж). }
function ExtentBlocks(const P: TKmBlockPtr): QWord;
begin
  case P.Kind of
    KmKindDir, KmKindIndex: Result := CeilBlocks(P.Length);
  else
    Result := 1;
  end;
end;

{ Структурна перевірка вказівника: усе живе лежить нижче NextFree. }
function PtrOk(var V: TKmVolume; const P: TKmBlockPtr; Kind: Byte): Boolean;
var
  Blocks: QWord;
begin
  Result := False;
  if (P.Kind <> Kind) or (P.Reserved <> 0) or (P.Reserved2 <> 0) then
    Exit;
  if (P.Birth < 1) or (P.Birth > V.Slot.Generation) then
    Exit;
  Blocks := ExtentBlocks(P);
  if (P.Offset < KmFirstDataBlock) or (Blocks = 0) then
    Exit;
  if (P.Offset + Blocks > V.Slot.NextFree) or (P.Offset + Blocks < P.Offset) then
    Exit;
  case Kind of
    KmKindDir:
      Result := (P.Flags = 0) and (P.Level = 0) and (P.Length >= KmDirHeaderSize) and
        (((P.Length - KmDirHeaderSize) mod KmDirEntrySize) = 0);
    KmKindIndex:
      Result := (P.Flags = 0) and (P.Level <= KmMaxIndexLevel) and
        (P.Length >= KmIndexHeaderSize) and
        (P.Length <= KmIndexHeaderSize + KmIndexCapacity * KmIndexEntrySize) and
        (((P.Length - KmIndexHeaderSize) mod KmIndexEntrySize) = 0);
    KmKindFile, KmKindSymlink:
      Result := (P.Level = 0) and ((P.Flags = KmPtrInline) or (P.Flags = KmPtrMerkle));
    KmKindTable, KmKindRings:
      Result := (P.Level = 0) and (P.Flags = KmPtrMerkle);
  end;
end;

{ ---------- відкриття ---------- }

function SlotOk(var V: TKmVolume; var S: TKmSlot; Pos: LongWord; DeviceBlocks: QWord): Boolean;
var
  H: TKmHash;
  Raw: PByte;
begin
  Result := False;
  Raw := PByte(@S);
  if not BytesEqual(@S.Magic[0], @KmSlotMagic[0], 8) then
    Exit;
  Sha256Buf(Raw, 480, H);
  if not Sha256Equal(H, S.Hash) then
    Exit;
  if (S.Version <> KmFormatVersion) or (S.BlockShift <> KmBlockShift) then
    Exit;
  if (S.Generation < 1) or ((S.Generation mod KmSlotsPerLabel) <> Pos) then
    Exit;
  if (S.TotalBlocks <> DeviceBlocks) or (S.TotalBlocks < KmMinTotalBlocks) then
    Exit;
  if (S.NextFree < KmFirstDataBlock) or (S.NextFree > S.TotalBlocks - KmTailReservedBlocks) then
    Exit;
  if not ZeroBytes(@S.Reserved[0], SizeOf(S.Reserved)) then
    Exit;
  Result := True;
end;

function KmOpen(var V: TKmVolume; ReadBlock: TKmReadBlockFn; Ctx: Pointer;
  DeviceBlocks: QWord): Integer;
var
  Lab, B, Sx: LongWord;
  Base: QWord;
  Rc: Integer;
  S: TKmSlot;
  Have: Boolean;
begin
  if (not Assigned(ReadBlock)) or (DeviceBlocks < KmMinTotalBlocks) then
    Exit(KmErrArg);
  V.ReadBlock := ReadBlock;
  V.Ctx := Ctx;
  V.DeviceBlocks := DeviceBlocks;
  V.ValidSlots := 0;
  Have := False;
  for Lab := 0 to 3 do
  begin
    case Lab of
      0: Base := 0;
      1: Base := KmLabelBlocks;
      2: Base := DeviceBlocks - 2 * KmLabelBlocks;
    else
      Base := DeviceBlocks - KmLabelBlocks;
    end;
    for B := 0 to KmLabelBlocks - 1 do
    begin
      Rc := ReadB(V, Base + B, V.Node);
      if Rc <> KmOk then
        Exit(Rc);
      for Sx := 0 to KmSlotsPerBlock - 1 do
      begin
        CopyBytes(@V.Node[Sx * KmSlotSize], @S, KmSlotSize);
        if not SlotOk(V, S, B * KmSlotsPerBlock + Sx, DeviceBlocks) then
          Continue;
        Inc(V.ValidSlots);
        if (not Have) or (S.Generation > V.Slot.Generation) then
        begin
          V.Slot := S;
          Have := True;
        end
        else if S.Generation = V.Slot.Generation then
        begin
          { два чинні слоти одного покоління мусять бути однаковими }
          if not BytesEqual(@S, @V.Slot, KmSlotSize) then
            Exit(KmErrCorrupt);
        end;
      end;
    end;
  end;
  if not Have then
    Exit(KmErrNoVolume);
  V.IndexGeneration := V.Slot.Generation;
  V.Index := V.Slot.IndexRoot;
  { корені: індекс може бути порожнім (нуль), кільця обов'язкові }
  if not IsZeroPtr(V.Index) then
    if not PtrOk(V, V.Index, KmKindIndex) then
      Exit(KmErrCorrupt);
  if not PtrOk(V, V.Slot.RingsRoot, KmKindRings) then
    Exit(KmErrCorrupt);
  Result := KmOk;
end;

{ ---------- екстенти з деревом хешів ---------- }

{ Геометрія збережених рівнів: N[k] записів на рівні k, L рівнів. }
function TreeGeometry(DataBlocks: QWord; var N: array of QWord; out L: LongWord): Boolean;
var
  Cur: QWord;
begin
  L := 0;
  Result := True;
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

{ Перевірити геометрію екстента й межі. }
function ExtentGeometryOk(var V: TKmVolume; const X: TKmExtent): Boolean;
var
  N: array[0..KmMaxTreeLevels - 1] of QWord;
  L, K: LongWord;
  Total: QWord;
begin
  Result := False;
  if X.DataBlocks <> CeilBlocks(X.Size) then
    Exit;
  if not TreeGeometry(X.DataBlocks, N, L) then
    Exit;
  if L <> X.TreeLevels then
    Exit;
  if X.DataBlocks = 0 then
  begin
    Result := (X.DataBlock = 0) and (X.TreeBlock = 0);
    Exit;
  end;
  if (X.DataBlock < KmFirstDataBlock) or (X.DataBlock + X.DataBlocks > V.Slot.NextFree) or
    (X.DataBlock + X.DataBlocks < X.DataBlock) then
    Exit;
  if L = 0 then
  begin
    Result := X.TreeBlock = 0;
    Exit;
  end;
  Total := 0;
  for K := 0 to L - 1 do
    Total := Total + (N[K] + (KmHashFanout - 1)) div KmHashFanout;
  Result := (X.TreeBlock >= KmFirstDataBlock) and (X.TreeBlock + Total >= X.TreeBlock) and
    (X.TreeBlock + Total <= V.Slot.NextFree);
end;

{ Хеш листка блока Index, перевірений угору до кореня. }
function ExtentLeaf(var V: TKmVolume; const X: TKmExtent; Index: QWord;
  out Leaf: TKmHash): Integer;
var
  N: array[0..KmMaxTreeLevels - 1] of QWord;
  Start: array[0..KmMaxTreeLevels - 1] of QWord;
  L, K: LongWord;
  E, Cnt: QWord;
  Expected, Got: TKmHash;
  Rc: Integer;
begin
  if not TreeGeometry(X.DataBlocks, N, L) then
    Exit(KmErrCorrupt);
  if L = 0 then
  begin
    Leaf := X.Root;
    Exit(KmOk);
  end;
  Start[0] := X.TreeBlock;
  for K := 1 to L - 1 do
    Start[K] := Start[K - 1] + (N[K - 1] + (KmHashFanout - 1)) div KmHashFanout;
  { верхній рівень: один блок, його хеш це корінь }
  Rc := ReadB(V, Start[L - 1], V.Tree);
  if Rc <> KmOk then
    Exit(Rc);
  Sha256Buf(@V.Tree[0], N[L - 1] * KmHashSize, Got);
  if not Sha256Equal(Got, X.Root) then
    Exit(KmErrHash);
  K := L - 1;
  E := Index shr (7 * K);
  CopyBytes(@V.Tree[(E and (KmHashFanout - 1)) * KmHashSize], @Expected[0], KmHashSize);
  while K > 0 do
  begin
    { Expected = хеш блока рівня K-1 з номером E }
    Rc := ReadB(V, Start[K - 1] + E, V.Tree);
    if Rc <> KmOk then
      Exit(Rc);
    Cnt := N[K - 1] - E * KmHashFanout;
    if Cnt > KmHashFanout then
      Cnt := KmHashFanout;
    Sha256Buf(@V.Tree[0], Cnt * KmHashSize, Got);
    if not Sha256Equal(Got, Expected) then
      Exit(KmErrHash);
    Dec(K);
    E := Index shr (7 * K);
    CopyBytes(@V.Tree[(E and (KmHashFanout - 1)) * KmHashSize], @Expected[0], KmHashSize);
  end;
  Leaf := Expected;
  Result := KmOk;
end;

function KmExtentRead(var V: TKmVolume; const X: TKmExtent; Offset, Count: QWord;
  Buf: Pointer; out Got: QWord): Integer;
var
  Out_: PByte;
  Pos, Take, InBlock, Bi: QWord;
  Leaf, H: TKmHash;
  Rc: Integer;
begin
  Got := 0;
  Out_ := PByte(Buf);
  if Offset >= X.Size then
    Exit(KmOk);
  if Count > X.Size - Offset then
    Count := X.Size - Offset;
  if Count = 0 then
    Exit(KmOk);
  if X.IsInline then
  begin
    Rc := ReadB(V, X.HeaderBlock, V.Data);
    if Rc <> KmOk then
      Exit(Rc);
    Sha256Buf(@V.Data[KmFileHeaderSize], X.Size, H);
    if not Sha256Equal(H, X.Root) then
      Exit(KmErrHash);
    CopyBytes(@V.Data[KmFileHeaderSize + Offset], Out_, Count);
    Got := Count;
    Exit(KmOk);
  end;
  Pos := Offset;
  while Count > 0 do
  begin
    Bi := Pos shr KmBlockShift;
    InBlock := Pos and (KmBlockSize - 1);
    Rc := ExtentLeaf(V, X, Bi, Leaf);
    if Rc <> KmOk then
      Exit(Rc);
    Rc := ReadB(V, X.DataBlock + Bi, V.Data);
    if Rc <> KmOk then
      Exit(Rc);
    Sha256Buf(@V.Data[0], KmBlockSize, H);
    if not Sha256Equal(H, Leaf) then
      Exit(KmErrHash);
    Take := KmBlockSize - InBlock;
    if Take > Count then
      Take := Count;
    CopyBytes(@V.Data[InBlock], Out_ + Got, Take);
    Got := Got + Take;
    Pos := Pos + Take;
    Count := Count - Take;
  end;
  Result := KmOk;
end;

function KmOpenFile(var V: TKmVolume; const P: TKmBlockPtr; Mode: Byte;
  out X: TKmExtent): Integer;
var
  H: TKmFileHeader;
  Rc: Integer;
begin
  if (P.Kind <> KmKindFile) and (P.Kind <> KmKindSymlink) then
    Exit(KmErrType);
  if not PtrOk(V, P, P.Kind) then
    Exit(KmErrCorrupt);
  if Mode > KmModeExec then
    Exit(KmErrArg);
  if (P.Kind = KmKindSymlink) and ((Mode <> 0) or (P.Flags <> KmPtrInline)) then
    Exit(KmErrCorrupt);
  Rc := ReadB(V, P.Offset, V.Data);
  if Rc <> KmOk then
    Exit(Rc);
  CopyBytes(@V.Data[0], @H, SizeOf(H));
  if not BytesEqual(@H.Magic[0], @KmFileMagic[0], 8) then
    Exit(KmErrCorrupt);
  if (H.Size <> P.Length) or (H.Mode <> Mode) or (H.Flags <> P.Flags) then
    Exit(KmErrCorrupt);
  if (not ZeroBytes(@H.Reserved[0], SizeOf(H.Reserved))) or (H.Reserved2 <> 0) or
    (not ZeroBytes(@H.Padding[0], SizeOf(H.Padding))) then
    Exit(KmErrCorrupt);
  X.Size := H.Size;
  X.Root := P.Hash;
  X.HeaderBlock := P.Offset;
  X.IsInline := P.Flags = KmPtrInline;
  if X.IsInline then
  begin
    if (H.Size > KmMaxInlineBytes) or (H.DataBlock <> 0) or (H.DataBlocks <> 0) or
      (H.TreeBlock <> 0) or (H.TreeLevels <> 0) then
      Exit(KmErrCorrupt);
    X.DataBlock := 0; X.DataBlocks := 0; X.TreeBlock := 0; X.TreeLevels := 0;
    Exit(KmOk);
  end;
  if H.Size <= KmMaxInlineBytes then
    Exit(KmErrCorrupt);  { малий файл мусить бути вбудованим }
  X.DataBlock := H.DataBlock;
  X.DataBlocks := H.DataBlocks;
  X.TreeBlock := H.TreeBlock;
  X.TreeLevels := H.TreeLevels;
  if not ExtentGeometryOk(V, X) then
    Exit(KmErrCorrupt);
  Result := KmOk;
end;

function KmOpenTable(var V: TKmVolume; const P: TKmBlockPtr; const Fingerprint: TKmHash;
  out T: TKmTableInfo): Integer;
var
  H: TKmTableHeader;
  Rc: Integer;
  Empty: TKmHash;
begin
  if (P.Kind <> KmKindTable) and (P.Kind <> KmKindRings) then
    Exit(KmErrType);
  if not PtrOk(V, P, P.Kind) then
    Exit(KmErrCorrupt);
  Rc := ReadB(V, P.Offset, V.Data);
  if Rc <> KmOk then
    Exit(Rc);
  CopyBytes(@V.Data[0], @H, SizeOf(H));
  if not BytesEqual(@H.Magic[0], @KmTableMagic[0], 8) then
    Exit(KmErrCorrupt);
  if (H.Reserved <> 0) or (not ZeroBytes(@H.Padding[0], SizeOf(H.Padding))) then
    Exit(KmErrCorrupt);
  if not Sha256Equal(H.TypeFingerprint, Fingerprint) then
    Exit(KmErrType);
  if (H.RecordSize < 1) or (H.RecordSize > KmBlockSize) or (H.RecordCount > (QWord(1) shl 40)) then
    Exit(KmErrCorrupt);
  if H.RecordCount * H.RecordSize <> P.Length then
    Exit(KmErrCorrupt);
  T.RecordSize := H.RecordSize;
  T.RecordCount := H.RecordCount;
  T.Extent.Size := P.Length;
  T.Extent.IsInline := False;
  T.Extent.Root := P.Hash;
  T.Extent.HeaderBlock := P.Offset;
  T.Extent.DataBlock := H.DataBlock;
  T.Extent.DataBlocks := H.DataBlocks;
  T.Extent.TreeBlock := H.TreeBlock;
  T.Extent.TreeLevels := H.TreeLevels;
  if not ExtentGeometryOk(V, T.Extent) then
    Exit(KmErrCorrupt);
  if H.DataBlocks = 0 then
  begin
    Sha256Buf(nil, 0, Empty);
    if not Sha256Equal(Empty, P.Hash) then
      Exit(KmErrHash);
  end;
  Result := KmOk;
end;

{ ---------- кільця ---------- }

function OpenRings(var V: TKmVolume; out T: TKmTableInfo): Integer;
var
  Fp: TKmHash;
begin
  KmRingFingerprint(Fp);
  Result := KmOpenTable(V, V.Slot.RingsRoot, Fp, T);
  if Result <> KmOk then
    Exit;
  if T.RecordSize <> KmRingRecordSize then
    Result := KmErrCorrupt;
end;

function ReadRing(var V: TKmVolume; const T: TKmTableInfo; I: QWord;
  out R: TKmRingRecord): Integer;
var
  Got: QWord;
  Rc, K: Integer;
begin
  if I >= T.RecordCount then
    Exit(KmErrNotFound);
  Rc := KmExtentRead(V, T.Extent, I * KmRingRecordSize, KmRingRecordSize, @R, Got);
  if Rc <> KmOk then
    Exit(Rc);
  if Got <> KmRingRecordSize then
    Exit(KmErrCorrupt);
  if (R.Generation < 1) or (R.Generation > V.Slot.Generation) then
    Exit(KmErrCorrupt);
  if not ZeroBytes(@R.Reserved[0], SizeOf(R.Reserved)) then
    Exit(KmErrCorrupt);
  { ім'я: байти до першого нуля, далі лише нулі }
  K := 0;
  while (K < 32) and (R.Name[K] <> 0) do
    Inc(K);
  if not ZeroBytes(@R.Name[K], 32 - K) then
    Exit(KmErrCorrupt);
  if not IsZeroPtr(R.IndexRoot) then
    if not PtrOk(V, R.IndexRoot, KmKindIndex) then
      Exit(KmErrCorrupt);
  Result := KmOk;
end;

function KmRingCount(var V: TKmVolume; out Count: QWord): Integer;
var
  T: TKmTableInfo;
  R: TKmRingRecord;
  Rc: Integer;
begin
  Count := 0;
  Rc := OpenRings(V, T);
  if Rc <> KmOk then
    Exit(Rc);
  if T.RecordCount = 0 then
    Exit(KmErrCorrupt);
  { останній запис мусить описувати чинне покоління }
  Rc := ReadRing(V, T, T.RecordCount - 1, R);
  if Rc <> KmOk then
    Exit(Rc);
  if (R.Generation <> V.Slot.Generation) or
    (not BytesEqual(@R.IndexRoot, @V.Slot.IndexRoot, SizeOf(R.IndexRoot))) then
    Exit(KmErrCorrupt);
  Count := T.RecordCount;
  Result := KmOk;
end;

function KmRingGet(var V: TKmVolume; I: QWord; out R: TKmRingRecord): Integer;
var
  T: TKmTableInfo;
  Rc: Integer;
  Prev: TKmRingRecord;
begin
  Rc := OpenRings(V, T);
  if Rc <> KmOk then
    Exit(Rc);
  Rc := ReadRing(V, T, I, R);
  if Rc <> KmOk then
    Exit(Rc);
  if I > 0 then
  begin
    Rc := ReadRing(V, T, I - 1, Prev);
    if Rc <> KmOk then
      Exit(Rc);
    if Prev.Generation >= R.Generation then
      Exit(KmErrCorrupt);
  end;
  Result := KmOk;
end;

function KmSelectRing(var V: TKmVolume; I: QWord): Integer;
var
  R: TKmRingRecord;
  Rc: Integer;
begin
  Rc := KmRingGet(V, I, R);
  if Rc <> KmOk then
    Exit(Rc);
  V.Index := R.IndexRoot;
  V.IndexGeneration := R.Generation;
  Result := KmOk;
end;

{ ---------- індекс пакетів ---------- }

{ Прочитати й перевірити вузол індексу в V.Node. }
function LoadIndexNode(var V: TKmVolume; const P: TKmBlockPtr; out Count: Integer): Integer;
var
  Rc, I: Integer;
  H: TKmHash;
  Hd: ^TKmIndexHeader;
  Prev, Cur: ^TKmIndexEntry;
begin
  Count := 0;
  if not PtrOk(V, P, KmKindIndex) then
    Exit(KmErrCorrupt);
  Rc := ReadB(V, P.Offset, V.Node);
  if Rc <> KmOk then
    Exit(Rc);
  Sha256Buf(@V.Node[0], P.Length, H);
  if not Sha256Equal(H, P.Hash) then
    Exit(KmErrHash);
  Hd := @V.Node[0];
  if not BytesEqual(@Hd^.Magic[0], @KmIndexMagic[0], 8) then
    Exit(KmErrCorrupt);
  if (Hd^.Level <> P.Level) or (Hd^.Reserved <> 0) or (Hd^.Reserved2 <> 0) or
    (not ZeroBytes(@Hd^.Padding[0], SizeOf(Hd^.Padding))) then
    Exit(KmErrCorrupt);
  if (Hd^.Count < 1) or (Hd^.Count > KmIndexCapacity) or
    (P.Length <> KmIndexHeaderSize + Hd^.Count * KmIndexEntrySize) then
    Exit(KmErrCorrupt);
  Count := Hd^.Count;
  { ключі суворо зростають; вказівники відповідного виду й висоти }
  for I := 0 to Count - 1 do
  begin
    Cur := @V.Node[KmIndexHeaderSize + I * KmIndexEntrySize];
    if I > 0 then
    begin
      Prev := @V.Node[KmIndexHeaderSize + (I - 1) * KmIndexEntrySize];
      if CompareByte(Prev^.Key[0], Cur^.Key[0], KmHashSize) >= 0 then
        Exit(KmErrCorrupt);
    end;
    if P.Level = 0 then
    begin
      if not PtrOk(V, Cur^.Ptr, KmKindDir) then
        Exit(KmErrCorrupt);
    end
    else
    begin
      if (not PtrOk(V, Cur^.Ptr, KmKindIndex)) or (Cur^.Ptr.Level <> P.Level - 1) then
        Exit(KmErrCorrupt);
    end;
  end;
  Result := KmOk;
end;

function KmIndexLookup(var V: TKmVolume; const Key: TKmHash; out Root: TKmBlockPtr): Integer;
var
  Cur: TKmBlockPtr;
  MinKey: TKmHash;
  HaveMin: Boolean;
  Count, I, Pick: Integer;
  Rc: Integer;
  E: ^TKmIndexEntry;
  Depth: Integer;
begin
  FillChar(Root, SizeOf(Root), 0);
  FillChar(MinKey, SizeOf(MinKey), 0);
  if IsZeroPtr(V.Index) then
    Exit(KmErrNotFound);
  Cur := V.Index;
  HaveMin := False;
  for Depth := 0 to KmMaxIndexLevel + 1 do
  begin
    Rc := LoadIndexNode(V, Cur, Count);
    if Rc <> KmOk then
      Exit(Rc);
    if HaveMin then
    begin
      E := @V.Node[KmIndexHeaderSize];
      if CompareByte(E^.Key[0], MinKey[0], KmHashSize) <> 0 then
        Exit(KmErrCorrupt);
    end;
    if Cur.Level = 0 then
    begin
      for I := 0 to Count - 1 do
      begin
        E := @V.Node[KmIndexHeaderSize + I * KmIndexEntrySize];
        if CompareByte(E^.Key[0], Key[0], KmHashSize) = 0 then
        begin
          Root := E^.Ptr;
          Exit(KmOk);
        end;
      end;
      Exit(KmErrNotFound);
    end;
    Pick := -1;
    for I := 0 to Count - 1 do
    begin
      E := @V.Node[KmIndexHeaderSize + I * KmIndexEntrySize];
      if CompareByte(E^.Key[0], Key[0], KmHashSize) <= 0 then
        Pick := I;
    end;
    if Pick < 0 then
      Exit(KmErrNotFound);
    E := @V.Node[KmIndexHeaderSize + Pick * KmIndexEntrySize];
    MinKey := E^.Key;
    HaveMin := True;
    Cur := E^.Ptr;
  end;
  Result := KmErrCorrupt;
end;

function KmIndexEach(var V: TKmVolume; Visit: TKmIndexVisit; VCtx: Pointer): Integer;
var
  St: array[0..KmMaxIndexLevel] of TKmIndexFrame;
  Top, Count, I: Integer;
  Rc: Integer;
  E: ^TKmIndexEntry;
  LastKey: TKmHash;
  HaveLast: Boolean;
  Child: TKmBlockPtr;
  ChildKey: TKmHash;
begin
  if IsZeroPtr(V.Index) then
    Exit(KmOk);
  HaveLast := False;
  FillChar(LastKey, SizeOf(LastKey), 0);
  Top := 0;
  St[0].P := V.Index;
  St[0].Next := 0;
  St[0].HaveMin := False;
  while Top >= 0 do
  begin
    Rc := LoadIndexNode(V, St[Top].P, Count);
    if Rc <> KmOk then
      Exit(Rc);
    if St[Top].HaveMin then
    begin
      E := @V.Node[KmIndexHeaderSize];
      if CompareByte(E^.Key[0], St[Top].MinKey[0], KmHashSize) <> 0 then
        Exit(KmErrCorrupt);
    end;
    if St[Top].P.Level = 0 then
    begin
      for I := 0 to Count - 1 do
      begin
        E := @V.Node[KmIndexHeaderSize + I * KmIndexEntrySize];
        if HaveLast and (CompareByte(LastKey[0], E^.Key[0], KmHashSize) >= 0) then
          Exit(KmErrCorrupt);
        LastKey := E^.Key;
        HaveLast := True;
        if Assigned(Visit) then
          if not Visit(VCtx, E^.Key, E^.Ptr) then
            Exit(KmOk);
      end;
      Dec(Top);
      Continue;
    end;
    if St[Top].Next >= Count then
    begin
      Dec(Top);
      Continue;
    end;
    E := @V.Node[KmIndexHeaderSize + St[Top].Next * KmIndexEntrySize];
    Child := E^.Ptr;
    ChildKey := E^.Key;
    Inc(St[Top].Next);
    if Top >= KmMaxIndexLevel then
      Exit(KmErrCorrupt);
    Inc(Top);
    St[Top].P := Child;
    St[Top].Next := 0;
    St[Top].MinKey := ChildKey;
    St[Top].HaveMin := True;
  end;
  Result := KmOk;
end;

{ ---------- теки ---------- }

function NameCompare(A: PByte; ALen: Integer; B: PByte; BLen: Integer): Integer;
var
  I, M: Integer;
begin
  M := ALen;
  if BLen < M then
    M := BLen;
  for I := 0 to M - 1 do
    if A[I] <> B[I] then
    begin
      if A[I] < B[I] then
        Exit(-1)
      else
        Exit(1);
    end;
  if ALen < BLen then
    Result := -1
  else if ALen > BLen then
    Result := 1
  else
    Result := 0;
end;

function EntryOk(var V: TKmVolume; const E: TKmDirEntry): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (E.Kind < KmKindDir) or (E.Kind > KmKindTable) or (E.Reserved <> 0) then
    Exit;
  if (E.Mode > KmModeExec) or ((E.Kind <> KmKindFile) and (E.Mode <> 0)) then
    Exit;
  if (E.NameLen < 1) or (E.NameLen > KmMaxNameLen) then
    Exit;
  for I := 0 to E.NameLen - 1 do
    if (E.Name[I] = 0) or (E.Name[I] = Ord('/')) then
      Exit;
  if not ZeroBytes(@E.Name[E.NameLen], KmMaxNameLen + 1 - E.NameLen) then
    Exit;
  if (E.NameLen = 1) and (E.Name[0] = Ord('.')) then
    Exit;
  if (E.NameLen = 2) and (E.Name[0] = Ord('.')) and (E.Name[1] = Ord('.')) then
    Exit;
  Result := PtrOk(V, E.Child, E.Kind);
end;

{ Один прохід по теці: перевіряє все, рахує хеш. Visit викликається лише коли
  DoVisit (другий прохід, після успішного першого). }
function DirPass(var V: TKmVolume; const Dir: TKmBlockPtr; Name: PByte; NameLen: Integer;
  var Found: TKmDirEntry; var IsFound: Boolean; DoVisit: Boolean; Visit: TKmDirVisit;
  VCtx: Pointer): Integer;
var
  Ctx: TSha256Ctx;
  H: TKmHash;
  Blocks, Bi, Off, Left, InBlock, Count, Idx: QWord;
  Take: QWord;
  Rc: Integer;
  E: TKmDirEntry;
  Prev: TKmDirEntry;
  HavePrev: Boolean;
  Hd: TKmDirHeader;
  Pos: QWord;
begin
  Sha256Init(Ctx);
  Blocks := CeilBlocks(Dir.Length);
  Count := (Dir.Length - KmDirHeaderSize) div KmDirEntrySize;
  HavePrev := False;
  Idx := 0;
  Left := Dir.Length;
  for Bi := 0 to Blocks - 1 do
  begin
    Rc := ReadB(V, Dir.Offset + Bi, V.Node);
    if Rc <> KmOk then
      Exit(Rc);
    Take := Left;
    if Take > KmBlockSize then
      Take := KmBlockSize;
    Sha256Update(Ctx, @V.Node[0], Take);
    Left := Left - Take;
    Off := 0;
    if Bi = 0 then
    begin
      CopyBytes(@V.Node[0], @Hd, SizeOf(Hd));
      if (not BytesEqual(@Hd.Magic[0], @KmDirMagic[0], 8)) or (Hd.Count <> Count) or
        (Hd.Reserved <> 0) or (not ZeroBytes(@Hd.Padding[0], SizeOf(Hd.Padding))) then
        Exit(KmErrCorrupt);
      Off := KmDirHeaderSize;
    end;
    while Off + KmDirEntrySize <= Take do
    begin
      InBlock := Off;
      CopyBytes(@V.Node[InBlock], @E, KmDirEntrySize);
      Off := Off + KmDirEntrySize;
      if not EntryOk(V, E) then
        Exit(KmErrCorrupt);
      if HavePrev then
        if NameCompare(@Prev.Name[0], Prev.NameLen, @E.Name[0], E.NameLen) >= 0 then
          Exit(KmErrCorrupt);
      Prev := E;
      HavePrev := True;
      Inc(Idx);
      if (Name <> nil) and (not IsFound) then
        if NameCompare(Name, NameLen, @E.Name[0], E.NameLen) = 0 then
        begin
          Found := E;
          IsFound := True;
        end;
      if DoVisit and Assigned(Visit) then
        if not Visit(VCtx, E) then
        begin
          { відвідувач зупинив обхід: решту не перевіряємо, хеш уже підтверджено }
          Exit(KmOk);
        end;
    end;
  end;
  if Idx <> Count then
    Exit(KmErrCorrupt);
  Sha256Final(Ctx, H);
  if not Sha256Equal(H, Dir.Hash) then
    Exit(KmErrHash);
  Pos := 0;
  Result := KmOk;
end;

function KmDirFind(var V: TKmVolume; const Dir: TKmBlockPtr; Name: PByte; NameLen: Integer;
  out E: TKmDirEntry): Integer;
var
  IsFound: Boolean;
  Tmp: TKmDirEntry;
begin
  FillChar(E, SizeOf(E), 0);
  if (Name = nil) or (NameLen < 1) or (NameLen > KmMaxNameLen) then
    Exit(KmErrArg);
  if not PtrOk(V, Dir, KmKindDir) then
    Exit(KmErrCorrupt);
  IsFound := False;
  FillChar(Tmp, SizeOf(Tmp), 0);
  Result := DirPass(V, Dir, Name, NameLen, Tmp, IsFound, False, nil, nil);
  if Result <> KmOk then
    Exit;
  if not IsFound then
    Exit(KmErrNotFound);
  E := Tmp;
end;

function KmDirEach(var V: TKmVolume; const Dir: TKmBlockPtr; Visit: TKmDirVisit;
  VCtx: Pointer): Integer;
var
  IsFound: Boolean;
  Tmp: TKmDirEntry;
begin
  if not PtrOk(V, Dir, KmKindDir) then
    Exit(KmErrCorrupt);
  IsFound := False;
  Result := DirPass(V, Dir, nil, 0, Tmp, IsFound, False, nil, nil);
  if Result <> KmOk then
    Exit;
  { другий прохід: перевіряє знову й віддає записи }
  Result := DirPass(V, Dir, nil, 0, Tmp, IsFound, True, Visit, VCtx);
end;

function KmResolve(var V: TKmVolume; const Root: TKmBlockPtr; Path: PByte; PathLen: Integer;
  out E: TKmDirEntry): Integer;
var
  Cur: TKmBlockPtr;
  Start, Stop, Depth: Integer;
  Rc: Integer;
begin
  FillChar(E, SizeOf(E), 0);
  if (Root.Kind <> KmKindDir) or (PathLen < 0) or ((PathLen > 0) and (Path = nil)) then
    Exit(KmErrArg);
  { глибина перевіряється наперед, до будь-якого читання }
  Depth := 0;
  for Start := 0 to PathLen - 1 do
    if Path[Start] = Ord('/') then
      Inc(Depth);
  if (PathLen > 0) and (Depth + 1 > KmMaxPathDepth) then
    Exit(KmErrLimit);
  E.Child := Root;
  E.Kind := KmKindDir;
  Cur := Root;
  Start := 0;
  Depth := 0;
  while Start < PathLen do
  begin
    Stop := Start;
    while (Stop < PathLen) and (Path[Stop] <> Ord('/')) do
      Inc(Stop);
    if Stop = Start then
      Exit(KmErrArg);  { порожній компонент }
    Inc(Depth);
    if Depth > KmMaxPathDepth then
      Exit(KmErrLimit);
    if E.Kind <> KmKindDir then
      Exit(KmErrNotFound);
    Rc := KmDirFind(V, Cur, Path + Start, Stop - Start, E);
    if Rc <> KmOk then
      Exit(Rc);
    Cur := E.Child;
    Start := Stop + 1;
  end;
  Result := KmOk;
end;

end.
