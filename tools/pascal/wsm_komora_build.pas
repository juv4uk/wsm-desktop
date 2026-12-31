{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_komora_build: хостовий збирач образу "Комори" для тестів (ADR 0044, P1).

  Це тестова фікстура, а не інсталятор: збирає образ у пам'яті з описаного дерева
  пакетів, пише покоління (індекс, кільця, слот у чотири мітки). Повноцінний записувач
  на диск і транзакція ядра це P2/P4. Збирач навмисно кодує формат окремо від читача
  (свій код розкладки й дерева хешів), щоб розбіжність у розумінні ловили тести.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_komora_build;

interface

uses
  SysUtils, wsm_sha256, wsm_komora_types, wsm_komora_read;

type
  PKbNode = ^TKbNode;
  TKbNode = object
    Kind: Byte;
    Name: RawByteString;
    Exec: Boolean;
    Content: RawByteString;
    Kids: array of PKbNode;
    procedure Init(AKind: Byte; const AName: RawByteString);
    procedure Done;
    function AddDir(const AName: RawByteString): PKbNode;
    function AddFile(const AName, AContent: RawByteString; AExec: Boolean): PKbNode;
    function AddSymlink(const AName, ATarget: RawByteString): PKbNode;
  end;

  PKomoraBuilder = ^TKomoraBuilder;
  TKomoraBuilder = object
  private
    FKeys: array of TKmHash;
    FRoots: array of PKbNode;
    FPtrs: array of TKmBlockPtr;
    FRings: array of TKmRingRecord;
    FGen: QWord;
    function Alloc(Blocks: QWord): QWord;
    function WriteObject(const Data: RawByteString; Kind: Byte): TKmBlockPtr;
    function WriteNode(N: PKbNode; Gen: QWord; var Mode: Byte): TKmBlockPtr;
    procedure WriteMerkle(const Data: RawByteString; var DataBlock, DataBlocks,
      TreeBlock: QWord; var Levels: LongWord; var Root: TKmHash);
    function WriteIndex(Gen: QWord): TKmBlockPtr;
    function WriteRings(Gen: QWord): TKmBlockPtr;
  public
    Image: array of Byte;
    Total: QWord;
    NextFree: QWord;
    IndexFanout: LongInt;     { записів у вузлі індексу, 2..42 }
    LabelMask: LongInt;       { які мітки пишемо: біти 0..3 }
    Seed: AnsiString;
    { Навмисні порушення формату, щоб перевіряти відхилення читачем (лише для тестів):
      1 теки без сортування; 2 індекс за спаданням ключів; 4 кільця без запису поточного
      покоління (з 2-го коміту); 5 дубль запису кілець; 6 Birth вказівників на 1 більший. }
    Evil: LongInt;
    procedure Init(ATotalBlocks: QWord);
    procedure AddPackage(const Key: TKmHash; Root: PKbNode);
    { Записати нове покоління з усіма пакетами, доданими досі. }
    procedure Commit(const RingName: AnsiString);
    property Generation: QWord read FGen;
  end;

{ Новий вузол дерева й звільнення піддерева. }
function KbNodeNew(AKind: Byte; const AName: RawByteString): PKbNode;
procedure KbNodeFree(N: PKbNode);

{ Ключ пакета з числа (для тестів). }
function KbKey(N: LongInt): TKmHash;
{ Еталонний перелік дерева: рядок на вузол "шлях тип режим розмір sha256". }
function KbListing(Root: PKbNode; const Prefix: RawByteString): RawByteString;
{ Дописати байти без перекодування (див. AppendBytes у реалізації). }
procedure AppendBytes(var S: RawByteString; const B: RawByteString);
function KbHex(const H: TKmHash): string;

implementation

procedure AppendBytes(var S: RawByteString; const B: RawByteString);
var
  OldLen, PartLen: SizeInt;
begin
  PartLen := Length(B);
  if PartLen = 0 then Exit;
  OldLen := Length(S);
  SetLength(S, OldLen + PartLen);
  Move(B[1], S[OldLen + 1], PartLen);
end;

procedure TKbNode.Init(AKind: Byte; const AName: RawByteString);
begin
  Kind := AKind;
  Name := AName;
  Exec := False;
  Content := '';
  SetLength(Kids, 0);
end;

procedure TKbNode.Done;
var
  I: LongInt;
begin
  for I := 0 to High(Kids) do
    KbNodeFree(Kids[I]);
  SetLength(Kids, 0);
end;

function KbNodeNew(AKind: Byte; const AName: RawByteString): PKbNode;
begin
  New(KbNodeNew);
  KbNodeNew^.Init(AKind, AName);
end;

procedure KbNodeFree(N: PKbNode);
begin
  if N = nil then
    Exit;
  N^.Done;
  Dispose(N);
end;

function TKbNode.AddDir(const AName: RawByteString): PKbNode;
begin
  AddDir := KbNodeNew(KmKindDir, AName);
  SetLength(Kids, Length(Kids) + 1);
  Kids[High(Kids)] := AddDir;
end;

function TKbNode.AddFile(const AName, AContent: RawByteString; AExec: Boolean): PKbNode;
begin
  AddFile := KbNodeNew(KmKindFile, AName);
  AddFile^.Content := AContent;
  AddFile^.Exec := AExec;
  SetLength(Kids, Length(Kids) + 1);
  Kids[High(Kids)] := AddFile;
end;

function TKbNode.AddSymlink(const AName, ATarget: RawByteString): PKbNode;
begin
  AddSymlink := KbNodeNew(KmKindSymlink, AName);
  AddSymlink^.Content := ATarget;
  SetLength(Kids, Length(Kids) + 1);
  Kids[High(Kids)] := AddSymlink;
end;

function KbKey(N: LongInt): TKmHash;
var
  S: AnsiString;
begin
  S := 'komora-test-key-' + IntToStr(N);
  Sha256Buf(@S[1], Length(S), KbKey);
end;

function KbHex(const H: TKmHash): string;
var
  I: LongInt;
begin
  KbHex := '';
  for I := 0 to 31 do
    KbHex := KbHex + LowerCase(IntToHex(H[I], 2));
end;

function ByteLess(const A, B: RawByteString): Boolean;
var
  I, M: LongInt;
begin
  M := Length(A);
  if Length(B) < M then M := Length(B);
  for I := 1 to M do
    if A[I] <> B[I] then
      Exit(Byte(A[I]) < Byte(B[I]));
  ByteLess := Length(A) < Length(B);
end;

function KbListing(Root: PKbNode; const Prefix: RawByteString): RawByteString;
type
  TArr = array of PKbNode;
var
  Order: TArr;
  I, J: LongInt;
  T: PKbNode;
  H: TKmHash;
  KindName: RawByteString;
  ChildPrefix: RawByteString;
begin
  SetLength(KbListing, 0);
  SetLength(Order, Length(Root^.Kids));
  for I := 0 to High(Order) do
    Order[I] := Root^.Kids[I];
  for I := 1 to High(Order) do
  begin
    T := Order[I];
    J := I - 1;
    while (J >= 0) and ByteLess(T^.Name, Order[J]^.Name) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := T;
  end;
  for I := 0 to High(Order) do
  begin
    T := Order[I];
    case T^.Kind of
      KmKindDir: KindName := 'dir';
      KmKindFile: KindName := 'file';
    else
      KindName := 'link';
    end;
    if T^.Kind = KmKindDir then
    begin
      AppendBytes(KbListing, Prefix);
      AppendBytes(KbListing, T^.Name);
      AppendBytes(KbListing, ' dir 0 0 -'#10);
      ChildPrefix := Prefix;
      AppendBytes(ChildPrefix, T^.Name);
      AppendBytes(ChildPrefix, '/');
      AppendBytes(KbListing, KbListing(T, ChildPrefix));
    end
    else
    begin
      if Length(T^.Content) > 0 then
        Sha256Buf(@T^.Content[1], Length(T^.Content), H)
      else
        Sha256Buf(nil, 0, H);
      AppendBytes(KbListing, Prefix);
      AppendBytes(KbListing, T^.Name);
      AppendBytes(KbListing, ' ');
      AppendBytes(KbListing, KindName);
      AppendBytes(KbListing, ' ');
      AppendBytes(KbListing, IntToStr(Ord(T^.Exec)));
      AppendBytes(KbListing, ' ');
      AppendBytes(KbListing, IntToStr(Length(T^.Content)));
      AppendBytes(KbListing, ' ');
      AppendBytes(KbListing, KbHex(H));
      AppendBytes(KbListing, #10);
    end;
  end;
end;

{ ---------- збирач ---------- }

procedure TKomoraBuilder.Init(ATotalBlocks: QWord);
begin
  Total := ATotalBlocks;
  SetLength(Image, Total * KmBlockSize);
  FillChar(Image[0], Length(Image), 0);
  NextFree := KmFirstDataBlock;
  IndexFanout := KmIndexCapacity;
  LabelMask := 15;
  Seed := 'komora-test';
  FGen := 0;
  Evil := 0;
  SetLength(FKeys, 0);
  SetLength(FRoots, 0);
  SetLength(FPtrs, 0);
  SetLength(FRings, 0);
end;

function TKomoraBuilder.Alloc(Blocks: QWord): QWord;
begin
  Alloc := NextFree;
  NextFree := NextFree + Blocks;
  if NextFree > Total - KmTailReservedBlocks then
  begin
    WriteLn(StdErr, 'komora: образ заповнений');
    Halt(1);
  end;
end;

function TKomoraBuilder.WriteObject(const Data: RawByteString; Kind: Byte): TKmBlockPtr;
var
  Blocks: QWord;
  At: QWord;
begin
  FillChar(WriteObject, SizeOf(WriteObject), 0);
  Blocks := (Length(Data) + KmBlockSize - 1) div KmBlockSize;
  At := Alloc(Blocks);
  Move(Data[1], Image[At * KmBlockSize], Length(Data));
  WriteObject.Offset := At;
  WriteObject.Length := Length(Data);
  WriteObject.Kind := Kind;
  Sha256Buf(@Data[1], Length(Data), WriteObject.Hash);
end;

procedure TKomoraBuilder.WriteMerkle(const Data: RawByteString; var DataBlock, DataBlocks,
  TreeBlock: QWord; var Levels: LongWord; var Root: TKmHash);
var
  Cur: array of TKmHash;
  Next: array of TKmHash;
  Lvl: array of array of TKmHash;
  I, J, Cnt: LongInt;
  TotalTree: QWord;
  At: QWord;
begin
  DataBlocks := (Length(Data) + KmBlockSize - 1) div KmBlockSize;
  Levels := 0;
  TreeBlock := 0;
  DataBlock := 0;
  if DataBlocks = 0 then
  begin
    Sha256Buf(nil, 0, Root);
    Exit;
  end;
  DataBlock := Alloc(DataBlocks);
  Move(Data[1], Image[DataBlock * KmBlockSize], Length(Data));
  SetLength(Cur, DataBlocks);
  for I := 0 to DataBlocks - 1 do
    Sha256Buf(@Image[(DataBlock + I) * KmBlockSize], KmBlockSize, Cur[I]);
  if DataBlocks = 1 then
  begin
    Root := Cur[0];
    Exit;
  end;
  SetLength(Lvl, 0);
  while True do
  begin
    SetLength(Lvl, Length(Lvl) + 1);
    Lvl[High(Lvl)] := Cur;
    if Length(Cur) <= KmHashFanout then
      Break;
    Cnt := (Length(Cur) + KmHashFanout - 1) div KmHashFanout;
    SetLength(Next, Cnt);
    for J := 0 to Cnt - 1 do
    begin
      I := Length(Cur) - J * KmHashFanout;
      if I > KmHashFanout then I := KmHashFanout;
      Sha256Buf(@Cur[J * KmHashFanout], I * KmHashSize, Next[J]);
    end;
    Cur := Next;
    SetLength(Next, 0);
  end;
  Levels := Length(Lvl);
  TotalTree := 0;
  for I := 0 to High(Lvl) do
    TotalTree := TotalTree + (Length(Lvl[I]) + KmHashFanout - 1) div KmHashFanout;
  TreeBlock := Alloc(TotalTree);
  At := TreeBlock;
  for I := 0 to High(Lvl) do
  begin
    Move(Lvl[I][0], Image[At * KmBlockSize], Length(Lvl[I]) * KmHashSize);
    At := At + (Length(Lvl[I]) + KmHashFanout - 1) div KmHashFanout;
  end;
  Cur := Lvl[High(Lvl)];
  Sha256Buf(@Cur[0], Length(Cur) * KmHashSize, Root);
end;

function TKomoraBuilder.WriteNode(N: PKbNode; Gen: QWord; var Mode: Byte): TKmBlockPtr;
var
  Order: array of PKbNode;
  I, J: LongInt;
  T: PKbNode;
  Ent: array of TKmDirEntry;
  Mdc: Byte;
  Dir: AnsiString;
  Hd: TKmDirHeader;
  Fh: TKmFileHeader;
  Blk: AnsiString;
  At: QWord;
  Ptr: TKmBlockPtr;
  Db, Dbs, Tb: QWord;
  Lv: LongWord;
  Root: TKmHash;
begin
  Mode := 0;
  FillChar(WriteNode, SizeOf(WriteNode), 0);
  if N^.Kind = KmKindDir then
  begin
    SetLength(Order, Length(N^.Kids));
    for I := 0 to High(Order) do
      Order[I] := N^.Kids[I];
    if Evil <> 1 then
    for I := 1 to High(Order) do
    begin
      T := Order[I];
      J := I - 1;
      while (J >= 0) and ByteLess(T^.Name, Order[J]^.Name) do
      begin
        Order[J + 1] := Order[J];
        Dec(J);
      end;
      Order[J + 1] := T;
    end;
    SetLength(Ent, Length(Order));
    for I := 0 to High(Order) do
    begin
      FillChar(Ent[I], SizeOf(Ent[I]), 0);
      Ent[I].Child := WriteNode(Order[I], Gen, Mdc);
      Ent[I].Kind := Order[I]^.Kind;
      Ent[I].Mode := Mdc;
      Ent[I].NameLen := Length(Order[I]^.Name);
      Move(Order[I]^.Name[1], Ent[I].Name[0], Length(Order[I]^.Name));
    end;
    FillChar(Hd, SizeOf(Hd), 0);
    Move(KmDirMagic[0], Hd.Magic[0], 8);
    Hd.Count := Length(Ent);
    SetLength(Dir, KmDirHeaderSize + Length(Ent) * KmDirEntrySize);
    Move(Hd, Dir[1], KmDirHeaderSize);
    for I := 0 to High(Ent) do
      Move(Ent[I], Dir[1 + KmDirHeaderSize + I * KmDirEntrySize], KmDirEntrySize);
    WriteNode := WriteObject(Dir, KmKindDir);
    WriteNode.Birth := Gen;
    if Evil = 6 then WriteNode.Birth := Gen + 1;
    Exit;
  end;
  { файл або символьне посилання }
  Mode := Ord(N^.Exec);
  FillChar(Fh, SizeOf(Fh), 0);
  Move(KmFileMagic[0], Fh.Magic[0], 8);
  Fh.Size := Length(N^.Content);
  Fh.Mode := Mode;
  if Length(N^.Content) <= KmMaxInlineBytes then
  begin
    Fh.Flags := KmPtrInline;
    SetLength(Blk, KmFileHeaderSize + Length(N^.Content));
    Move(Fh, Blk[1], KmFileHeaderSize);
    if Length(N^.Content) > 0 then
      Move(N^.Content[1], Blk[1 + KmFileHeaderSize], Length(N^.Content));
    At := Alloc(1);
    Move(Blk[1], Image[At * KmBlockSize], Length(Blk));
    Ptr.Offset := At;
    FillChar(Ptr, SizeOf(Ptr), 0);
    Ptr.Offset := At;
    Ptr.Length := Length(N^.Content);
    Ptr.Kind := N^.Kind;
    Ptr.Flags := KmPtrInline;
    if Length(N^.Content) > 0 then
      Sha256Buf(@N^.Content[1], Length(N^.Content), Ptr.Hash)
    else
      Sha256Buf(nil, 0, Ptr.Hash);
    Ptr.Birth := Gen;
    WriteNode := Ptr;
    Exit;
  end;
  WriteMerkle(N^.Content, Db, Dbs, Tb, Lv, Root);
  Fh.Flags := KmPtrMerkle;
  Fh.DataBlock := Db;
  Fh.DataBlocks := Dbs;
  Fh.TreeBlock := Tb;
  Fh.TreeLevels := Lv;
  At := Alloc(1);
  Move(Fh, Image[At * KmBlockSize], KmFileHeaderSize);
  FillChar(Ptr, SizeOf(Ptr), 0);
  Ptr.Offset := At;
  Ptr.Length := Length(N^.Content);
  Ptr.Kind := N^.Kind;
  Ptr.Flags := KmPtrMerkle;
  Ptr.Hash := Root;
  Ptr.Birth := Gen;
  WriteNode := Ptr;
end;

procedure TKomoraBuilder.AddPackage(const Key: TKmHash; Root: PKbNode);
var
  P: TKmBlockPtr;
begin
  SetLength(FKeys, Length(FKeys) + 1);
  SetLength(FRoots, Length(FRoots) + 1);
  SetLength(FPtrs, Length(FPtrs) + 1);
  FKeys[High(FKeys)] := Key;
  FRoots[High(FRoots)] := Root;
  FillChar(P, SizeOf(P), 0);
  FPtrs[High(FPtrs)] := P;   { записується під час Commit }
end;

function TKomoraBuilder.WriteIndex(Gen: QWord): TKmBlockPtr;
type
  TEnt = record Key: TKmHash; Ptr: TKmBlockPtr; end;
var
  Cur, Nxt: array of TEnt;
  Order: array of LongInt;
  I, J, K, Take: LongInt;
  Hd: TKmIndexHeader;
  Blk: AnsiString;
  Ent: TKmIndexEntry;
  P: TKmBlockPtr;
  Lvl: Byte;
begin
  FillChar(WriteIndex, SizeOf(WriteIndex), 0);
  if Length(FKeys) = 0 then
    Exit;
  SetLength(Order, Length(FKeys));
  for I := 0 to High(Order) do
    Order[I] := I;
  for I := 1 to High(Order) do
  begin
    K := Order[I];
    J := I - 1;
    while (J >= 0) and ((CompareByte(FKeys[K][0], FKeys[Order[J]][0], 32) < 0) <> (Evil = 2)) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := K;
  end;
  SetLength(Cur, Length(Order));
  for I := 0 to High(Order) do
  begin
    Cur[I].Key := FKeys[Order[I]];
    Cur[I].Ptr := FPtrs[Order[I]];
  end;
  Lvl := 0;
  while True do
  begin
    SetLength(Nxt, 0);
    I := 0;
    while I < Length(Cur) do
    begin
      Take := Length(Cur) - I;
      if Take > IndexFanout then Take := IndexFanout;
      { не лишати вузол з одного запису, якщо можна розділити порівну }
      FillChar(Hd, SizeOf(Hd), 0);
      Move(KmIndexMagic[0], Hd.Magic[0], 8);
      Hd.Level := Lvl;
      Hd.Count := Take;
      SetLength(Blk, KmIndexHeaderSize + Take * KmIndexEntrySize);
      Move(Hd, Blk[1], KmIndexHeaderSize);
      for J := 0 to Take - 1 do
      begin
        Ent.Key := Cur[I + J].Key;
        Ent.Ptr := Cur[I + J].Ptr;
        Move(Ent, Blk[1 + KmIndexHeaderSize + J * KmIndexEntrySize], KmIndexEntrySize);
      end;
      P := WriteObject(Blk, KmKindIndex);
      P.Level := Lvl;
      P.Birth := Gen;
      SetLength(Nxt, Length(Nxt) + 1);
      Nxt[High(Nxt)].Key := Cur[I].Key;
      Nxt[High(Nxt)].Ptr := P;
      Inc(I, Take);
    end;
    if Length(Nxt) = 1 then
    begin
      WriteIndex := Nxt[0].Ptr;
      Exit;
    end;
    Cur := Nxt;
    Inc(Lvl);
  end;
end;

function TKomoraBuilder.WriteRings(Gen: QWord): TKmBlockPtr;
var
  Data: AnsiString;
  Db, Dbs, Tb: QWord;
  Lv: LongWord;
  Root: TKmHash;
  Th: TKmTableHeader;
  At: QWord;
  I: LongInt;
begin
  SetLength(Data, Length(FRings) * KmRingRecordSize);
  for I := 0 to High(FRings) do
    Move(FRings[I], Data[1 + I * KmRingRecordSize], KmRingRecordSize);
  WriteMerkle(Data, Db, Dbs, Tb, Lv, Root);
  FillChar(Th, SizeOf(Th), 0);
  Move(KmTableMagic[0], Th.Magic[0], 8);
  Th.RecordSize := KmRingRecordSize;
  Th.RecordCount := Length(FRings);
  KmRingFingerprint(Th.TypeFingerprint);
  Th.DataBlock := Db;
  Th.DataBlocks := Dbs;
  Th.TreeBlock := Tb;
  Th.TreeLevels := Lv;
  At := Alloc(1);
  Move(Th, Image[At * KmBlockSize], SizeOf(Th));
  FillChar(WriteRings, SizeOf(WriteRings), 0);
  WriteRings.Offset := At;
  WriteRings.Length := Length(Data);
  WriteRings.Kind := KmKindRings;
  WriteRings.Flags := KmPtrMerkle;
  WriteRings.Hash := Root;
  WriteRings.Birth := Gen;
end;

procedure TKomoraBuilder.Commit(const RingName: AnsiString);
var
  I: LongInt;
  Mode: Byte;
  Gen: QWord;
  Slot: TKmSlot;
  Idx, Rg: TKmBlockPtr;
  R: TKmRingRecord;
  Id: TKmHash;
  Pos, Lab: LongInt;
  Base: QWord;
  S: AnsiString;
begin
  Gen := FGen + 1;
  for I := 0 to High(FKeys) do
    if FPtrs[I].Kind = 0 then
      FPtrs[I] := WriteNode(FRoots[I], Gen, Mode);
  Idx := WriteIndex(Gen);
  FillChar(R, SizeOf(R), 0);
  R.Generation := Gen;
  R.IndexRoot := Idx;
  Move(RingName[1], R.Name[0], Length(RingName));
  if (Evil = 5) and (FGen >= 2) then
  begin
    SetLength(FRings, Length(FRings) + 1);
    FRings[High(FRings)] := FRings[High(FRings) - 1];
  end;
  if not ((Evil = 4) and (FGen >= 1)) then
  begin
    SetLength(FRings, Length(FRings) + 1);
    FRings[High(FRings)] := R;
  end;
  Rg := WriteRings(Gen);
  FillChar(Slot, SizeOf(Slot), 0);
  Move(KmSlotMagic[0], Slot.Magic[0], 8);
  Slot.Version := KmFormatVersion;
  Slot.BlockShift := KmBlockShift;
  Slot.Generation := Gen;
  Slot.TotalBlocks := Total;
  Slot.NextFree := NextFree;
  Slot.IndexRoot := Idx;
  Slot.RingsRoot := Rg;
  S := 'komora-volume-id/' + Seed;
  Sha256Buf(@S[1], Length(S), Id);
  Move(Id[0], Slot.VolumeId[0], 16);
  Sha256Buf(@Slot, 480, Slot.Hash);
  Pos := Gen mod KmSlotsPerLabel;
  for Lab := 0 to 3 do
  begin
    if (LabelMask and (1 shl Lab)) = 0 then
      Continue;
    case Lab of
      0: Base := 0;
      1: Base := KmLabelBlocks;
      2: Base := Total - 2 * KmLabelBlocks;
    else
      Base := Total - KmLabelBlocks;
    end;
    Move(Slot, Image[(Base + Pos div KmSlotsPerBlock) * KmBlockSize +
      (Pos mod KmSlotsPerBlock) * KmSlotSize], KmSlotSize);
  end;
  FGen := Gen;
end;

end.
