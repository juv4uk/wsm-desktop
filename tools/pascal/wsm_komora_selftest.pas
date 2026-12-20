{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест читача "Комори" (P1, ADR 0044).

  Образ збирає wsm_komora_build (окремий код розкладки), читає wsm_komora_read.
  Головна властивість: читач віддає правильні дані або помилку, ніколи хибні.
  ·ї перевіряє фазз: у образі по черзі змінюється байт, повний обхід усіх
  поколінь має дати еталонний текст або код помилки.
  KOMORA_FUZZ_STRIDE=n задає крок фаззу (типово 12; 1 = кожен байт; перші 256 байтів кожного блока завжди повністю).
  Окрім того: збій читання на кожній позиції, торн-коміт, конфлікт слотів, межі.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
program wsm_komora_selftest;

uses
  SysUtils, wsm_sha256, wsm_komora_types, wsm_komora_read, wsm_komora_build,
  wsm_komora_walk, wsm_komora_fixture;

var
  Total, Failed: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Total);
  if Cond then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

{ ---------- пристрій у пам'яті ---------- }

var
  GImg: PByte;
  GBlocks: QWord;
  GReads: LongInt;
  GFailAt: LongInt;

function MemRead(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
begin
  Inc(GReads);
  if (GFailAt >= 0) and (GReads = GFailAt) then
    Exit(False);
  if Block >= GBlocks then
    Exit(False);
  Move(GImg[Block * KmBlockSize], Buf^, KmBlockSize);
  Result := True;
end;

procedure Attach(B: TKomoraBuilder);
begin
  GImg := @B.Image[0];
  GBlocks := B.Total;
  GFailAt := -1;
  GReads := 0;
end;

{ Повний обхід: відкрити, пройти всі кільця й для кожного обійти індекс. }
function FullWalk(var V: TKmVolume; BlocksTotal: QWord; out Err: Integer): string;
var
  Cnt, I: QWord;
  R: TKmRingRecord;
  Rc: Integer;
begin
  Result := '';
  WalkErr := KmOk;
  Err := KmOk;
  Rc := KmOpen(V, @MemRead, nil, BlocksTotal);
  if Rc <> KmOk then
  begin
    Err := Rc;
    Exit;
  end;
  Rc := KmRingCount(V, Cnt);
  if Rc <> KmOk then
  begin
    Err := Rc;
    Exit;
  end;
  Result := 'gen ' + IntToStr(V.Slot.Generation) + #10;
  for I := 0 to Cnt - 1 do
  begin
    Rc := KmRingGet(V, I, R);
    if Rc = KmOk then
      Rc := KmSelectRing(V, I);
    if Rc <> KmOk then
    begin
      Err := Rc;
      Exit;
    end;
    Result := Result + 'ring ' + IntToStr(R.Generation) + ' ' + PChar(@R.Name[0]) + #10;
    Result := Result + WalkIndex(V);
    if WalkErr <> KmOk then
    begin
      Err := WalkErr;
      Exit;
    end;
  end;
end;

type
  TPkgRef = record
    Key: TKmHash;
    Tree: TKbNode;
    Gen: Integer;
  end;

var
  Refs: array of TPkgRef;

procedure Reference(Upto: Integer; out Text: string);
var
  Order: array of Integer;
  I, J, K: Integer;
  Hex: array of string;
begin
  Text := '';
  SetLength(Order, 0);
  for I := 0 to High(Refs) do
    if Refs[I].Gen <= Upto then
    begin
      SetLength(Order, Length(Order) + 1);
      Order[High(Order)] := I;
    end;
  for I := 1 to High(Order) do
  begin
    K := Order[I];
    J := I - 1;
    while (J >= 0) and (CompareByte(Refs[K].Key[0], Refs[Order[J]].Key[0], 32) < 0) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := K;
  end;
  for I := 0 to High(Order) do
    Text := Text + 'pkg ' + KbHex(Refs[Order[I]].Key) + #10 +
      KbListing(Refs[Order[I]].Tree, '');
end;

var
  GenCommits: array of string;   { ім'я кільця кожного покоління }

function ExpectedFull(Gens: Integer): string;
var
  G: Integer;
  T: string;
begin
  Result := 'gen ' + IntToStr(Gens) + #10;
  for G := 1 to Gens do
  begin
    Reference(G, T);
    Result := Result + 'ring ' + IntToStr(G) + ' ' + GenCommits[G - 1] + #10 + T;
  end;
end;

procedure AddPkg(B: TKomoraBuilder; N: Integer; Tree: TKbNode; Gen: Integer);
begin
  SetLength(Refs, Length(Refs) + 1);
  Refs[High(Refs)].Key := KbKey(N);
  Refs[High(Refs)].Tree := Tree;
  Refs[High(Refs)].Gen := Gen;
  B.AddPackage(KbKey(N), Tree);
end;

procedure CommitGen(B: TKomoraBuilder; const Name: string);
begin
  B.Commit(Name);
  SetLength(GenCommits, Length(GenCommits) + 1);
  GenCommits[High(GenCommits)] := Name;
end;

function StrideFromEnv: Integer;
var
  S: string;
begin
  S := GetEnvironmentVariable('KOMORA_FUZZ_STRIDE');
  Result := StrToIntDef(S, 12);
  if Result < 0 then Result := 0;
end;

function NoopVisit(Ctx: Pointer; const E: TKmDirEntry): Boolean;
begin
  Result := True;
end;

var
  B: TKomoraBuilder;
  V: TKmVolume;
  Rc, I, Err: Integer;
  Text, Want, RefHash: string;
  Cnt: QWord;
  R: TKmRingRecord;
  Root, Bad: TKmBlockPtr;
  E: TKmDirEntry;
  X: TKmExtent;
  Buf: array[0..9999] of Byte;
  GotN: QWord;
  Ref1: AnsiString;
  Fp: TKmHash;
  T: TKmTableInfo;
  Stride, Flips, Wrong, Errors, Same: LongInt;
  Used, Blk, Off: QWord;
  Saved: Byte;
  Clk: QWord;
  Lab: Integer;
  Base: QWord;
  Pos: Integer;
  Slot2: TKmSlot;
  Raw: PByte;

begin
  Total := 0;
  Failed := 0;
  Stride := StrideFromEnv;

  { ===== образ із трьох поколінь ===== }
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  AddPkg(B, 3, BuildSmallTree(3), 2);
  CommitGen(B, 'second');
  for I := 4 to 11 do
    AddPkg(B, I, BuildSmallTree(I), 3);
  CommitGen(B, 'third');
  Attach(B);

  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('KmOpen: чинний том', Rc = KmOk);
  Check('чинне покоління 3', V.Slot.Generation = 3);
  Check('12 чинних слотів (3 покоління x 4 мітки)', V.ValidSlots = 12);
  Check('NextFree збігається зі збирачем', V.Slot.NextFree = B.NextFree);

  Rc := KmRingCount(V, Cnt);
  Check('три кільця', (Rc = KmOk) and (Cnt = 3));
  Rc := KmRingGet(V, 1, R);
  Check('кільце 1: покоління 2, ім''я second',
    (Rc = KmOk) and (R.Generation = 2) and (StrPas(PChar(@R.Name[0])) = 'second'));
  Check('кільце за межею: NotFound', KmRingGet(V, 3, R) = KmErrNotFound);

  Text := FullWalk(V, B.Total, Err);
  Want := ExpectedFull(3);
  Check('повний обхід усіх поколінь збігається з еталоном', (Err = KmOk) and (Text = Want));
  if Text <> Want then
  begin
    WriteLn('--- отримано (', Err, ') ---'); WriteLn(Copy(Text, 1, 1500));
    WriteLn('--- очікувалось ---'); WriteLn(Copy(Want, 1, 1500));
  end;
  Check('еталон містить непорожній текст', Length(Want) > 1000);

  { ===== пошук і шляхи ===== }
  KmOpen(V, @MemRead, nil, B.Total);
  Rc := KmIndexLookup(V, KbKey(1), Root);
  Check('KmIndexLookup знаходить пакет 1', (Rc = KmOk) and (Root.Kind = KmKindDir));
  Check('KmIndexLookup: нема ключа', KmIndexLookup(V, KbKey(99), Bad) = KmErrNotFound);
  for I := 1 to 11 do
    if I <> 1 then
      if KmIndexLookup(V, KbKey(I), Bad) <> KmOk then
        Check('пакет ' + IntToStr(I) + ' знайдено', False);
  Check('пошук усіх 11 пакетів через дворівневий індекс', True);
  Check('індекс триповерховий (11 ключів, вузол по 3)', V.Index.Level = 2);

  Rc := KmResolve(V, Root, PByte(PChar('sub/deep/er/file')), 16, E);
  Check('KmResolve глибокого шляху', (Rc = KmOk) and (E.Kind = KmKindFile));
  Rc := KmOpenFile(V, E.Child, E.Mode, X);
  Rc := KmExtentRead(V, X, 0, 100, @Buf[0], GotN);
  Check('вміст sub/deep/er/file', (GotN = 4) and (Buf[0] = Ord('d')) and (Buf[3] = Ord('p')));
  Check('нема файла: NotFound', KmResolve(V, Root, PByte(PChar('bin/nope')), 8, E) = KmErrNotFound);
  Check('файл не є текою: NotFound', KmResolve(V, Root, PByte(PChar('README/x')), 8, E) = KmErrNotFound);
  Check('порожній компонент: Arg', KmResolve(V, Root, PByte(PChar('bin//run')), 8, E) = KmErrArg);
  Rc := KmResolve(V, Root, nil, 0, E);
  Check('порожній шлях = сама тека', (Rc = KmOk) and (E.Kind = KmKindDir));
  Check('занадто глибокий шлях: Limit',
    KmResolve(V, Root, PByte(PChar('a/a/a/a/a/a/a/a/a/a/a/a/a/a/a/a/a')), 33, E) = KmErrLimit);

  { файл виконуваний, посилання, межі читання }
  KmResolve(V, Root, PByte(PChar('bin/run')), 7, E);
  Check('bin/run має біт виконання', E.Mode = KmModeExec);
  KmOpenFile(V, E.Child, E.Mode, X);
  Ref1 := Pseudo(1, 5000);
  Rc := KmExtentRead(V, X, 4090, 1000, @Buf[0], GotN);
  Check('читання через межу блока 4090..5000', (Rc = KmOk) and (GotN = 910) and
    CompareMem(@Buf[0], @Ref1[4091], 910));
  Rc := KmExtentRead(V, X, 5000, 10, @Buf[0], GotN);
  Check('читання за кінцем: Got = 0', (Rc = KmOk) and (GotN = 0));
  Rc := KmExtentRead(V, X, 0, 0, @Buf[0], GotN);
  Check('читання 0 байтів', (Rc = KmOk) and (GotN = 0));
  Rc := KmExtentRead(V, X, 4095, 2, @Buf[0], GotN);
  Check('читання двох байтів через межу', (Rc = KmOk) and (GotN = 2) and (Buf[0] = Byte(Ref1[4096])) and (Buf[1] = Byte(Ref1[4097])));
  KmResolve(V, Root, PByte(PChar('link')), 4, E);
  Check('символьне посилання без біта виконання', (E.Kind = KmKindSymlink) and (E.Mode = 0));
  KmOpenFile(V, E.Child, E.Mode, X);
  KmExtentRead(V, X, 0, 100, @Buf[0], GotN);
  Check('ціль посилання bin/run', (GotN = 7) and (Buf[0] = Ord('b')));
  Check('режим не збігається із заголовком: Corrupt',
    KmOpenFile(V, E.Child, KmModeExec, X) <> KmOk);
  KmResolve(V, Root, PByte(PChar('empty')), 5, E);
  Rc := KmOpenFile(V, E.Child, 0, X);
  Check('порожній файл вбудований, розмір 0', (Rc = KmOk) and (X.Size = 0) and X.IsInline);
  KmResolve(V, Root, PByte(PChar('inline-max')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('3840 байтів вбудовано', X.IsInline and (X.Size = 3840));
  KmResolve(V, Root, PByte(PChar('merkle-min')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('3841 байт уже в екстенті', (not X.IsInline) and (X.DataBlocks = 1) and (X.TreeLevels = 0));
  KmResolve(V, Root, PByte(PChar('two-blocks')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('4097 байтів: 2 блоки, 1 рівень дерева', (X.DataBlocks = 2) and (X.TreeLevels = 1));

  { ===== відбиток типу таблиці ===== }
  FillChar(Fp, SizeOf(Fp), 7);
  Check('таблиця з чужим відбитком: Type', KmOpenTable(V, V.Slot.RingsRoot, Fp, T) = KmErrType);
  KmRingFingerprint(Fp);
  Check('таблиця кілець зі своїм відбитком',
    (KmOpenTable(V, V.Slot.RingsRoot, Fp, T) = KmOk) and (T.RecordCount = 3) and (T.RecordSize = 128));
  { відбиток незалежно: sha256 від ASCII-опису }
  Check('відбиток кілець збігається з окремо обчисленим sha256sum',
    KbHex(Fp) = '47fe46f37c179d0922dc231633cd66ee8049182b2c5a916ed3d274c7096168eb');

  { ===== вибір кільця ===== }
  KmOpen(V, @MemRead, nil, B.Total);
  Check('KmSelectRing(0) -> покоління 1', (KmSelectRing(V, 0) = KmOk) and (V.IndexGeneration = 1));
  Check('у поколінні 1 лише пакет 1',
    (KmIndexLookup(V, KbKey(1), Root) = KmOk) and (KmIndexLookup(V, KbKey(2), Bad) = KmErrNotFound));
  KmSelectRing(V, 1);
  Check('у поколінні 2 є пакет 3, нема 4',
    (KmIndexLookup(V, KbKey(3), Root) = KmOk) and (KmIndexLookup(V, KbKey(4), Bad) = KmErrNotFound));

  { ===== помилки введення-виведення на кожній позиції ===== }
  Wrong := 0;
  Same := 0;
  GReads := 0; GFailAt := -1;
  Text := FullWalk(V, B.Total, Err);
  Same := GReads;
  Check('базовий обхід без збоїв, лічильник читань > 200', (Err = KmOk) and (Same > 200));
  for I := 1 to Same do
  begin
    GReads := 0; GFailAt := I;
    Text := FullWalk(V, B.Total, Err);
    if (Err = KmOk) or (Text = Want) then
      Inc(Wrong);
  end;
  GFailAt := -1;
  Check('збій читання на кожній з ' + IntToStr(Same) + ' позицій дає помилку', Wrong = 0);

  { ===== торн-коміт: мітки L2/L3 мають нове, L0/L1 старе ===== }
  GFailAt := 1; GReads := 0;
  Check('KmOpen: пристрій не віддав перший блок -> KmErrIo', KmOpen(V, @MemRead, nil, B.Total) = KmErrIo);
  GFailAt := -1;
  B.Free;

  { ===== безпеку кожного окремого пошкодження перевіряє фазз нижче ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  B.LabelMask := 12;                 { покоління 3: лише L2 і L3 }
  AddPkg(B, 3, BuildSmallTree(3), 3);
  CommitGen(B, 'third');
  Attach(B);
  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('торн-коміт: чинне покоління 3 з двох міток', (Rc = KmOk) and (V.Slot.Generation = 3) and (V.ValidSlots = 10));
  Text := FullWalk(V, B.Total, Err);
  Check('торн-коміт: повний обхід збігається з еталоном 3 поколінь', (Err = KmOk) and (Text = ExpectedFull(3)));
  B.Free;

  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  B.LabelMask := 0;                  { покоління 3: жодного слота (краш до фіксації) }
  AddPkg(B, 3, BuildSmallTree(3), 3);
  CommitGen(B, 'third');
  Attach(B);
  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('краш до слота: чинне покоління 2, 8 слотів', (Rc = KmOk) and (V.Slot.Generation = 2) and (V.ValidSlots = 8));
  SetLength(Refs, 2);
  SetLength(GenCommits, 2);
  Text := FullWalk(V, B.Total, Err);
  Check('краш до слота: старе покоління цілком, без домішок нового', (Err = KmOk) and (Text = ExpectedFull(2)));
  B.Free;

  { ===== відхилення порожніх, чужих і суперечливих образів ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  Attach(B);
  Check('розмір пристрою не збігається з TotalBlocks: не відкривається', KmOpen(V, @MemRead, nil, 257) <> KmOk);
  Check('пристрій менший за мінімум: Arg', KmOpen(V, @MemRead, nil, 100) = KmErrArg);
  Check('нульовий зворотний виклик: Arg', KmOpen(V, nil, nil, 256) = KmErrArg);
  { конфлікт: слот покоління 2 у L1 з іншим NextFree і правильним хешем }
  Move(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], Slot2, KmSlotSize);
  Slot2.NextFree := Slot2.NextFree - 1;
  Sha256Buf(@Slot2, 480, Slot2.Hash);
  Move(Slot2, B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], KmSlotSize);
  Check('два чинні слоти одного покоління, але різні: Corrupt', KmOpen(V, @MemRead, nil, 256) = KmErrCorrupt);
  { слот на чужій позиції (покоління 2 у позиції 5) }
  Move(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], B.Image[(KmLabelBlocks) * KmBlockSize + 5 * KmSlotSize], KmSlotSize);
  FillChar(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], KmSlotSize, 0);
  B.Free;

  FillChar(Buf, SizeOf(Buf), 0);
  B := TKomoraBuilder.Create(256);
  Attach(B);
  Check('порожній образ: NoVolume', KmOpen(V, @MemRead, nil, 256) = KmErrNoVolume);
  B.Free;

  { ===== писач, що порушує правила імен, відхиляється читачем ===== }
  for I := 0 to 2 do
  begin
    SetLength(Refs, 0);
    SetLength(GenCommits, 0);
    B := TKomoraBuilder.Create(256);
    AddPkg(B, 1, TKbNode.Create(KmKindDir, ''), 1);
    case I of
      0: Refs[0].Tree.AddFile('a/b', 'x', False);
      1: Refs[0].Tree.AddFile('..', 'x', False);
      2: Refs[0].Tree.AddFile('.', 'x', False);
    end;
    CommitGen(B, 'bad');
    Attach(B);
    KmOpen(V, @MemRead, nil, B.Total);
    KmIndexLookup(V, KbKey(1), Root);
    Check('ім''я N' + IntToStr(I) + ' (a/b, .., .) відхиляється: Corrupt',
      KmDirEach(V, Root, @NoopVisit, nil) = KmErrCorrupt);
    B.Free;
  end;

  { ===== порушення формату писачем: читач відхиляє ===== }
  for I in [1, 2, 4, 5, 6] do
  begin
    SetLength(Refs, 0);
    SetLength(GenCommits, 0);
    B := TKomoraBuilder.Create(256);
    B.IndexFanout := 3;
    B.Evil := I;
    AddPkg(B, 1, BuildFirstTree, 1);
    CommitGen(B, 'first');
    AddPkg(B, 2, BuildSmallTree(2), 2);
    AddPkg(B, 3, BuildSmallTree(3), 2);
    AddPkg(B, 4, BuildSmallTree(4), 2);
    CommitGen(B, 'second');
    AddPkg(B, 5, BuildSmallTree(5), 3);
    CommitGen(B, 'third');
    Attach(B);
    Text := FullWalk(V, B.Total, Err);
    Check('порушення N' + IntToStr(I) + ' відхилено читачем (' + StrPas(KmErrorName(Err)) + ')',
      Err <> KmOk);
    B.Free;
  end;
  { дубль імені в теці й дубль ключа в індексі відхиляються }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, TKbNode.Create(KmKindDir, ''), 1);
  Refs[0].Tree.AddFile('same', 'one', False);
  Refs[0].Tree.AddFile('same', 'two', False);
  CommitGen(B, 'dup-name');
  Attach(B);
  Text := FullWalk(V, B.Total, Err);
  Check('дубль імені в теці: відхилено', Err <> KmOk);
  B.Free;
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, BuildSmallTree(1), 1);
  AddPkg(B, 1, BuildSmallTree(2), 1);
  CommitGen(B, 'dup-key');
  Attach(B);
  Text := FullWalk(V, B.Total, Err);
  Check('дубль ключа в індексі: відхилено', Err <> KmOk);
  B.Free;
  { слот на чужій позиції не рахується чинним }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, BuildSmallTree(1), 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  Move(B.Image[2 * KmSlotSize], B.Image[5 * KmSlotSize], KmSlotSize);
  FillChar(B.Image[2 * KmSlotSize], KmSlotSize, 0);
  Attach(B);
  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('слот покоління 2 на позиції 5 не рахується: 7 чинних слотів', (Rc = KmOk) and (V.ValidSlots = 7) and (V.Slot.Generation = 2));
  B.Free;
  { образ, зібраний для 256 блоків, на пристрої з 260: не відкривається }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, BuildSmallTree(1), 1);
  CommitGen(B, 'first');
  SetLength(B.Image, 260 * KmBlockSize);
  FillChar(B.Image[256 * KmBlockSize], 4 * KmBlockSize, 0);
  Attach(B);
  GBlocks := 260;
  Check('пристрій більший за TotalBlocks: не відкривається', KmOpen(V, @MemRead, nil, 260) <> KmOk);
  B.Free;

  { ===== великий файл: два рівні дерева ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(400);
  Ref1 := Pseudo(9, 600000);
  Sha256Buf(@Ref1[1], Length(Ref1), Fp);
  RefHash := KbHex(Fp);
  AddPkg(B, 1, TKbNode.Create(KmKindDir, ''), 1);
  Refs[0].Tree.AddFile('big', Ref1, False);
  CommitGen(B, 'big');
  Attach(B);
  KmOpen(V, @MemRead, nil, B.Total);
  KmIndexLookup(V, KbKey(1), Root);
  KmResolve(V, Root, PByte(PChar('big')), 3, E);
  Rc := KmOpenFile(V, E.Child, 0, X);
  Check('файл 600000 байтів: 147 блоків, 2 рівні дерева',
    (Rc = KmOk) and (X.DataBlocks = 147) and (X.TreeLevels = 2) and (not X.IsInline));
  Check('читання з кінця файла через блок 146',
    (KmExtentRead(V, X, 599990, 100, @Buf[0], GotN) = KmOk) and (GotN = 10) and CompareMem(@Buf[0], @Ref1[599991], 10));
  Check('читання з блока 128 (початок другого блока рівня 0)',
    (KmExtentRead(V, X, 128 * 4096, 20, @Buf[0], GotN) = KmOk) and CompareMem(@Buf[0], @Ref1[128 * 4096 + 1], 20));
  Check('хеш усього великого файла збігається з еталоном',
    (ReadAllHash(V, X, Fp) = KmOk) and (KbHex(Fp) = RefHash));

  { пошкодження в різних місцях дерева }
  Base := X.DataBlock;
  Saved := B.Image[(Base + 77) * KmBlockSize + 100];
  B.Image[(Base + 77) * KmBlockSize + 100] := Saved xor 1;
  Check('зіпсований блок даних 77: читання блока 77 дає Hash',
    KmExtentRead(V, X, 77 * 4096, 10, @Buf[0], GotN) = KmErrHash);
  Check('блок 5 читається незалежно від блока 77',
    (KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk) and CompareMem(@Buf[0], @Ref1[5 * 4096 + 1], 10));
  B.Image[(Base + 77) * KmBlockSize + 100] := Saved;

  Base := X.TreeBlock;                 { рівень 0, блок 0 (дані 0..127) }
  Saved := B.Image[(Base + 1) * KmBlockSize + 40];   { рівень 0, блок 1 (дані 128..146) }
  B.Image[(Base + 1) * KmBlockSize + 40] := Saved xor 1;
  Check('зіпсований вузол рівня 0 (блок 1): дані 130 дають Hash',
    KmExtentRead(V, X, 130 * 4096, 10, @Buf[0], GotN) = KmErrHash);
  Check('вузол рівня 0 (блок 0) цілий: блок 5 читається',
    KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk);
  B.Image[(Base + 1) * KmBlockSize + 40] := Saved;

  Base := X.TreeBlock + 2;             { верхній рівень }
  Saved := B.Image[Base * KmBlockSize];
  B.Image[Base * KmBlockSize] := Saved xor 1;
  Check('зіпсований верхній рівень: будь-яке читання дає Hash',
    (KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmErrHash) and
    (KmExtentRead(V, X, 140 * 4096, 10, @Buf[0], GotN) = KmErrHash));
  B.Image[Base * KmBlockSize] := Saved;
  Check('після відновлення знову читається', KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk);
  B.Free;

  { ===== фазз: змінити байт, обхід дає еталон або помилку ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  AddPkg(B, 3, BuildSmallTree(3), 2);
  CommitGen(B, 'second');
  for I := 4 to 8 do
    AddPkg(B, I, BuildSmallTree(I), 3);
  CommitGen(B, 'third');
  Attach(B);
  Want := ExpectedFull(3);
  Text := FullWalk(V, B.Total, Err);
  Check('фазз: базовий образ збігається з еталоном', (Err = KmOk) and (Text = Want));
  if Stride > 0 then
  begin
    Used := B.NextFree;
    Flips := 0; Wrong := 0; Errors := 0; Same := 0;
    Clk := GetTickCount64;
    { мітки: блоки зі слотами (перші 4 слоти кожного з 4 блоків) байт за байтом, решта міток вибірково }
    for Lab := 0 to 3 do
    begin
      case Lab of
        0: Base := 0;
        1: Base := KmLabelBlocks;
        2: Base := B.Total - 2 * KmLabelBlocks;
      else
        Base := B.Total - KmLabelBlocks;
      end;
      for Blk := 0 to KmLabelBlocks - 1 do
        for Off := 0 to KmBlockSize - 1 do
        begin
          if (Blk = 0) then
          begin
            if Off >= 4 * KmSlotSize then Break;
            if ((Off mod KmSlotSize) >= 64) and ((Off mod (Stride div 2 + 1)) <> 0) then
              Continue;
          end
          else if Off <> (Blk * 131) mod 4096 then
            Continue;
          Raw := @B.Image[(Base + Blk) * KmBlockSize + Off];
          Saved := Raw^;
          Raw^ := Saved xor Byte(1 shl (Off mod 8));
          Text := FullWalk(V, B.Total, Err);
          Raw^ := Saved;
          Inc(Flips);
          if Err <> KmOk then Inc(Errors)
          else if Text = Want then Inc(Same)
          else Inc(Wrong);
        end;
    end;
    { дані: перші 600 байтів кожного блока байт за байтом, далі з кроком }
    for Blk := KmFirstDataBlock to Used - 1 do
      for Off := 0 to KmBlockSize - 1 do
      begin
        if (Off >= 256) and ((Off mod Stride) <> (Blk mod Stride)) then
          Continue;
        Raw := @B.Image[Blk * KmBlockSize + Off];
        Saved := Raw^;
        Raw^ := Saved xor Byte(1 shl (Off mod 8));
        Text := FullWalk(V, B.Total, Err);
        Raw^ := Saved;
        Inc(Flips);
        if Err <> KmOk then Inc(Errors)
        else if Text = Want then Inc(Same)
        else
        begin
          Inc(Wrong);
          if Wrong < 4 then
            WriteLn('  ХИБНІ ДАНІ після зміни блока ', Blk, ' байта ', Off);
        end;
      end;
    WriteLn('  фазз: ', Flips, ' змін, помилок ', Errors, ', без наслідків ', Same,
      ', хибних даних ', Wrong, ', ', (GetTickCount64 - Clk) div 1000, ' с, крок ', Stride);
    Check('фазз: жодної зміни не дало хибних даних', Wrong = 0);
    Check('фазз не порожній: не менше восьмої частини змін дають помилку', Errors * 8 > Flips);
    Check('фазз: образ після відновлення байтів знову цілий',
      (FullWalk(V, B.Total, Err) = Want) and (Err = KmOk));
  end;
  B.Free;

  WriteLn;
  WriteLn('Перевірок: ', Total, ', провалів: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_KOMORA_SELFTEST_OK');
end.
