{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  wsm_komora_write: потоковий записувач тому "Комори" на хост╕ (ADR 0044, P2).

  Бере к╕лька пакет╕в (ключ ╕ тека на хост╕) й формату╓ область TStream (файл-образ
  з в╕дступом Base) у том "Комори" першого покол╕ння: кожен файл чита╓ться потоком
  ╕ не трима╓ться в пам'ят╕ ц╕лком (у пам'ят╕ лише хеш╕ листк╕в, 32 байти на 4 К╕Б).
  Результат детерм╕нований: ╕мена за зростанням байт╕в, без часових м╕ток, б╕т
  виконання лише з режиму власника.

  Межа безпеки: модуль пише лише у переданий пот╕к ╕ не в╕дкрива╓ пристро╖в; шлях
  образу в╕дхиля╓ викликач (wsm_komora_image). Вих╕дн╕ дерева читаються через
  lstat: символьн╕ посилання не розкриваються, пристро╖, сокети й канали
  в╕дхиляються.

  П╕сля запису KomoraVerify в╕дкрива╓ ТОЙ САМИЙ пот╕к читачем wsm_komora_read ╕
  зв╕ря╓ кожен пакет з вих╕дною текою (╕мена, види, режими, розм╕ри, SHA-256).

  Не робить: оновлення наявного тому (лише форматування з нуля), транзакц╕╖
  ядра (P4), збирання см╕ття (P5). Публ╕кац╕я покол╕ння: дан╕, flush, м╕тки L0
  ╕ L1, flush, м╕тки L2 ╕ L3, flush; доведення ст╕йкост╕ ця посл╕довн╕сть не да╓
  (NOT_VERIFIED, ADR 0044).
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_komora_write;

interface

uses
  SysUtils, Classes, wsm_sha256, wsm_komora_types, wsm_komora_read;

const
  KwMaxFileSize = High(LongWord);        { Length вказ╕вника u32 }
  KwMaxDirEntries = 100000;

type
  TKwPackage = record
    Key: TKmHash;
    Dir: string;
  end;
  TKwPackages = array of TKwPackage;

{ 64 hex-л╕тери в ключ. }
function KomoraKeyFromHex(const Hex: string; out Key: TKmHash): Boolean;

{ Сформувати том у [Base, Base + Blocks*4096) потоку. Пише спершу нул╕ в м╕тки. }
function KomoraFormat(S: TStream; Base: Int64; Blocks: QWord; const Seed: string;
  const Pkgs: TKwPackages; out Err: string): Boolean;

{ В╕дкрити том читачем ╕ зв╕рити з вих╕дними теками. }
function KomoraVerify(S: TStream; Base: Int64; Blocks: QWord; const Pkgs: TKwPackages;
  out Generation: QWord; out Err: string): Boolean;

{ Еталонний перел╕к теки (той самий формат, що й у wsm_komora_walk). }
function KomoraHostListing(const Dir: string; out Err: string): string;

implementation

uses
  BaseUnix, wsm_komora_walk;

type
  EKw = class(Exception);
  TNames = array of string;

{ ---------- обх╕д теки на хост╕ ---------- }

function ByteCompare(const A, B: string): Integer;
var
  M: Integer;
begin
  M := Length(A);
  if Length(B) < M then M := Length(B);
  if M > 0 then
    Result := CompareByte(A[1], B[1], M)
  else
    Result := 0;
  if Result = 0 then
    Result := Length(A) - Length(B);
end;

procedure SortNames(var N: array of string);
var
  I, J: Integer;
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

procedure CheckName(const Name, Where: string);
begin
  if (Length(Name) < 1) or (Length(Name) > KmMaxNameLen) then
    raise EKw.Create('╕м''я довшe за ' + IntToStr(KmMaxNameLen) + ' байт╕в або порожн╓: ' + Where);
  if (Pos('/', Name) > 0) or (Pos(#0, Name) > 0) or (Name = '.') or (Name = '..') then
    raise EKw.Create('недопустиме ╕м''я: ' + Where);
end;

{ ╤мена в тец╕ за зростанням байт╕в (без . ╕ ..). }
procedure ListDir(const Path: string; out Names: TNames);
var
  Sr: TSearchRec;
  L: array of string;
  N: Integer;
begin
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
          raise EKw.Create('у тец╕ забагато запис╕в: ' + Path);
        end;
      end;
    until FindNext(Sr) <> 0;
    FindClose(Sr);
  end;
  SortNames(L);
  Names := L;
end;

type
  TKwStat = record
    Kind: Byte;       { KmKindDir, KmKindFile, KmKindSymlink }
    Size: Int64;
    Exec: Boolean;
  end;

function StatOf(const Path: string): TKwStat;
var
  St: Stat;
begin
  if fpLstat(PChar(Path), St) <> 0 then
    raise EKw.Create('не вдалося прочитати: ' + Path);
  Result.Size := St.st_size;
  Result.Exec := False;
  if fpS_ISDIR(St.st_mode) then
    Result.Kind := KmKindDir
  else if fpS_ISREG(St.st_mode) then
  begin
    Result.Kind := KmKindFile;
    Result.Exec := (St.st_mode and S_IXUSR) <> 0;
  end
  else if fpS_ISLNK(St.st_mode) then
    Result.Kind := KmKindSymlink
  else
    raise EKw.Create('тип файла не п╕дтриму╓ться (лише звичайн╕ файли, теки, символьн╕ посилання): ' + Path);
end;

function ReadLinkOf(const Path: string): string;
begin
  Result := fpReadLink(Path);
  if Result = '' then
    raise EKw.Create('не вдалося прочитати символьне посилання: ' + Path);
  if Length(Result) > KmMaxInlineSymlink then
    raise EKw.Create('ц╕ль символьного посилання довша за ' + IntToStr(KmMaxInlineSymlink) + ': ' + Path);
end;

function HashFile(const Path: string; Size: Int64): string;
var
  F: TFileStream;
  C: TSha256Ctx;
  D: TSha256Digest;
  Buf: array[0..65535] of Byte;
  N: Integer;
  Left: Int64;
  I: Integer;
begin
  Result := '';
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    Sha256Init(C);
    Left := Size;
    while Left > 0 do
    begin
      N := F.Read(Buf[0], SizeOf(Buf));
      if N <= 0 then
        raise EKw.Create('файл зм╕нився п╕д час читання: ' + Path);
      if N > Left then
        raise EKw.Create('файл зм╕нився п╕д час читання: ' + Path);
      Sha256Update(C, @Buf[0], N);
      Left := Left - N;
    end;
    if F.Read(Buf[0], 1) <> 0 then
      raise EKw.Create('файл зм╕нився п╕д час читання: ' + Path);
    Sha256Final(C, D);
    for I := 0 to 31 do
      Result := Result + LowerCase(IntToHex(D[I], 2));
  finally
    F.Free;
  end;
end;

procedure ListingRec(const Dir, Prefix: string; Depth: Integer; var Out_: string);
var
  Names: TNames;
  I: Integer;
  P, KindName: string;
  St: TKwStat;
  Sha: string;
  Target: string;
  D: TSha256Digest;
  J: Integer;
begin
  if Depth > KmMaxPathDepth then
    raise EKw.Create('дерево глибше за ' + IntToStr(KmMaxPathDepth) + ' р╕вн╕в: ' + Dir);
  ListDir(Dir, Names);
  for I := 0 to High(Names) do
  begin
    CheckName(Names[I], Dir + '/' + Names[I]);
    P := IncludeTrailingPathDelimiter(Dir) + Names[I];
    St := StatOf(P);
    case St.Kind of
      KmKindDir:
        begin
          Out_ := Out_ + Prefix + Names[I] + ' dir 0 0 -'#10;
          ListingRec(P, Prefix + Names[I] + '/', Depth + 1, Out_);
        end;
      KmKindFile:
        begin
          if St.Size > KwMaxFileSize then
            raise EKw.Create('файл б╕льший за 4 Г╕Б - 1: ' + P);
          Sha := HashFile(P, St.Size);
          Out_ := Out_ + Prefix + Names[I] + ' file ' + IntToStr(Ord(St.Exec)) + ' ' +
            IntToStr(St.Size) + ' ' + Sha + #10;
        end;
    else
      begin
        Target := ReadLinkOf(P);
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
end;

function KomoraHostListing(const Dir: string; out Err: string): string;
begin
  Result := '';
  Err := '';
  try
    ListingRec(Dir, '', 1, Result);
  except
    on E: Exception do
    begin
      Err := E.Message;
      Result := '';
    end;
  end;
end;

{ ---------- записувач ---------- }

type
  TKw = class
  public
    S: TStream;
    Base: Int64;
    Total: QWord;
    NextFree: QWord;
    Gen: QWord;
    procedure Put(Block: QWord; const Data: AnsiString);
    procedure Flush;
    function Alloc(Blocks: QWord): QWord;
    function WriteObject(const Data: AnsiString; Kind: Byte): TKmBlockPtr;
    procedure WriteMerkle(const Leaves: array of TKmHash; DataBlocks: QWord;
      out TreeBlock: QWord; out Levels: LongWord; out Root: TKmHash);
    function WriteSmallFile(const Content: AnsiString; Kind: Byte; Exec: Boolean): TKmBlockPtr;
    function WriteBigFile(const Path: string; Size: Int64; Exec: Boolean): TKmBlockPtr;
    function WriteTree(const Dir: string; Depth: Integer): TKmBlockPtr;
    function WriteIndex(const Keys: array of TKmHash; const Ptrs: array of TKmBlockPtr): TKmBlockPtr;
  end;

procedure TKw.Put(Block: QWord; const Data: AnsiString);
begin
  S.Position := Base + Int64(Block) * KmBlockSize;
  if Length(Data) > 0 then
    S.WriteBuffer(Data[1], Length(Data));
end;

procedure TKw.Flush;
begin
  if S is THandleStream then
    FileFlush(THandleStream(S).Handle);
end;

function TKw.Alloc(Blocks: QWord): QWord;
begin
  Result := NextFree;
  if (Blocks > Total) or (NextFree + Blocks > Total - KmTailReservedBlocks) then
    raise EKw.Create('недостатньо м╕сця у розд╕л╕ "Комори"');
  NextFree := NextFree + Blocks;
end;

{ Записати дан╕, добит╕ нулями до ц╕лих блок╕в. }
function TKw.WriteObject(const Data: AnsiString; Kind: Byte): TKmBlockPtr;
var
  Blocks: QWord;
  Pad: AnsiString;
  At: QWord;
begin
  FillChar(Result, SizeOf(Result), 0);
  Blocks := (QWord(Length(Data)) + KmBlockSize - 1) div KmBlockSize;
  SetLength(Pad, Blocks * KmBlockSize);
  FillChar(Pad[1], Length(Pad), 0);
  Move(Data[1], Pad[1], Length(Data));
  At := Alloc(Blocks);
  Put(At, Pad);
  Result.Offset := At;
  Result.Length := Length(Data);
  Result.Kind := Kind;
  Sha256Buf(@Data[1], Length(Data), Result.Hash);
  Result.Birth := Gen;
end;

{ Р╕вн╕ дерева хеш╕в: див. docs/KOMORA-FORMAT.md. Leaves.Length = DataBlocks >= 2. }
procedure TKw.WriteMerkle(const Leaves: array of TKmHash; DataBlocks: QWord;
  out TreeBlock: QWord; out Levels: LongWord; out Root: TKmHash);
var
  Lvl: array of array of TKmHash;
  Cur, Next: array of TKmHash;
  I, J, Cnt, K: Integer;
  TotalTree, At: QWord;
  Raw: AnsiString;
begin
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
    raise EKw.Create('дерево хеш╕в глибше за допустиме');
  Levels := Length(Lvl);
  TotalTree := 0;
  for I := 0 to High(Lvl) do
    TotalTree := TotalTree + (QWord(Length(Lvl[I])) + KmHashFanout - 1) div KmHashFanout;
  TreeBlock := Alloc(TotalTree);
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
  Put(At, Blk);
  FillChar(Result, SizeOf(Result), 0);
  Result.Offset := At;
  Result.Length := Length(Content);
  Result.Kind := Kind;
  Result.Flags := KmPtrInline;
  if Length(Content) > 0 then
    Sha256Buf(@Content[1], Length(Content), Result.Hash)
  else
    Sha256Buf(nil, 0, Result.Hash);
  Result.Birth := Gen;
end;

function TKw.WriteBigFile(const Path: string; Size: Int64; Exec: Boolean): TKmBlockPtr;
var
  F: TFileStream;
  DataBlocks, DataBlock, TreeBlock, At: QWord;
  Leaves: array of TKmHash;
  Buf: AnsiString;
  I: QWord;
  Left: Int64;
  N, Got, Rd: Integer;
  Levels: LongWord;
  Root: TKmHash;
  Fh: TKmFileHeader;
  Blk: AnsiString;
begin
  DataBlocks := (QWord(Size) + KmBlockSize - 1) div KmBlockSize;
  SetLength(Leaves, DataBlocks);
  DataBlock := Alloc(DataBlocks);
  SetLength(Buf, KmBlockSize);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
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
          raise EKw.Create('файл зм╕нився п╕д час читання: ' + Path);
        Got := Got + Rd;
      end;
      Left := Left - N;
      Sha256Buf(@Buf[1], KmBlockSize, Leaves[I]);
      S.WriteBuffer(Buf[1], KmBlockSize);
    end;
    if F.Read(Buf[1], 1) <> 0 then
      raise EKw.Create('файл зм╕нився п╕д час читання: ' + Path);
  finally
    F.Free;
  end;
  if DataBlocks = 1 then
  begin
    TreeBlock := 0;
    Levels := 0;
    Root := Leaves[0];
  end
  else
    WriteMerkle(Leaves, DataBlocks, TreeBlock, Levels, Root);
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
  Put(At, Blk);
  FillChar(Result, SizeOf(Result), 0);
  Result.Offset := At;
  Result.Length := Size;
  Result.Kind := KmKindFile;
  Result.Flags := KmPtrMerkle;
  Result.Hash := Root;
  Result.Birth := Gen;
end;

function TKw.WriteTree(const Dir: string; Depth: Integer): TKmBlockPtr;
var
  Names: TNames;
  I: Integer;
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
  if Depth > KmMaxPathDepth then
    raise EKw.Create('дерево глибше за ' + IntToStr(KmMaxPathDepth) + ' р╕вн╕в: ' + Dir);
  ListDir(Dir, Names);
  SetLength(Ents, Length(Names));
  for I := 0 to High(Names) do
  begin
    CheckName(Names[I], Dir + '/' + Names[I]);
    P := IncludeTrailingPathDelimiter(Dir) + Names[I];
    St := StatOf(P);
    case St.Kind of
      KmKindDir:
        Child := WriteTree(P, Depth + 1);
      KmKindFile:
        begin
          if St.Size > KwMaxFileSize then
            raise EKw.Create('файл б╕льший за 4 Г╕Б - 1: ' + P);
          if St.Size <= KmMaxInlineBytes then
          begin
            SetLength(Content, St.Size);
            if St.Size > 0 then
            begin
              Fs := TFileStream.Create(P, fmOpenRead or fmShareDenyNone);
              try
                if Fs.Read(Content[1], St.Size) <> St.Size then
                  raise EKw.Create('файл зм╕нився п╕д час читання: ' + P);
                if Fs.Read(Pad1, 1) <> 0 then
                  raise EKw.Create('файл зм╕нився п╕д час читання: ' + P);
              finally
                Fs.Free;
              end;
            end;
            Child := WriteSmallFile(Content, KmKindFile, St.Exec);
          end
          else
            Child := WriteBigFile(P, St.Size, St.Exec);
        end;
    else
      begin
        Target := ReadLinkOf(P);
        Content := Target;
        Child := WriteSmallFile(Content, KmKindSymlink, False);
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
  Result := WriteObject(Data, KmKindDir);
end;

function TKw.WriteIndex(const Keys: array of TKmHash; const Ptrs: array of TKmBlockPtr): TKmBlockPtr;
type
  TEnt = record Key: TKmHash; Ptr: TKmBlockPtr; end;
var
  Cur, Nxt: array of TEnt;
  I, J, Take: Integer;
  Hd: TKmIndexHeader;
  Blk: AnsiString;
  Ent: TKmIndexEntry;
  P: TKmBlockPtr;
  Lvl: Byte;
begin
  FillChar(Result, SizeOf(Result), 0);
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
      P.Level := Lvl;
      SetLength(Nxt, Length(Nxt) + 1);
      Nxt[High(Nxt)].Key := Cur[I].Key;
      Nxt[High(Nxt)].Ptr := P;
      Inc(I, Take);
    end;
    if Length(Nxt) = 1 then
    begin
      Result := Nxt[0].Ptr;
      Exit;
    end;
    if Lvl >= KmMaxIndexLevel then
      raise EKw.Create('╕ндекс пакет╕в глибший за допустиме');
    Cur := Nxt;
    Inc(Lvl);
  end;
end;

function KomoraKeyFromHex(const Hex: string; out Key: TKmHash): Boolean;
var
  I, V: Integer;
begin
  Result := False;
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
  Result := True;
end;

function KomoraFormat(S: TStream; Base: Int64; Blocks: QWord; const Seed: string;
  const Pkgs: TKwPackages; out Err: string): Boolean;
var
  W: TKw;
  Order: array of Integer;
  I, J, K: Integer;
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
  Lab: Integer;
  Pos: QWord;
  Fp: TKmHash;
  LabBase: QWord;
  Pad: AnsiString;
begin
  Result := False;
  Err := '';
  if (S = nil) or (Base < 0) or (Blocks < KmMinTotalBlocks) then
  begin
    Err := 'розд╕л замалий для "Комори" (м╕н╕мум ' + IntToStr(KmMinTotalBlocks) + ' блок╕в по 4 К╕Б)';
    Exit;
  end;
  for I := 0 to High(Pkgs) do
    for J := I + 1 to High(Pkgs) do
      if CompareByte(Pkgs[I].Key[0], Pkgs[J].Key[0], 32) = 0 then
      begin
        Err := 'дв╕ч╕ той самий ключ пакета';
        Exit;
      end;
  W := TKw.Create;
  try
    W.S := S;
    W.Base := Base;
    W.Total := Blocks;
    W.NextFree := KmFirstDataBlock;
    W.Gen := 1;
    try
      { м╕тки спершу нулями: старого слота не лиша╓ться }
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
          raise EKw.Create('нема теки пакета: ' + Pkgs[Order[I]].Dir);
        Keys[I] := Pkgs[Order[I]].Key;
        Ptrs[I] := W.WriteTree(Pkgs[Order[I]].Dir, 1);
      end;
      Idx := W.WriteIndex(Keys, Ptrs);

      { к╕льця: одне, покол╕ння 1 }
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
      W.Put(At, Pad);
      Sha256Buf(@Pad[1], KmBlockSize, Id);     { кор╕нь Меркла одного блока = SHA-256 блока }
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
        S.Position := Base + Int64(LabBase) * KmBlockSize + 1 * KmSlotSize;
        S.WriteBuffer(Raw[1], KmSlotSize);
      end;
      W.Flush;
      for Lab := 2 to 3 do
      begin
        if Lab = 2 then LabBase := Blocks - 2 * KmLabelBlocks else LabBase := Blocks - KmLabelBlocks;
        S.Position := Base + Int64(LabBase) * KmBlockSize + 1 * KmSlotSize;
        S.WriteBuffer(Raw[1], KmSlotSize);
      end;
      W.Flush;
    except
      on E: Exception do
      begin
        Err := E.Message;
        Exit;
      end;
    end;
  finally
    W.Free;
  end;
  Result := True;
end;

{ ---------- перев╕рка ---------- }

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
  Result := False;
  C := PStreamCtx(Ctx);
  try
    C^.S.Position := C^.Base + Int64(Block) * KmBlockSize;
    Result := C^.S.Read(Buf^, KmBlockSize) = KmBlockSize;
  except
    Result := False;
  end;
end;

function KomoraVerify(S: TStream; Base: Int64; Blocks: QWord; const Pkgs: TKwPackages;
  out Generation: QWord; out Err: string): Boolean;
var
  V: TKmVolume;
  Ctx: TStreamCtx;
  Rc: Integer;
  Got, Want, Listing, E2: string;
  Order: array of Integer;
  I, J, K: Integer;
  RingN: QWord;
  Hex: string;
  B: Integer;
begin
  Result := False;
  Err := '';
  Generation := 0;
  Ctx.S := S;
  Ctx.Base := Base;
  Rc := KmOpen(V, @StreamRead, @Ctx, Blocks);
  if Rc <> KmOk then
  begin
    Err := 'читач не в╕дкрив том: ' + StrPas(KmErrorName(Rc));
    Exit;
  end;
  Generation := V.Slot.Generation;
  Rc := KmRingCount(V, RingN);
  if Rc <> KmOk then
  begin
    Err := 'к╕льця не читаються: ' + StrPas(KmErrorName(Rc));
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
    Listing := KomoraHostListing(Pkgs[Order[I]].Dir, E2);
    if E2 <> '' then
    begin
      Err := 'вих╕дну теку не вдалося прочитати для зв╕рки: ' + E2;
      Exit;
    end;
    Want := Want + 'pkg ' + Hex + #10 + Listing;
  end;
  if Got <> Want then
  begin
    Err := 'вм╕ст тому не зб╕га╓ться з вих╕дними теками';
    Exit;
  end;
  Result := True;
end;

end.
