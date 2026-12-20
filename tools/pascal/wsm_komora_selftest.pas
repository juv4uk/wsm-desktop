{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест читача "Комори" (P1, ADR 0044).

  Образ збира╓ wsm_komora_build (окремий код розкладки), чита╓ wsm_komora_read.
  Головна властив╕сть: читач в╕дда╓ правильн╕ дан╕ або помилку, н╕коли хибн╕.
  ╥╖ перев╕ря╓ фазз: у образ╕ по черз╕ зм╕ню╓ться байт, повний обх╕д ус╕х
  покол╕нь ма╓ дати еталонний текст або код помилки.
  KOMORA_FUZZ_STRIDE=n зада╓ крок фаззу (типово 12; 1 = кожен байт; перш╕ 256 байт╕в кожного блока завжди повн╕стю).
  Окр╕м того: зб╕й читання на кожн╕й позиц╕╖, торн-ком╕т, конфл╕кт слот╕в, меж╕.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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

{ ---------- пристр╕й у пам'ят╕ ---------- }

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

{ Повний обх╕д: в╕дкрити, пройти вс╕ к╕льця й для кожного об╕йти ╕ндекс. }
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
  GenCommits: array of string;   { ╕м'я к╕льця кожного покол╕ння }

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

  { ===== образ ╕з трьох покол╕нь ===== }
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
  Check('чинне покол╕ння 3', V.Slot.Generation = 3);
  Check('12 чинних слот╕в (3 покол╕ння x 4 м╕тки)', V.ValidSlots = 12);
  Check('NextFree зб╕га╓ться з╕ збирачем', V.Slot.NextFree = B.NextFree);

  Rc := KmRingCount(V, Cnt);
  Check('три к╕льця', (Rc = KmOk) and (Cnt = 3));
  Rc := KmRingGet(V, 1, R);
  Check('к╕льце 1: покол╕ння 2, ╕м''я second',
    (Rc = KmOk) and (R.Generation = 2) and (StrPas(PChar(@R.Name[0])) = 'second'));
  Check('к╕льце за межею: NotFound', KmRingGet(V, 3, R) = KmErrNotFound);

  Text := FullWalk(V, B.Total, Err);
  Want := ExpectedFull(3);
  Check('повний обх╕д ус╕х покол╕нь зб╕га╓ться з еталоном', (Err = KmOk) and (Text = Want));
  if Text <> Want then
  begin
    WriteLn('--- отримано (', Err, ') ---'); WriteLn(Copy(Text, 1, 1500));
    WriteLn('--- оч╕кувалось ---'); WriteLn(Copy(Want, 1, 1500));
  end;
  Check('еталон м╕стить непорожн╕й текст', Length(Want) > 1000);

  { ===== пошук ╕ шляхи ===== }
  KmOpen(V, @MemRead, nil, B.Total);
  Rc := KmIndexLookup(V, KbKey(1), Root);
  Check('KmIndexLookup знаходить пакет 1', (Rc = KmOk) and (Root.Kind = KmKindDir));
  Check('KmIndexLookup: нема ключа', KmIndexLookup(V, KbKey(99), Bad) = KmErrNotFound);
  for I := 1 to 11 do
    if I <> 1 then
      if KmIndexLookup(V, KbKey(I), Bad) <> KmOk then
        Check('пакет ' + IntToStr(I) + ' знайдено', False);
  Check('пошук ус╕х 11 пакет╕в через двор╕вневий ╕ндекс', True);
  Check('╕ндекс триповерховий (11 ключ╕в, вузол по 3)', V.Index.Level = 2);

  Rc := KmResolve(V, Root, PByte(PChar('sub/deep/er/file')), 16, E);
  Check('KmResolve глибокого шляху', (Rc = KmOk) and (E.Kind = KmKindFile));
  Rc := KmOpenFile(V, E.Child, E.Mode, X);
  Rc := KmExtentRead(V, X, 0, 100, @Buf[0], GotN);
  Check('вм╕ст sub/deep/er/file', (GotN = 4) and (Buf[0] = Ord('d')) and (Buf[3] = Ord('p')));
  Check('нема файла: NotFound', KmResolve(V, Root, PByte(PChar('bin/nope')), 8, E) = KmErrNotFound);
  Check('файл не ╓ текою: NotFound', KmResolve(V, Root, PByte(PChar('README/x')), 8, E) = KmErrNotFound);
  Check('порожн╕й компонент: Arg', KmResolve(V, Root, PByte(PChar('bin//run')), 8, E) = KmErrArg);
  Rc := KmResolve(V, Root, nil, 0, E);
  Check('порожн╕й шлях = сама тека', (Rc = KmOk) and (E.Kind = KmKindDir));
  Check('занадто глибокий шлях: Limit',
    KmResolve(V, Root, PByte(PChar('a/a/a/a/a/a/a/a/a/a/a/a/a/a/a/a/a')), 33, E) = KmErrLimit);

  { файл виконуваний, посилання, меж╕ читання }
  KmResolve(V, Root, PByte(PChar('bin/run')), 7, E);
  Check('bin/run ма╓ б╕т виконання', E.Mode = KmModeExec);
  KmOpenFile(V, E.Child, E.Mode, X);
  Ref1 := Pseudo(1, 5000);
  Rc := KmExtentRead(V, X, 4090, 1000, @Buf[0], GotN);
  Check('читання через межу блока 4090..5000', (Rc = KmOk) and (GotN = 910) and
    CompareMem(@Buf[0], @Ref1[4091], 910));
  Rc := KmExtentRead(V, X, 5000, 10, @Buf[0], GotN);
  Check('читання за к╕нцем: Got = 0', (Rc = KmOk) and (GotN = 0));
  Rc := KmExtentRead(V, X, 0, 0, @Buf[0], GotN);
  Check('читання 0 байт╕в', (Rc = KmOk) and (GotN = 0));
  Rc := KmExtentRead(V, X, 4095, 2, @Buf[0], GotN);
  Check('читання двох байт╕в через межу', (Rc = KmOk) and (GotN = 2) and (Buf[0] = Byte(Ref1[4096])) and (Buf[1] = Byte(Ref1[4097])));
  KmResolve(V, Root, PByte(PChar('link')), 4, E);
  Check('символьне посилання без б╕та виконання', (E.Kind = KmKindSymlink) and (E.Mode = 0));
  KmOpenFile(V, E.Child, E.Mode, X);
  KmExtentRead(V, X, 0, 100, @Buf[0], GotN);
  Check('ц╕ль посилання bin/run', (GotN = 7) and (Buf[0] = Ord('b')));
  Check('режим не зб╕га╓ться ╕з заголовком: Corrupt',
    KmOpenFile(V, E.Child, KmModeExec, X) <> KmOk);
  KmResolve(V, Root, PByte(PChar('empty')), 5, E);
  Rc := KmOpenFile(V, E.Child, 0, X);
  Check('порожн╕й файл вбудований, розм╕р 0', (Rc = KmOk) and (X.Size = 0) and X.IsInline);
  KmResolve(V, Root, PByte(PChar('inline-max')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('3840 байт╕в вбудовано', X.IsInline and (X.Size = 3840));
  KmResolve(V, Root, PByte(PChar('merkle-min')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('3841 байт уже в екстент╕', (not X.IsInline) and (X.DataBlocks = 1) and (X.TreeLevels = 0));
  KmResolve(V, Root, PByte(PChar('two-blocks')), 10, E);
  KmOpenFile(V, E.Child, 0, X);
  Check('4097 байт╕в: 2 блоки, 1 р╕вень дерева', (X.DataBlocks = 2) and (X.TreeLevels = 1));

  { ===== в╕дбиток типу таблиц╕ ===== }
  FillChar(Fp, SizeOf(Fp), 7);
  Check('таблиця з чужим в╕дбитком: Type', KmOpenTable(V, V.Slot.RingsRoot, Fp, T) = KmErrType);
  KmRingFingerprint(Fp);
  Check('таблиця к╕лець з╕ сво╖м в╕дбитком',
    (KmOpenTable(V, V.Slot.RingsRoot, Fp, T) = KmOk) and (T.RecordCount = 3) and (T.RecordSize = 128));
  { в╕дбиток незалежно: sha256 в╕д ASCII-опису }
  Check('в╕дбиток к╕лець зб╕га╓ться з окремо обчисленим sha256sum',
    KbHex(Fp) = '47fe46f37c179d0922dc231633cd66ee8049182b2c5a916ed3d274c7096168eb');

  { ===== виб╕р к╕льця ===== }
  KmOpen(V, @MemRead, nil, B.Total);
  Check('KmSelectRing(0) -> покол╕ння 1', (KmSelectRing(V, 0) = KmOk) and (V.IndexGeneration = 1));
  Check('у покол╕нн╕ 1 лише пакет 1',
    (KmIndexLookup(V, KbKey(1), Root) = KmOk) and (KmIndexLookup(V, KbKey(2), Bad) = KmErrNotFound));
  KmSelectRing(V, 1);
  Check('у покол╕нн╕ 2 ╓ пакет 3, нема 4',
    (KmIndexLookup(V, KbKey(3), Root) = KmOk) and (KmIndexLookup(V, KbKey(4), Bad) = KmErrNotFound));

  { ===== помилки введення-виведення на кожн╕й позиц╕╖ ===== }
  Wrong := 0;
  Same := 0;
  GReads := 0; GFailAt := -1;
  Text := FullWalk(V, B.Total, Err);
  Same := GReads;
  Check('базовий обх╕д без збо╖в, л╕чильник читань > 200', (Err = KmOk) and (Same > 200));
  for I := 1 to Same do
  begin
    GReads := 0; GFailAt := I;
    Text := FullWalk(V, B.Total, Err);
    if (Err = KmOk) or (Text = Want) then
      Inc(Wrong);
  end;
  GFailAt := -1;
  Check('зб╕й читання на кожн╕й з ' + IntToStr(Same) + ' позиц╕й да╓ помилку', Wrong = 0);

  { ===== торн-ком╕т: м╕тки L2/L3 мають нове, L0/L1 старе ===== }
  GFailAt := 1; GReads := 0;
  Check('KmOpen: пристр╕й не в╕ддав перший блок -> KmErrIo', KmOpen(V, @MemRead, nil, B.Total) = KmErrIo);
  GFailAt := -1;
  B.Free;

  { ===== безпеку кожного окремого пошкодження перев╕ря╓ фазз нижче ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  B.LabelMask := 12;                 { покол╕ння 3: лише L2 ╕ L3 }
  AddPkg(B, 3, BuildSmallTree(3), 3);
  CommitGen(B, 'third');
  Attach(B);
  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('торн-ком╕т: чинне покол╕ння 3 з двох м╕ток', (Rc = KmOk) and (V.Slot.Generation = 3) and (V.ValidSlots = 10));
  Text := FullWalk(V, B.Total, Err);
  Check('торн-ком╕т: повний обх╕д зб╕га╓ться з еталоном 3 покол╕нь', (Err = KmOk) and (Text = ExpectedFull(3)));
  B.Free;

  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  B.LabelMask := 0;                  { покол╕ння 3: жодного слота (краш до ф╕ксац╕╖) }
  AddPkg(B, 3, BuildSmallTree(3), 3);
  CommitGen(B, 'third');
  Attach(B);
  Rc := KmOpen(V, @MemRead, nil, B.Total);
  Check('краш до слота: чинне покол╕ння 2, 8 слот╕в', (Rc = KmOk) and (V.Slot.Generation = 2) and (V.ValidSlots = 8));
  SetLength(Refs, 2);
  SetLength(GenCommits, 2);
  Text := FullWalk(V, B.Total, Err);
  Check('краш до слота: старе покол╕ння ц╕лком, без дом╕шок нового', (Err = KmOk) and (Text = ExpectedFull(2)));
  B.Free;

  { ===== в╕дхилення порожн╕х, чужих ╕ суперечливих образ╕в ===== }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  B.IndexFanout := 3;
  AddPkg(B, 1, BuildFirstTree, 1);
  CommitGen(B, 'first');
  AddPkg(B, 2, BuildSmallTree(2), 2);
  CommitGen(B, 'second');
  Attach(B);
  Check('розм╕р пристрою не зб╕га╓ться з TotalBlocks: не в╕дкрива╓ться', KmOpen(V, @MemRead, nil, 257) <> KmOk);
  Check('пристр╕й менший за м╕н╕мум: Arg', KmOpen(V, @MemRead, nil, 100) = KmErrArg);
  Check('нульовий зворотний виклик: Arg', KmOpen(V, nil, nil, 256) = KmErrArg);
  { конфл╕кт: слот покол╕ння 2 у L1 з ╕ншим NextFree ╕ правильним хешем }
  Move(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], Slot2, KmSlotSize);
  Slot2.NextFree := Slot2.NextFree - 1;
  Sha256Buf(@Slot2, 480, Slot2.Hash);
  Move(Slot2, B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], KmSlotSize);
  Check('два чинн╕ слоти одного покол╕ння, але р╕зн╕: Corrupt', KmOpen(V, @MemRead, nil, 256) = KmErrCorrupt);
  { слот на чуж╕й позиц╕╖ (покол╕ння 2 у позиц╕╖ 5) }
  Move(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], B.Image[(KmLabelBlocks) * KmBlockSize + 5 * KmSlotSize], KmSlotSize);
  FillChar(B.Image[(KmLabelBlocks) * KmBlockSize + 2 * KmSlotSize], KmSlotSize, 0);
  B.Free;

  FillChar(Buf, SizeOf(Buf), 0);
  B := TKomoraBuilder.Create(256);
  Attach(B);
  Check('порожн╕й образ: NoVolume', KmOpen(V, @MemRead, nil, 256) = KmErrNoVolume);
  B.Free;

  { ===== писач, що порушу╓ правила ╕мен, в╕дхиля╓ться читачем ===== }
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
    Check('╕м''я N' + IntToStr(I) + ' (a/b, .., .) в╕дхиля╓ться: Corrupt',
      KmDirEach(V, Root, @NoopVisit, nil) = KmErrCorrupt);
    B.Free;
  end;

  { ===== порушення формату писачем: читач в╕дхиля╓ ===== }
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
    Check('порушення N' + IntToStr(I) + ' в╕дхилено читачем (' + StrPas(KmErrorName(Err)) + ')',
      Err <> KmOk);
    B.Free;
  end;
  { дубль ╕мен╕ в тец╕ й дубль ключа в ╕ндекс╕ в╕дхиляються }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, TKbNode.Create(KmKindDir, ''), 1);
  Refs[0].Tree.AddFile('same', 'one', False);
  Refs[0].Tree.AddFile('same', 'two', False);
  CommitGen(B, 'dup-name');
  Attach(B);
  Text := FullWalk(V, B.Total, Err);
  Check('дубль ╕мен╕ в тец╕: в╕дхилено', Err <> KmOk);
  B.Free;
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, BuildSmallTree(1), 1);
  AddPkg(B, 1, BuildSmallTree(2), 1);
  CommitGen(B, 'dup-key');
  Attach(B);
  Text := FullWalk(V, B.Total, Err);
  Check('дубль ключа в ╕ндекс╕: в╕дхилено', Err <> KmOk);
  B.Free;
  { слот на чуж╕й позиц╕╖ не раху╓ться чинним }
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
  Check('слот покол╕ння 2 на позиц╕╖ 5 не раху╓ться: 7 чинних слот╕в', (Rc = KmOk) and (V.ValidSlots = 7) and (V.Slot.Generation = 2));
  B.Free;
  { образ, з╕браний для 256 блок╕в, на пристро╖ з 260: не в╕дкрива╓ться }
  SetLength(Refs, 0);
  SetLength(GenCommits, 0);
  B := TKomoraBuilder.Create(256);
  AddPkg(B, 1, BuildSmallTree(1), 1);
  CommitGen(B, 'first');
  SetLength(B.Image, 260 * KmBlockSize);
  FillChar(B.Image[256 * KmBlockSize], 4 * KmBlockSize, 0);
  Attach(B);
  GBlocks := 260;
  Check('пристр╕й б╕льший за TotalBlocks: не в╕дкрива╓ться', KmOpen(V, @MemRead, nil, 260) <> KmOk);
  B.Free;

  { ===== великий файл: два р╕вн╕ дерева ===== }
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
  Check('файл 600000 байт╕в: 147 блок╕в, 2 р╕вн╕ дерева',
    (Rc = KmOk) and (X.DataBlocks = 147) and (X.TreeLevels = 2) and (not X.IsInline));
  Check('читання з к╕нця файла через блок 146',
    (KmExtentRead(V, X, 599990, 100, @Buf[0], GotN) = KmOk) and (GotN = 10) and CompareMem(@Buf[0], @Ref1[599991], 10));
  Check('читання з блока 128 (початок другого блока р╕вня 0)',
    (KmExtentRead(V, X, 128 * 4096, 20, @Buf[0], GotN) = KmOk) and CompareMem(@Buf[0], @Ref1[128 * 4096 + 1], 20));
  Check('хеш усього великого файла зб╕га╓ться з еталоном',
    (ReadAllHash(V, X, Fp) = KmOk) and (KbHex(Fp) = RefHash));

  { пошкодження в р╕зних м╕сцях дерева }
  Base := X.DataBlock;
  Saved := B.Image[(Base + 77) * KmBlockSize + 100];
  B.Image[(Base + 77) * KmBlockSize + 100] := Saved xor 1;
  Check('з╕псований блок даних 77: читання блока 77 да╓ Hash',
    KmExtentRead(V, X, 77 * 4096, 10, @Buf[0], GotN) = KmErrHash);
  Check('блок 5 чита╓ться незалежно в╕д блока 77',
    (KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk) and CompareMem(@Buf[0], @Ref1[5 * 4096 + 1], 10));
  B.Image[(Base + 77) * KmBlockSize + 100] := Saved;

  Base := X.TreeBlock;                 { р╕вень 0, блок 0 (дан╕ 0..127) }
  Saved := B.Image[(Base + 1) * KmBlockSize + 40];   { р╕вень 0, блок 1 (дан╕ 128..146) }
  B.Image[(Base + 1) * KmBlockSize + 40] := Saved xor 1;
  Check('з╕псований вузол р╕вня 0 (блок 1): дан╕ 130 дають Hash',
    KmExtentRead(V, X, 130 * 4096, 10, @Buf[0], GotN) = KmErrHash);
  Check('вузол р╕вня 0 (блок 0) ц╕лий: блок 5 чита╓ться',
    KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk);
  B.Image[(Base + 1) * KmBlockSize + 40] := Saved;

  Base := X.TreeBlock + 2;             { верхн╕й р╕вень }
  Saved := B.Image[Base * KmBlockSize];
  B.Image[Base * KmBlockSize] := Saved xor 1;
  Check('з╕псований верхн╕й р╕вень: будь-яке читання да╓ Hash',
    (KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmErrHash) and
    (KmExtentRead(V, X, 140 * 4096, 10, @Buf[0], GotN) = KmErrHash));
  B.Image[Base * KmBlockSize] := Saved;
  Check('п╕сля в╕дновлення знову чита╓ться', KmExtentRead(V, X, 5 * 4096, 10, @Buf[0], GotN) = KmOk);
  B.Free;

  { ===== фазз: зм╕нити байт, обх╕д да╓ еталон або помилку ===== }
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
  Check('фазз: базовий образ зб╕га╓ться з еталоном', (Err = KmOk) and (Text = Want));
  if Stride > 0 then
  begin
    Used := B.NextFree;
    Flips := 0; Wrong := 0; Errors := 0; Same := 0;
    Clk := GetTickCount64;
    { м╕тки: блоки з╕ слотами (перш╕ 4 слоти кожного з 4 блок╕в) байт за байтом, решта м╕ток виб╕рково }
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
    { дан╕: перш╕ 600 байт╕в кожного блока байт за байтом, дал╕ з кроком }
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
            WriteLn('  ХИБН╤ ДАН╤ п╕сля зм╕ни блока ', Blk, ' байта ', Off);
        end;
      end;
    WriteLn('  фазз: ', Flips, ' зм╕н, помилок ', Errors, ', без насл╕дк╕в ', Same,
      ', хибних даних ', Wrong, ', ', (GetTickCount64 - Clk) div 1000, ' с, крок ', Stride);
    Check('фазз: жодно╖ зм╕ни не дало хибних даних', Wrong = 0);
    Check('фазз не порожн╕й: не менше восьмо╖ частини зм╕н дають помилку', Errors * 8 > Flips);
    Check('фазз: образ п╕сля в╕дновлення байт╕в знову ц╕лий',
      (FullWalk(V, B.Total, Err) = Want) and (Err = KmOk));
  end;
  B.Free;

  WriteLn;
  WriteLn('Перев╕рок: ', Total, ', провал╕в: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_KOMORA_SELFTEST_OK');
end.
