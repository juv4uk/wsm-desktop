{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_komora_write: потоковий записувач тому "Комори" на хості (ADR 0044, P2).

  Бере кілька пакетів (ключ і тека на хості) й форматує область TStream (файл-образ
  з відступом Base) у том "Комори" першого покоління: кожен файл читається потоком
  і не тримається в пам'яті цілком (у пам'яті лише хеші листків, 32 байти на 4 КіБ).
  Результат детермінований: імена за зростанням байтів, без часових міток, біт
  виконання лише з режиму власника.

  Межа безпеки: модуль пише лише у переданий потік і не відкриває пристроїв; шлях
  образу відхиляє викликач (wsm_komora_image). Вихідні дерева читаються через
  lstat: символьні посилання не розкриваються, пристрої, сокети й канали
  відхиляються.

  Після запису KomoraVerify відкриває ТОЙ САМИЙ потік читачем wsm_komora_read і
  звіряє кожен пакет з вихідною текою (імена, види, режими, розміри, SHA-256).

  Не робить: оновлення наявного тому (лише форматування з нуля), транзакції
  ядра (P4), збирання сміття (P5). Публікація покоління: дані, flush, мітки L0
  і L1, flush, мітки L2 і L3, flush; доведення стійкості ця послідовність не дає
  (NOT_VERIFIED, ADR 0044).

  Режим fpc: винятків немає. Кожна функція повертає False (або порожній результат)
  і лишає причину в KwErr; зовнішні функції віддають її через var-параметр Err.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit wsm_komora_write;

interface

uses
  SysUtils, Classes, wsm_sha256, wsm_komora_types, wsm_komora_read;

const
  KwMaxFileSize = High(LongWord);        { Length вказівника u32 }
  KwMaxDirEntries = 100000;

type
  TKwPackage = record
    Key: TKmHash;
    Dir: string;
  end;
  TKwPackages = array of TKwPackage;

{ 64 hex-літери в ключ. }
function KomoraKeyFromHex(const Hex: string; var Key: TKmHash): Boolean;

{ Сформувати том у [Base, Base + Blocks*4096) потоку. Пише спершу нулі в мітки. }
function KomoraFormat(S: TStream; Base: Int64; Blocks: QWord; const Seed: string;
  const Pkgs: TKwPackages; var Err: string): Boolean;

{ Відкрити том читачем і звірити з вихідними теками. }
function KomoraVerify(S: TStream; Base: Int64; Blocks: QWord; const Pkgs: TKwPackages;
  var Generation: QWord; var Err: string): Boolean;

{ Еталонний перелік теки (той самий формат, що й у wsm_komora_walk). }
function KomoraHostListing(const Dir: string; var Err: string): string;

implementation

uses
  BaseUnix, wsm_komora_walk;

type
  TNames = array of string;
  TKwStat = record
    Kind: Byte;       { KmKindDir, KmKindFile, KmKindSymlink }
    Size: Int64;
    Exec: Boolean;
  end;

var
  { Перша причина відмови в межах одного виклику; '' = усе гаразд.
    Заміна винятків: функції повертають False/порожній результат і пишуть сюди. }
  KwErr: string;

procedure KwFail(const Msg: string);
begin
  if KwErr = '' then
    KwErr := Msg;
end;

function KwFailed: Boolean;
begin
  KwFailed := KwErr <> '';
end;

{ ---------- обхід теки на хості ---------- }

function ByteCompare(const A, B: string): LongInt;
var
  M: LongInt;
begin
  M := Length(A);
  if Length(B) < M then M := Length(B);
  if M > 0 then
    ByteCompare := CompareByte(A[1], B[1], M)
  else
    ByteCompare := 0;
  if ByteCompare = 0 then
    ByteCompare := Length(A) - Length(B);
end;

procedure SortNames(var N: array of string);
var
  I, J: LongInt;
  T: string;
begin
  for I := 1 to High(N) do
  begin
    T := N[I];
    J := I - 1;
    while (J >= 0) and (ByteCompare(N[J], T) > 0) do
    begin
      N[J + 1] := N[J];
      Dec(J);
    end;
    N[J + 1] := T;
  end;
end;

function CheckName(const Name, Where: string): Boolean;
begin
  CheckName := False;
  if (Length(Name) < 1) or (Length(Name) > KmMaxNameLen) then
  begin
    KwFail('ім''я довшe за ' + IntToStr(KmMaxNameLen) + ' байтів або порожнє: ' + Where);
    Exit;
  end;
  if (Pos('/', Name) > 0) or (Pos(#0, Name) > 0) or (Name = '.') or (Name = '..') then
  begin
    KwFail('недопустиме ім''я: ' + Where);
    Exit;
  end;
  CheckName := True;
end;

{ Імена в теці за зростанням байтів (без . і ..). }
function ListDir(const Path: string; var Names: TNames): Boolean;
var
  Sr: TSearchRec;
  L: array of string;
  N: LongInt;
begin
  ListDir := False;
  SetLength(L, 0);
  N := 0;
  if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile or faSymLink, Sr) = 0 then
  begin
    repeat
      if (Sr.Name <> '.') and (Sr.Name <> '..') then
      begin
        SetLength(L, N + 1);
        L[N] := Sr.Name;
        Inc(N);
        if N > KwMaxDirEntries then
        begin
          FindClose(Sr);
          KwFail('у теці забагато записів: ' + Path);
          Exit;
        end;
      end;
    until FindNext(Sr) <> 0;
    FindClose(Sr);
  end;
  SortNames(L);
  Names := L;
  ListDir := True;
end;

function StatOf(const Path: string; var St: TKwStat): Boolean;
var
  S: Stat;
begin
  StatOf := False;
  FillChar(St, SizeOf(St), 0);
  if fpLstat(PChar(Path), S) <> 0 then
  begin
    KwFail('не вдалося прочитати: ' + Path);
    Exit;
  end;
  St.Size := S.st_size;
  St.Exec := False;
  if fpS_ISDIR(S.st_mode) then
    St.Kind := KmKindDir
  else if fpS_ISREG(S.st_mode) then
  begin
    St.Kind := KmKindFile;
    St.Exec := (S.st_mode and S_IXUSR) <> 0;
  end
  else if fpS_ISLNK(S.st_mode) then
    St.Kind := KmKindSymlink
  else
  begin
    KwFail('тип файла не підтримується (лише звичайні файли, теки, символьні посилання): ' + Path);
    Exit;
  end;
  StatOf := True;
end;

function ReadLinkOf(const Path: string; var Target: string): Boolean;
begin
  ReadLinkOf := False;
  Target := fpReadLink(Path);
  if Target = '' then
  begin
    KwFail('не вдалося прочитати символьне посилання: ' + Path);
    Exit;
  end;
  if Length(Target) > KmMaxInlineSymlink then
  begin
    KwFail('ціль символьного посилання довша за ' + IntToStr(KmMaxInlineSymlink) + ': ' + Path);
    Exit;
  end;
  ReadLinkOf := True;
end;

function HashFile(const Path: string; Size: Int64; var Hex: string): Boolean;
var
  F: TFileStream;
  C: TSha256Ctx;
  D: TSha256Digest;
  Buf: array[0..65535] of Byte;
  N: LongInt;
  Left: Int64;
  I: LongInt;
begin
  HashFile := False;
  Hex := '';
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  Sha256Init(C);
  Left := Size;
  while Left > 0 do
  begin
    N := F.Read(Buf[0], SizeOf(Buf));
    if (N <= 0) or (N > Left) then
    begin
      F.Free;
      KwFail('файл змінився під час читання: ' + Path);
      Exit;
    end;
    Sha256Update(C, @Buf[0], N);
    Left := Left - N;
  end;
  if F.Read(Buf[0], 1) <> 0 then
  begin
    F.Free;
    KwFail('файл змінився під час читання: ' + Path);
    Exit;
  end;
  F.Free;
  Sha256Final(C, D);
  for I := 0 to 31 do
    Hex := Hex + LowerCase(IntToHex(D[I], 2));
  HashFile := True;
end;

function ListingRec(const Dir, Prefix: string; Depth: LongInt; var Out_: string): Boolean;
var
  Names: TNames;
  I: LongInt;
  P, KindName: string;
  St: TKwStat;
  Sha: string;
  Target: string;
  D: TSha256Digest;
  J: LongInt;
begin
  ListingRec := False;
  if Depth > KmMaxPathDepth then
  begin
    KwFail('дерево глибше за ' + IntToStr(KmMaxPathDepth) + ' рівнів: ' + Dir);
    Exit;
  end;
  if not ListDir(Dir, Names) then Exit;
  for I := 0 to High(Names) do
  begin
    if not CheckName(Names[I], Dir + '/' + Names[I]) then Exit;
    P := IncludeTrailingPathDelimiter(Dir) + Names[I];
    if not StatOf(P, St) then Exit;
    case St.Kind of
      KmKindDir:
        begin
          Out_ := Out_ + Prefix + Names[I] + ' dir 0 0 -'#10;
          if not ListingRec(P, Prefix + Names[I] + '/', Depth + 1, Out_) then Exit;
        end;
      KmKindFile:
        begin
          if St.Size > KwMaxFileSize then
          begin
            KwFail('файл більший за 4 ГіБ - 1: ' + P);
            Exit;
          end;
          if not HashFile(P, St.Size, Sha) then Exit;
          Out_ := Out_ + Prefix + Names[I] + ' file ' + IntToStr(Ord(St.Exec)) + ' ' +
            IntToStr(St.Size) + ' ' + Sha + #10;
        end;
    else
      begin
        if not ReadLinkOf(P, Target) then Exit;
        Sha256Buf(@Target[1], Length(Target), D);
        Sha := '';
        for J := 0 to 31 do
          Sha := Sha + LowerCase(IntToHex(D[J], 2));
        KindName := 'link';
        Out_ := Out_ + Prefix + Names[I] + ' ' + KindName + ' 0 ' + IntToStr(Length(Target)) +
          ' ' + Sha + #10;
      end;
    end;
  end;
  ListingRec := True;
end;

function KomoraHostListing(const Dir: string; var Err: string): string;
var
  Text: string;
begin
  KomoraHostListing := '';
  Err := '';
  Text := '';
  KwErr := '';
  if ListingRec(Dir, '', 1, Text) then
    KomoraHostListing := Text
  else
    Err := KwErr;
  KwErr := '';
end;

{ ---------- записувач ---------- }

type
  { Стан одного запису: TP-об'єкт на стеку, без купи й без конструктора. }
  TKw = object
  public
    S: TStream;
    Base: Int64;
    Total: QWord;
    NextFree: QWord;
    Gen: QWord;
    procedure Init;
    procedure Done;
    procedure Put(Block: QWord; const Data: AnsiString);
    procedure Flush;
    function Alloc(Blocks: QWord): QWord;
    function WriteObject(const Data: AnsiString; Kind: Byte): TKmBlockPtr;
    procedure WriteMerkle(const Leaves: array of TKmHash; DataBlocks: QWord;
      var TreeBlock: QWord; var Levels: LongWord; var Root: TKmHash);
    function WriteSmallFile(const Content: AnsiString; Kind: Byte; Exec: Boolean): TKmBlockPtr;
    function WriteBigFile(const Path: string; Size: Int64; Exec: Boolean): TKmBlockPtr;
    function WriteTree(const Dir: string; Depth: LongInt): TKmBlockPtr;
    function WriteIndex(const Keys: array of TKmHash; const Ptrs: array of TKmBlockPtr): TKmBlockPtr;
  end;

procedure TKw.Init;
begin
  S := nil;
  Base := 0;
  Total := 0;
  NextFree := KmFirstDataBlock;
  Gen := 1;
end;

procedure TKw.Done;
begin
  S := nil;
  Base := 0;
  Total := 0;
  NextFree := 0;
  Gen := 0;
end;

procedure TKw.Put(Block: QWord; const Data: AnsiString);
begin
  S.Position := Base + Int64(Block) * KmBlockSize;
  if Length(Data) > 0 then
    S.WriteBuffer(Data[1], Length(Data));
end;

procedure TKw.Flush;
var
  HS: THandleStream;
begin
  { Оператор is у режимі fpc недоступний: перевіряємо спадкування. }
  if S.InheritsFrom(THandleStream) then
  begin
    HS := THandleStream(S);
    FileFlush(HS.Handle);
  end;
end;

function TKw.Alloc(Blocks: QWord): QWord;
begin
  Alloc := 0;
  if (Blocks > Total) or (NextFree + Blocks > Total - KmTailReservedBlocks) then
  begin
    KwFail('недостатньо місця у розділі "Комори"');
    Exit;
  end;
  Alloc := NextFree;
  NextFree := NextFree + Blocks;
end;

{ Записати дані, добиті нулями до цілих блоків. }
function TKw.WriteObject(const Data: AnsiString; Kind: Byte): TKmBlockPtr;
var
  Blocks: QWord;
  Pad: AnsiString;
  At: QWord;
begin
  FillChar(WriteObject, SizeOf(WriteObject), 0);
  Blocks := (QWord(Length(Data)) + KmBlockSize - 1) div KmBlockSize;
  SetLength(Pad, Blocks * KmBlockSize);
  FillChar(Pad[1], Length(Pad), 0);
  Move(Data[1], Pad[1], Length(Data));
  At := Alloc(Blocks);
  if KwFailed then Exit;
  Put(At, Pad);
  WriteObject.Offset := At;
  WriteObject.Length := Length(Data);
  WriteObject.Kind := Kind;
  Sha256Buf(@Data[1], Length(Data), WriteObject.Hash);
  WriteObject.Birth := Gen;
end;

{ Рівні дерева хешів: див. docs/KOMORA-FORMAT.md. Leaves.Length = DataBlocks >= 2. }
procedure TKw.WriteMerkle(const Leaves: array of TKmHash; DataBlocks: QWord;
  var TreeBlock: QWord; var Levels: LongWord; var Root: TKmHash);
var
  Lvl: array of array of TKmHash;
  Cur, Next: array of TKmHash;
  I, J, Cnt, K: LongInt;
  TotalTree, At: QWord;
  Raw: AnsiString;
begin
  TreeBlock := 0;
  Levels := 0;
  FillChar(Root, SizeOf(Root), 0);
  SetLength(Cur, Length(Leaves));
  for I := 0 to High(Leaves) do
    Cur[I] := Leaves[I];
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
      K := Length(Cur) - J * KmHashFanout;
      if K > KmHashFanout then K := KmHashFanout;
      Sha256Buf(@Cur[J * KmHashFanout], K * KmHashSize, Next[J]);
    end;
    Cur := Next;
    Next := nil;
  end;
  if Length(Lvl) > KmMaxTreeLevels then
  begin
    KwFail('дерево хешів глибше за допустиме');
    Exit;
  end;
  Levels := Length(Lvl);
  TotalTree := 0;
  for I := 0 to High(Lvl) do
    TotalTree := TotalTree + (QWord(Length(Lvl[I])) + KmHashFanout - 1) div KmHashFanout;
  TreeBlock := Alloc(TotalTree);
  if KwFailed then Exit;
  At := TreeBlock;
  for I := 0 to High(Lvl) do
  begin
    Cnt := (Length(Lvl[I]) + KmHashFanout - 1) div KmHashFanout;
    SetLength(Raw, Cnt * KmBlockSize);
    FillChar(Raw[1], Length(Raw), 0);
    Move(Lvl[I][0], Raw[1], Length(Lvl[I]) * KmHashSize);
    Put(At, Raw);
    At := At + Cnt;
  end;
  Cur := Lvl[High(Lvl)];
  Sha256Buf(@Cur[0], Length(Cur) * KmHashSize, Root);
end;

function TKw.WriteSmallFile(const Content: AnsiString; Kind: Byte; Exec: Boolean): TKmBlockPtr;
var
  Fh: TKmFileHeader;
  Blk: AnsiString;
  At: QWord;
begin
  FillChar(WriteSmallFile, SizeOf(WriteSmallFile), 0);
  FillChar(Fh, SizeOf(Fh), 0);
  Move(KmFileMagic[0], Fh.Magic[0], 8);
  Fh.Size := Length(Content);
  Fh.Mode := Ord(Exec);
  Fh.Flags := KmPtrInline;
  SetLength(Blk, KmBlockSize);
  FillChar(Blk[1], KmBlockSize, 0);
  Move(Fh, Blk[1], KmFileHeaderSize);
  if Length(Content) > 0 then
    Move(Content[1], Blk[1 + KmFileHeaderSize], Length(Content));
  At := Alloc(1);
  if KwFailed then Exit;
  Put(At, Blk);
  WriteSmallFile.Offset := At;
  WriteSmallFile.Length := Length(Content);
  WriteSmallFile.Kind := Kind;
  WriteSmallFile.Flags := KmPtrInline;
  if Length(Content) > 0 then
    Sha256Buf(@Content[1], Length(Content), WriteSmallFile.Hash)
  else
    Sha256Buf(nil, 0, WriteSmallFile.Hash);
  WriteSmallFile.Birth := Gen;
end;

function TKw.WriteBigFile(const Path: string; Size: Int64; Exec: Boolean): TKmBlockPtr;
var
  F: TFileStream;
  DataBlocks, DataBlock, TreeBlock, At: QWord;
  Leaves: array of TKmHash;
  Buf: AnsiString;
  I: QWord;
  Left: Int64;
  N, Got, Rd: LongInt;
  Levels: LongWord;
  Root: TKmHash;
  Fh: TKmFileHeader;
  Blk: AnsiString;
  Ok: Boolean;
begin
  FillChar(WriteBigFile, SizeOf(WriteBigFile), 0);
  DataBlocks := (QWord(Size) + KmBlockSize - 1) div KmBlockSize;
  SetLength(Leaves, DataBlocks);
  DataBlock := Alloc(DataBlocks);
  if KwFailed then Exit;
  SetLength(Buf, KmBlockSize);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  Ok := True;
  S.Position := Base + Int64(DataBlock) * KmBlockSize;
  Left := Size;
  for I := 0 to DataBlocks - 1 do
  begin
    FillChar(Buf[1], KmBlockSize, 0);
    N := KmBlockSize;
    if Left < N then N := Left;
    Got := 0;
    while Got < N do
    begin
      Rd := F.Read(Buf[1 + Got], N - Got);
      if Rd <= 0 then
      begin
        KwFail('файл змінився під час читання: ' + Path);
        Ok := False;
        Break;
      end;
      Got := Got + Rd;
    end;
    if not Ok then Break;
    Left := Left - N;
    Sha256Buf(@Buf[1], KmBlockSize, Leaves[I]);
    S.WriteBuffer(Buf[1], KmBlockSize);
  end;
  if Ok and (F.Read(Buf[1], 1) <> 0) then
  begin
    KwFail('файл змінився під час читання: ' + Path);
    Ok := False;
  end;
  F.Free;
  if not Ok then Exit;
  if DataBlocks = 1 then
  begin
    TreeBlock := 0;
    Levels := 0;
    Root := Leaves[0];
  end
  else
  begin
    WriteMerkle(Leaves, DataBlocks, TreeBlock, Levels, Root);
    if KwFailed then Exit;
  end;
  FillChar(Fh, SizeOf(Fh), 0);
  Move(KmFileMagic[0], Fh.Magic[0], 8);
  Fh.Size := Size;
  Fh.Mode := Ord(Exec);
  Fh.Flags := KmPtrMerkle;
  Fh.DataBlock := DataBlock;
  Fh.DataBlocks := DataBlocks;
  Fh.TreeBlock := TreeBlock;
  Fh.TreeLevels := Levels;
  SetLength(Blk, KmBlockSize);
  FillChar(Blk[1], KmBlockSize, 0);
  Move(Fh, Blk[1], KmFileHeaderSize);
  At := Alloc(1);
  if KwFailed then Exit;
  Put(At, Blk);
  WriteBigFile.Offset := At;
  WriteBigFile.Length := Size;
  WriteBigFile.Kind := KmKindFile;
  WriteBigFile.Flags := KmPtrMerkle;
  WriteBigFile.Hash := Root;
  WriteBigFile.Birth := Gen;
end;

function TKw.WriteTree(const Dir: string; Depth: LongInt): TKmBlockPtr;
var
  Names: TNames;
  I: LongInt;
  P: string;
  St: TKwStat;
  Ents: array of TKmDirEntry;
  Hd: TKmDirHeader;
  Data: AnsiString;
  Target: string;
  Content: AnsiString;
  Fs: TFileStream;
  Child: TKmBlockPtr;
  Pad1: Byte;
begin
  FillChar(WriteTree, SizeOf(WriteTree), 0);
  if Depth > KmMaxPathDepth then
  begin
    KwFail('дерево глибше за ' + IntToStr(KmMaxPathDepth) + ' рівнів: ' + Dir);
    Exit;
  end;
  if not ListDir(Dir, Names) then Exit;
  SetLength(Ents, Length(Names));
  for I := 0 to High(Names) do
  begin
    if not CheckName(Names[I], Dir + '/' + Names[I]) then Exit;
    P := IncludeTrailingPathDelimiter(Dir) + Names[I];
    if not StatOf(P, St) then Exit;
    case St.Kind of
      KmKindDir:
        begin
          Child := WriteTree(P, Depth + 1);
          if KwFailed then Exit;
        end;
      KmKindFile:
        begin
          if St.Size > KwMaxFileSize then
          begin
            KwFail('файл більший за 4 ГіБ - 1: ' + P);
            Exit;
          end;
          if St.Size <= KmMaxInlineBytes then
          begin
            SetLength(Content, St.Size);
            if St.Size > 0 then
            begin
              Fs := TFileStream.Create(P, fmOpenRead or fmShareDenyNone);
              if (Fs.Read(Content[1], St.Size) <> St.Size) or (Fs.Read(Pad1, 1) <> 0) then
              begin
                Fs.Free;
                KwFail('файл змінився під час читання: ' + P);
                Exit;
              end;
              Fs.Free;
            end;
            Child := WriteSmallFile(Content, KmKindFile, St.Exec);
            if KwFailed then Exit;
          end
          else
          begin
            Child := WriteBigFile(P, St.Size, St.Exec);
            if KwFailed then Exit;
          end;
        end;
    else
      begin
        if not ReadLinkOf(P, Target) then Exit;
        Content := Target;
        Child := WriteSmallFile(Content, KmKindSymlink, False);
        if KwFailed then Exit;
      end;
    end;
    FillChar(Ents[I], SizeOf(Ents[I]), 0);
    Ents[I].Child := Child;
    Ents[I].Kind := St.Kind;
    Ents[I].Mode := Ord(St.Exec);
    Ents[I].NameLen := Length(Names[I]);
    Move(Names[I][1], Ents[I].Name[0], Length(Names[I]));
  end;
  FillChar(Hd, SizeOf(Hd), 0);
  Move(KmDirMagic[0], Hd.Magic[0], 8);
  Hd.Count := Length(Ents);
  SetLength(Data, KmDirHeaderSize + Length(Ents) * KmDirEntrySize);
  Move(Hd, Data[1], KmDirHeaderSize);
  for I := 0 to High(Ents) do
    Move(Ents[I], Data[1 + KmDirHeaderSize + I * KmDirEntrySize], KmDirEntrySize);
  WriteTree := WriteObject(Data, KmKindDir);
end;

function TKw.WriteIndex(const Keys: array of TKmHash; const Ptrs: array of TKmBlockPtr): TKmBlockPtr;
type
  TEnt = record Key: TKmHash; Ptr: TKmBlockPtr; end;
var
  Cur, Nxt: array of TEnt;
  I, J, Take: LongInt;
  Hd: TKmIndexHeader;
  Blk: AnsiString;
  Ent: TKmIndexEntry;
  P: TKmBlockPtr;
  Lvl: Byte;
begin
  FillChar(WriteIndex, SizeOf(WriteIndex), 0);
  if Length(Keys) = 0 then
    Exit;
  SetLength(Cur, Length(Keys));
  for I := 0 to High(Keys) do
  begin
    Cur[I].Key := Keys[I];
    Cur[I].Ptr := Ptrs[I];
  end;
  Lvl := 0;
  while True do
  begin
    SetLength(Nxt, 0);
    I := 0;
    while I < Length(Cur) do
    begin
      Take := Length(Cur) - I;
      if Take > KmIndexCapacity then Take := KmIndexCapacity;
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
      if KwFailed then Exit;
      P.Level := Lvl;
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
    if Lvl >= KmMaxIndexLevel then
    begin
      KwFail('індекс пакетів глибший за допустиме');
      Exit;
    end;
    Cur := Nxt;
    Inc(Lvl);
  end;
end;

function KomoraKeyFromHex(const Hex: string; var Key: TKmHash): Boolean;
var
  I, V: LongInt;
begin
  KomoraKeyFromHex := False;
  FillChar(Key, SizeOf(Key), 0);
  if Length(Hex) <> 64 then
    Exit;
  for I := 0 to 31 do
  begin
    V := StrToIntDef('$' + Copy(Hex, 1 + I * 2, 2), -1);
    if (V < 0) or (Pos('-', Copy(Hex, 1 + I * 2, 2)) > 0) or (Pos('+', Copy(Hex, 1 + I * 2, 2)) > 0) then
      Exit;
    Key[I] := V;
  end;
  KomoraKeyFromHex := True;
end;

{ Тіло форматування: спільний стан — W, решта параметрів виклику. }
function FormatBody(var W: TKw; Blocks: QWord; const Seed: string;
  const Pkgs: TKwPackages): Boolean;
var
  Order: array of LongInt;
  I, J, K: LongInt;
  Keys: array of TKmHash;
  Ptrs: array of TKmBlockPtr;
  Idx, Rg: TKmBlockPtr;
  Rec: TKmRingRecord;
  Data, Zero, Raw: AnsiString;
  Th: TKmTableHeader;
  Slot: TKmSlot;
  Id: TKmHash;
  SeedText: AnsiString;
  At: QWord;
  Lab: LongInt;
  Pos: QWord;
  Fp: TKmHash;
  LabBase: QWord;
  Pad: AnsiString;
begin
  FormatBody := False;

  { мітки спершу нулями: старого слота не лишається }
  SetLength(Zero, KmLabelBlocks * KmBlockSize);
  FillChar(Zero[1], Length(Zero), 0);
  W.Put(0, Zero);
  W.Put(KmLabelBlocks, Zero);
  W.Put(Blocks - 2 * KmLabelBlocks, Zero);
  W.Put(Blocks - KmLabelBlocks, Zero);

  { пакети за зростанням ключа }
  SetLength(Order, Length(Pkgs));
  for I := 0 to High(Order) do Order[I] := I;
  for I := 1 to High(Order) do
  begin
    K := Order[I];
    J := I - 1;
    while (J >= 0) and (CompareByte(Pkgs[K].Key[0], Pkgs[Order[J]].Key[0], 32) < 0) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := K;
  end;
  SetLength(Keys, Length(Pkgs));
  SetLength(Ptrs, Length(Pkgs));
  for I := 0 to High(Order) do
  begin
    if not DirectoryExists(Pkgs[Order[I]].Dir) then
    begin
      KwFail('нема теки пакета: ' + Pkgs[Order[I]].Dir);
      Exit;
    end;
    Keys[I] := Pkgs[Order[I]].Key;
    Ptrs[I] := W.WriteTree(Pkgs[Order[I]].Dir, 1);
    if KwFailed then Exit;
  end;
  Idx := W.WriteIndex(Keys, Ptrs);
  if KwFailed then Exit;

  { кільця: одне, покоління 1 }
  FillChar(Rec, SizeOf(Rec), 0);
  Rec.Generation := 1;
  Rec.IndexRoot := Idx;
  Move('install'[1], Rec.Name[0], 7);
  SetLength(Data, KmRingRecordSize);
  Move(Rec, Data[1], KmRingRecordSize);
  SetLength(Pad, KmBlockSize);
  FillChar(Pad[1], KmBlockSize, 0);
  Move(Data[1], Pad[1], KmRingRecordSize);
  At := W.Alloc(1);
  if KwFailed then Exit;
  W.Put(At, Pad);
  Sha256Buf(@Pad[1], KmBlockSize, Id);     { корінь Меркла одного блока = SHA-256 блока }
  FillChar(Th, SizeOf(Th), 0);
  Move(KmTableMagic[0], Th.Magic[0], 8);
  Th.RecordSize := KmRingRecordSize;
  Th.RecordCount := 1;
  KmRingFingerprint(Fp);
  Th.TypeFingerprint := Fp;
  Th.DataBlock := At;
  Th.DataBlocks := 1;
  SetLength(Raw, KmBlockSize);
  FillChar(Raw[1], KmBlockSize, 0);
  Move(Th, Raw[1], SizeOf(Th));
  Pos := W.Alloc(1);
  if KwFailed then Exit;
  W.Put(Pos, Raw);
  FillChar(Rg, SizeOf(Rg), 0);
  Rg.Offset := Pos;
  Rg.Length := KmRingRecordSize;
  Rg.Kind := KmKindRings;
  Rg.Flags := KmPtrMerkle;
  Rg.Hash := Id;
  Rg.Birth := 1;

  FillChar(Slot, SizeOf(Slot), 0);
  Move(KmSlotMagic[0], Slot.Magic[0], 8);
  Slot.Version := KmFormatVersion;
  Slot.BlockShift := KmBlockShift;
  Slot.Generation := 1;
  Slot.TotalBlocks := Blocks;
  Slot.NextFree := W.NextFree;
  Slot.IndexRoot := Idx;
  Slot.RingsRoot := Rg;
  SeedText := 'komora-volume-id/' + Seed;
  Sha256Buf(@SeedText[1], Length(SeedText), Id);
  Move(Id[0], Slot.VolumeId[0], 16);
  Sha256Buf(@Slot, 480, Slot.Hash);
  SetLength(Raw, KmSlotSize);
  Move(Slot, Raw[1], KmSlotSize);

  W.Flush;
  for Lab := 0 to 1 do
  begin
    if Lab = 0 then LabBase := 0 else LabBase := KmLabelBlocks;
    W.S.Position := W.Base + Int64(LabBase) * KmBlockSize + 1 * KmSlotSize;
    W.S.WriteBuffer(Raw[1], KmSlotSize);
  end;
  W.Flush;
  for Lab := 2 to 3 do
  begin
    if Lab = 2 then LabBase := Blocks - 2 * KmLabelBlocks else LabBase := Blocks - KmLabelBlocks;
    W.S.Position := W.Base + Int64(LabBase) * KmBlockSize + 1 * KmSlotSize;
    W.S.WriteBuffer(Raw[1], KmSlotSize);
  end;
  W.Flush;
  FormatBody := True;
end;

function KomoraFormat(S: TStream; Base: Int64; Blocks: QWord; const Seed: string;
  const Pkgs: TKwPackages; var Err: string): Boolean;
var
  W: TKw;
  I, J: LongInt;
begin
  KomoraFormat := False;
  Err := '';
  if (S = nil) or (Base < 0) or (Blocks < KmMinTotalBlocks) then
  begin
    Err := 'розділ замалий для "Комори" (мінімум ' + IntToStr(KmMinTotalBlocks) + ' блоків по 4 КіБ)';
    Exit;
  end;
  for I := 0 to High(Pkgs) do
    for J := I + 1 to High(Pkgs) do
      if CompareByte(Pkgs[I].Key[0], Pkgs[J].Key[0], 32) = 0 then
      begin
        Err := 'двічі той самий ключ пакета';
        Exit;
      end;
  W.Init;
  W.S := S;
  W.Base := Base;
  W.Total := Blocks;
  W.NextFree := KmFirstDataBlock;
  W.Gen := 1;
  KwErr := '';
  if FormatBody(W, Blocks, Seed, Pkgs) then
    KomoraFormat := True
  else
    Err := KwErr;
  W.Done;
  KwErr := '';
end;

{ ---------- перевірка ---------- }

type
  TStreamCtx = record
    S: TStream;
    Base: Int64;
  end;
  PStreamCtx = ^TStreamCtx;

function StreamRead(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
var
  C: PStreamCtx;
begin
  StreamRead := False;
  C := PStreamCtx(Ctx);
  C^.S.Position := C^.Base + Int64(Block) * KmBlockSize;
  StreamRead := C^.S.Read(Buf^, KmBlockSize) = KmBlockSize;
end;

function KomoraVerify(S: TStream; Base: Int64; Blocks: QWord; const Pkgs: TKwPackages;
  var Generation: QWord; var Err: string): Boolean;
var
  V: TKmVolume;
  Ctx: TStreamCtx;
  Rc: LongInt;
  Got, Want, Listing, E2: string;
  Order: array of LongInt;
  I, J, K: LongInt;
  RingN: QWord;
  Hex: string;
  B: LongInt;
begin
  KomoraVerify := False;
  Err := '';
  Generation := 0;
  Ctx.S := S;
  Ctx.Base := Base;
  Rc := KmOpen(V, @StreamRead, @Ctx, Blocks);
  if Rc <> KmOk then
  begin
    Err := 'читач не відкрив том: ' + StrPas(KmErrorName(Rc));
    Exit;
  end;
  Generation := V.Slot.Generation;
  Rc := KmRingCount(V, RingN);
  if Rc <> KmOk then
  begin
    Err := 'кільця не читаються: ' + StrPas(KmErrorName(Rc));
    Exit;
  end;
  WalkErr := KmOk;
  Got := WalkIndex(V);
  if WalkErr <> KmOk then
  begin
    Err := 'читач не пройшов дерево: ' + StrPas(KmErrorName(WalkErr));
    Exit;
  end;
  SetLength(Order, Length(Pkgs));
  for I := 0 to High(Order) do Order[I] := I;
  for I := 1 to High(Order) do
  begin
    K := Order[I];
    J := I - 1;
    while (J >= 0) and (CompareByte(Pkgs[K].Key[0], Pkgs[Order[J]].Key[0], 32) < 0) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := K;
  end;
  Want := '';
  for I := 0 to High(Order) do
  begin
    Hex := '';
    for B := 0 to 31 do
      Hex := Hex + LowerCase(IntToHex(Pkgs[Order[I]].Key[B], 2));
    E2 := '';
    Listing := KomoraHostListing(Pkgs[Order[I]].Dir, E2);
    if E2 <> '' then
    begin
      Err := 'вихідну теку не вдалося прочитати для звірки: ' + E2;
      Exit;
    end;
    Want := Want + 'pkg ' + Hex + #10 + Listing;
  end;
  if Got <> Want then
  begin
    Err := 'вміст тому не збігається з вихідними теками';
    Exit;
  end;
  KomoraVerify := True;
end;

end.
