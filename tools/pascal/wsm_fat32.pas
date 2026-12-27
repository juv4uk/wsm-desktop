{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  FAT32 для ESP (#1653, зріз 2): форматування області потоку й запис дерева файлів,
  та незалежне читання назад із перевіркою структури.

  Чому FAT: розділ ESP читає прошивка UEFI, формат задано стандартом, ми його не
  вибираємо. Власна ФС для /bazar це інша справа (#1328).

  Межа безпеки: модуль працює лише з TStream і сам нічого не відкриває, окрім
  вихідних файлів для копіювання. Потік-ціль створює викликач (файл-образ або
  пам'ять), блочні пристрої сюди не потрапляють.

  Що вміє: FAT32 з 512-байтовими секторами, 2 копії FAT, FSInfo, резервний завантажувальний
  сектор, каталоги, довгі імена (LFN) з псевдонімами ~N, фіксований час 1980-01-01
  і ідентифікатор тому із вхідних даних, тож однакові входи дають однакові байти.
  Не вміє: FAT12/16, видалення, зміну наявної ФС, часові мітки з вхідних даних.
  Мінімум 65525 кластерів (інакше це за стандартом уже не FAT32): ESP не менше ~33 МіБ.
}
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

unit wsm_fat32;

interface

uses
  SysUtils, Classes;

const
  FatSectorSize = 512;
  FatMinClusters = 65525;
  FatMaxFiles = 4096;
  FatMaxDepth = 16;
  FatMaxFileBytes = Int64(512) * 1024 * 1024;

type
  { Path: 'EFI/BOOT/BOOTX64.EFI' (роздільник /); SourceFile: звичайний файл на хості. }
  TFatSource = record
    Path: string;
    SourceFile: string;
  end;
  TFatSources = array of TFatSource;

  TFatListing = record
    Path: string;
    Size: LongWord;
    Sha256: string;
    IsDir: Boolean;
  end;
  TFatListings = array of TFatListing;

function FatValidPath(const Path: string; out Err: string): Boolean;

{ Форматує область [Base, Base + Sectors*512) і записує файли. }
function FatFormat(S: TStream; Base: Int64; Sectors: QWord; const VolLabel: string;
  VolumeId: LongWord; const Sources: TFatSources; out Err: string): Boolean;

{ Читає назад і перевіряє всю структуру; повертає перелік файлів і тек із SHA-256. }
function FatVerify(S: TStream; Base: Int64; Sectors: QWord; out Listing: TFatListings;
  out VolumeId: LongWord; out Err: string): Boolean;

implementation

uses
  bazar_sha256;

const
  ReservedSectors = 32;
  FsInfoSector = 1;
  BackupBootSector = 6;
  FatCount = 2;
  EndOfChain = LongWord($0FFFFFFF);
  BadCluster = LongWord($0FFFFFF7);
  DosDate1980 = $0021;           { 1980-01-01 }
  ShortChars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ$%''-_@~!(){}^#&';

type
  TNode = record
    Name: string;                { довге ім'я }
    IsDir: Boolean;
    Parent: LongInt;
    Short: string;               { 11 символів, 8+3 }
    NeedsLfn: Boolean;
    FirstCluster: LongWord;
    Size: LongWord;
    ClusterCount: LongWord;
    Source: string;
  end;
  TNodes = array of TNode;
  TLongWords = array of LongWord;

procedure Put16(var B: TBytes; Pos: SizeInt; V: Word);
begin
  B[Pos] := V and $FF;
  B[Pos + 1] := V shr 8;
end;

procedure Put32(var B: TBytes; Pos: SizeInt; V: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 3 do
    B[Pos + I] := (V shr (8 * I)) and $FF;
end;

function Get16(const B: TBytes; Pos: SizeInt): Word;
begin
  Result := B[Pos] or (Word(B[Pos + 1]) shl 8);
end;

function Get32(const B: TBytes; Pos: SizeInt): LongWord;
var
  I: LongInt;
begin
  Result := 0;
  for I := 3 downto 0 do
    Result := (Result shl 8) or B[Pos + I];
end;

function IsShortChar(C: Char): Boolean;
begin
  Result := Pos(C, ShortChars) > 0;
end;

function ValidComponent(const N: string; out Err: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  Err := '';
  if (N = '') or (Length(N) > 255) then
    Err := 'ім''я має бути 1..255 символів'
  else if (N = '.') or (N = '..') then
    Err := 'ім''я . і .. заборонені'
  else if (N[Length(N)] = ' ') or (N[Length(N)] = '.') or (N[1] = ' ') then
    Err := 'ім''я не може починатися з пробілу або закінчуватися пробілом чи крапкою'
  else
  begin
    for I := 1 to Length(N) do
      if (Ord(N[I]) < 32) or (Ord(N[I]) > 126) or (Pos(N[I], '\/:*?"<>|') > 0) then
      begin
        Err := 'недопустимий символ в імені: ' + N;
        Exit;
      end;
    Result := True;
  end;
end;

function SplitPath(const Path: string; out Parts: array of string; out Count: LongInt;
  out Err: string): Boolean;
var
  I, Start: LongInt;
  Piece: string;
begin
  Result := False;
  Count := 0;
  Err := '';
  if (Path = '') or (Path[1] = '/') or (Path[Length(Path)] = '/') then
  begin
    Err := 'шлях має бути відносним і не закінчуватися на /: ' + Path;
    Exit;
  end;
  Start := 1;
  for I := 1 to Length(Path) + 1 do
    if (I > Length(Path)) or (Path[I] = '/') then
    begin
      Piece := Copy(Path, Start, I - Start);
      if not ValidComponent(Piece, Err) then
      begin
        Err := Path + ': ' + Err;
        Exit;
      end;
      if Count > High(Parts) then
      begin
        Err := Path + ': занадто глибоко (більше ' + IntToStr(FatMaxDepth) + ')';
        Exit;
      end;
      Parts[Count] := Piece;
      Inc(Count);
      Start := I + 1;
    end;
  Result := True;
end;

function FatValidPath(const Path: string; out Err: string): Boolean;
var
  Parts: array[0..FatMaxDepth - 1] of string;
  N: LongInt;
begin
  Result := SplitPath(Path, Parts, N, Err);
end;

{ ---- короткі імена ---- }

function NaturalShort(const Name: string; out Short: string): Boolean;
var
  DotAt, I: LongInt;
  Base, Ext: string;
begin
  Result := False;
  Short := '';
  if Pos('.', Name) > 0 then
  begin
    DotAt := Pos('.', Name);
    if (DotAt = 1) or (Pos('.', Copy(Name, DotAt + 1, Length(Name))) > 0) then
      Exit;
    Base := Copy(Name, 1, DotAt - 1);
    Ext := Copy(Name, DotAt + 1, Length(Name));
  end
  else
  begin
    Base := Name;
    Ext := '';
  end;
  if (Length(Base) < 1) or (Length(Base) > 8) or (Length(Ext) > 3) or
     ((Pos('.', Name) > 0) and (Ext = '')) then
    Exit;
  for I := 1 to Length(Base) do
    if not IsShortChar(Base[I]) then
      Exit;
  for I := 1 to Length(Ext) do
    if not IsShortChar(Ext[I]) then
      Exit;
  Short := Base + StringOfChar(' ', 8 - Length(Base)) + Ext + StringOfChar(' ', 3 - Length(Ext));
  Result := True;
end;

function AliasFor(const Name: string; Number: LongInt): string;
var
  DotAt, I: LongInt;
  Base, Ext, Tail: string;
  C: Char;

  function Clean(const S: string; Limit: LongInt): string;
  var
    K: LongInt;
    Ch: Char;
  begin
    Result := '';
    for K := 1 to Length(S) do
    begin
      if Length(Result) >= Limit then
        Break;
      Ch := UpCase(S[K]);
      if (Ch = ' ') or (Ch = '.') then
        Continue;
      if IsShortChar(Ch) then
        Result := Result + Ch
      else
        Result := Result + '_';
    end;
  end;

begin
  DotAt := 0;
  for I := Length(Name) downto 1 do
    if (Name[I] = '.') and (I > 1) then
    begin
      DotAt := I;
      Break;
    end;
  if DotAt > 0 then
  begin
    Base := Copy(Name, 1, DotAt - 1);
    Ext := Copy(Name, DotAt + 1, Length(Name));
  end
  else
  begin
    Base := Name;
    Ext := '';
  end;
  Tail := '~' + IntToStr(Number);
  Base := Clean(Base, 8 - Length(Tail));
  if Base = '' then
    Base := '_';
  Ext := Clean(Ext, 3);
  C := ' ';
  Result := Base + Tail + StringOfChar(C, 8 - Length(Base) - Length(Tail)) + Ext +
    StringOfChar(C, 3 - Length(Ext));
end;

function LfnChecksum(const Short: string): Byte;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to 11 do
    Result := Byte(((Result and 1) shl 7) + (Result shr 1) + Ord(Short[I]));
end;

function LfnEntriesFor(const N: TNode): LongInt;
begin
  if N.NeedsLfn then
    Result := (Length(N.Name) + 12) div 13
  else
    Result := 0;
end;

{ ---- побудова дерева ---- }

function FindChild(const Nodes: TNodes; Parent: LongInt; const Name: string): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  for I := 1 to High(Nodes) do
    if (Nodes[I].Parent = Parent) and SameText(Nodes[I].Name, Name) then
      Exit(I);
end;

function BuildTree(const Sources: TFatSources; out Nodes: TNodes; out Err: string): Boolean;
var
  I, J, K, Cur, Hit, Count: LongInt;
  Parts: array[0..FatMaxDepth - 1] of string;
  Info: Int64;
  F: TFileStream;
begin
  Result := False;
  Err := '';
  SetLength(Nodes, 1);
  Nodes[0].Name := '';
  Nodes[0].IsDir := True;
  Nodes[0].Parent := -1;
  if (Length(Sources) < 1) or (Length(Sources) > FatMaxFiles) then
  begin
    Err := 'кількість файлів має бути 1..' + IntToStr(FatMaxFiles);
    Exit;
  end;
  for I := 0 to High(Sources) do
  begin
    if not SplitPath(Sources[I].Path, Parts, Count, Err) then
      Exit;
    Cur := 0;
    for J := 0 to Count - 1 do
    begin
      Hit := FindChild(Nodes, Cur, Parts[J]);
      if J < Count - 1 then
      begin
        if Hit >= 0 then
        begin
          if not Nodes[Hit].IsDir then
          begin
            Err := Sources[I].Path + ': ' + Parts[J] + ' уже файл, а не тека';
            Exit;
          end;
        end
        else
        begin
          SetLength(Nodes, Length(Nodes) + 1);
          Hit := High(Nodes);
          Nodes[Hit].Name := Parts[J];
          Nodes[Hit].IsDir := True;
          Nodes[Hit].Parent := Cur;
        end;
        Cur := Hit;
      end
      else
      begin
        if Hit >= 0 then
        begin
          Err := Sources[I].Path + ': уже існує';
          Exit;
        end;
        if not FileExists(Sources[I].SourceFile) then
        begin
          Err := 'немає вихідного файла: ' + Sources[I].SourceFile;
          Exit;
        end;
        F := TFileStream.Create(Sources[I].SourceFile, fmOpenRead or fmShareDenyNone);
        try
          Info := F.Size;
        finally
          F.Free;
        end;
        if Info > FatMaxFileBytes then
        begin
          Err := Sources[I].SourceFile + ': файл більший за ' + IntToStr(FatMaxFileBytes div (1024 * 1024)) + ' МіБ';
          Exit;
        end;
        SetLength(Nodes, Length(Nodes) + 1);
        Hit := High(Nodes);
        Nodes[Hit].Name := Parts[J];
        Nodes[Hit].IsDir := False;
        Nodes[Hit].Parent := Cur;
        Nodes[Hit].Size := LongWord(Info);
        Nodes[Hit].Source := Sources[I].SourceFile;
      end;
    end;
  end;

  { Короткі імена: спершу "природні", тоді псевдоніми ~N, унікальні в теці. }
  for I := 1 to High(Nodes) do
    Nodes[I].NeedsLfn := not NaturalShort(UpperCase(Nodes[I].Name), Nodes[I].Short) or
      (UpperCase(Nodes[I].Name) <> Nodes[I].Name);
  for I := 1 to High(Nodes) do
    if Nodes[I].NeedsLfn then
    begin
      K := 1;
      repeat
        Nodes[I].Short := AliasFor(Nodes[I].Name, K);
        Hit := 0;
        for J := 1 to High(Nodes) do
          if (J <> I) and (Nodes[J].Parent = Nodes[I].Parent) and
             (Nodes[J].Short = Nodes[I].Short) and ((not Nodes[J].NeedsLfn) or (J < I)) then
            Hit := J;
        Inc(K);
        if K > 999999 then
        begin
          Err := 'не вдалося підібрати коротке ім''я для ' + Nodes[I].Name;
          Exit;
        end;
      until Hit = 0;
    end;
  Result := True;
end;

function DirEntryCount(const Nodes: TNodes; Dir: LongInt; HasLabel: Boolean): LongInt;
var
  I: LongInt;
begin
  if Dir = 0 then
  begin
    Result := 0;
    if HasLabel then
      Result := 1;
  end
  else
    Result := 2;
  for I := 1 to High(Nodes) do
    if Nodes[I].Parent = Dir then
      Result := Result + LfnEntriesFor(Nodes[I]) + 1;
end;

function ClusterNumberOf(var Next: LongWord; Count: LongWord): LongWord;
begin
  Result := Next;
  Inc(Next, Count);
end;

function FatFormat(S: TStream; Base: Int64; Sectors: QWord; const VolLabel: string;
  VolumeId: LongWord; const Sources: TFatSources; out Err: string): Boolean;
var
  Nodes: TNodes;
  Spc, I, K, Idx, EntryPos: LongInt;
  FatSz: LongWord;
  Tmp1, Tmp2: QWord;
  Clusters, DataStart, ClusterBytes, NextFree, C, Used: LongWord;
  Fat: TLongWords;
  Boot, Info, Dir: TBytes;
  LabelText: string;
  Found: Boolean;
  Src: TFileStream;
  Chunk: TBytes;
  Got, Total: Int64;
  HasLabel: Boolean;

  procedure SeekSector(Sector: QWord);
  begin
    S.Seek(Base + Int64(Sector) * FatSectorSize, soBeginning);
  end;

  procedure SeekCluster(Cl: LongWord);
  begin
    SeekSector(DataStart + QWord(Cl - 2) * QWord(Spc));
  end;

  procedure PutShortEntry(var D: TBytes; Pos: LongInt; const Short: string; Attr: Byte;
    Cluster, Size: LongWord);
  var
    X: LongInt;
  begin
    for X := 0 to 31 do
      D[Pos + X] := 0;
    for X := 1 to 11 do
      D[Pos + X - 1] := Ord(Short[X]);
    D[Pos + 11] := Attr;
    Put16(D, Pos + 16, DosDate1980);
    Put16(D, Pos + 18, DosDate1980);
    Put16(D, Pos + 20, Cluster shr 16);
    Put16(D, Pos + 24, DosDate1980);
    Put16(D, Pos + 26, Cluster and $FFFF);
    Put32(D, Pos + 28, Size);
  end;

  procedure PutLfn(var D: TBytes; Pos: LongInt; const Name: string; Seq, Last: LongInt;
    Check: Byte);
  const
    Offs: array[0..12] of LongInt = (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);
  var
    X, At: LongInt;
    Ch: Word;
  begin
    for X := 0 to 31 do
      D[Pos + X] := 0;
    D[Pos] := Seq;
    if Seq = Last then
      D[Pos] := Seq or $40;
    D[Pos + 11] := $0F;
    D[Pos + 13] := Check;
    for X := 0 to 12 do
    begin
      At := (Seq - 1) * 13 + X + 1;
      if At <= Length(Name) then
        Ch := Ord(Name[At])
      else if At = Length(Name) + 1 then
        Ch := 0
      else
        Ch := $FFFF;
      Put16(D, Pos + Offs[X], Ch);
    end;
  end;

  function NodePath(N: LongInt): string;
  begin
    Result := Nodes[N].Name;
    while Nodes[N].Parent > 0 do
    begin
      N := Nodes[N].Parent;
      Result := Nodes[N].Name + '/' + Result;
    end;
  end;

begin
  Result := False;
  Err := '';
  if (Base < 0) or ((Base mod FatSectorSize) <> 0) or (Sectors < 1) then
  begin
    Err := 'область має починатися на межі сектора';
    Exit;
  end;
  LabelText := UpperCase(VolLabel);
  if Length(LabelText) > 11 then
  begin
    Err := 'мітка тому довша за 11 символів';
    Exit;
  end;
  for I := 1 to Length(LabelText) do
    if not (IsShortChar(LabelText[I]) or (LabelText[I] = ' ')) then
    begin
      Err := 'недопустимий символ у мітці тому';
      Exit;
    end;
  HasLabel := LabelText <> '';
  if not BuildTree(Sources, Nodes, Err) then
    Exit;

  { Геометрія: найбільший кластер, що лишає >= 65525 кластерів. }
  Spc := 0;
  FatSz := 0;
  Clusters := 0;
  for K := 3 downto 0 do
  begin
    Idx := 1 shl K;
    if Sectors <= ReservedSectors then
      Break;
    Tmp1 := Sectors - ReservedSectors;
    Tmp2 := (QWord(256) * Idx + FatCount) div 2;
    FatSz := LongWord((Tmp1 + Tmp2 - 1) div Tmp2);
    if Sectors < ReservedSectors + QWord(FatCount) * FatSz then
      Continue;
    Clusters := LongWord((Sectors - ReservedSectors - QWord(FatCount) * FatSz) div QWord(Idx));
    if Clusters >= FatMinClusters then
    begin
      Spc := Idx;
      Break;
    end;
  end;
  if Spc = 0 then
  begin
    Err := 'область закоротка для FAT32 (потрібно щонайменше 65525 кластерів, ESP від ~33 МіБ)';
    Exit;
  end;
  if Clusters > $0FFFFFF0 then
    Clusters := $0FFFFFF0;
  ClusterBytes := LongWord(Spc) * FatSectorSize;
  DataStart := ReservedSectors + FatCount * FatSz;

  { Розподіл кластерів: корінь = 2, далі за порядком вузлів. }
  NextFree := 2;
  for I := 0 to High(Nodes) do
  begin
    if Nodes[I].IsDir then
    begin
      Nodes[I].Size := 0;
      Nodes[I].ClusterCount := LongWord((DirEntryCount(Nodes, I, HasLabel) * 32 + LongInt(ClusterBytes) - 1) div LongInt(ClusterBytes));
      if Nodes[I].ClusterCount < 1 then
        Nodes[I].ClusterCount := 1;
    end
    else
      Nodes[I].ClusterCount := LongWord((Int64(Nodes[I].Size) + ClusterBytes - 1) div ClusterBytes);
    if Nodes[I].ClusterCount = 0 then
      Nodes[I].FirstCluster := 0
    else
    begin
      Nodes[I].FirstCluster := ClusterNumberOf(NextFree, Nodes[I].ClusterCount);
      if NextFree - 2 > Clusters then
      begin
        Err := 'вміст не вміщається в область (' + IntToStr(Clusters) + ' кластерів по ' +
          IntToStr(ClusterBytes) + ' байт)';
        Exit;
      end;
    end;
  end;
  Used := NextFree - 2;

  { FAT-таблиця в пам'яті. }
  SetLength(Fat, Clusters + 2);
  for C := 0 to Clusters + 1 do
    Fat[C] := 0;
  Fat[0] := LongWord($0FFFFFF8);
  Fat[1] := EndOfChain;
  for I := 0 to High(Nodes) do
    if Nodes[I].ClusterCount > 0 then
    begin
      for C := Nodes[I].FirstCluster to Nodes[I].FirstCluster + Nodes[I].ClusterCount - 2 do
        Fat[C] := C + 1;
      Fat[Nodes[I].FirstCluster + Nodes[I].ClusterCount - 1] := EndOfChain;
    end;

  { Завантажувальний сектор. }
  SetLength(Boot, FatSectorSize);
  FillChar(Boot[0], FatSectorSize, 0);
  Boot[0] := $EB; Boot[1] := $58; Boot[2] := $90;
  Move(PChar('WSM FAT ')^, Boot[3], 8);
  Put16(Boot, 11, FatSectorSize);
  Boot[13] := Spc;
  Put16(Boot, 14, ReservedSectors);
  Boot[16] := FatCount;
  Boot[21] := $F8;
  Put16(Boot, 24, 63);
  Put16(Boot, 26, 255);
  Put32(Boot, 28, LongWord(Base div FatSectorSize));
  Put32(Boot, 32, LongWord(Sectors));
  Put32(Boot, 36, FatSz);
  Put32(Boot, 44, 2);
  Put16(Boot, 48, FsInfoSector);
  Put16(Boot, 50, BackupBootSector);
  Boot[64] := $80;
  Boot[66] := $29;
  Put32(Boot, 67, VolumeId);
  for I := 1 to 11 do
    if I <= Length(LabelText) then
      Boot[71 + I - 1] := Ord(LabelText[I])
    else
      Boot[71 + I - 1] := Ord(' ');
  if not HasLabel then
    Move(PChar('NO NAME    ')^, Boot[71], 11);
  Move(PChar('FAT32   ')^, Boot[82], 8);
  Boot[510] := $55;
  Boot[511] := $AA;

  SetLength(Info, FatSectorSize);
  FillChar(Info[0], FatSectorSize, 0);
  Put32(Info, 0, $41615252);
  Put32(Info, 484, $61417272);
  Put32(Info, 488, Clusters - Used);
  Put32(Info, 492, NextFree);
  Put32(Info, 508, $AA550000);

  try
    SeekSector(0);
    S.WriteBuffer(Boot[0], FatSectorSize);
    SeekSector(FsInfoSector);
    S.WriteBuffer(Info[0], FatSectorSize);
    SeekSector(BackupBootSector);
    S.WriteBuffer(Boot[0], FatSectorSize);
    SeekSector(BackupBootSector + 1);
    S.WriteBuffer(Info[0], FatSectorSize);
    for K := 0 to FatCount - 1 do
    begin
      SeekSector(ReservedSectors + QWord(K) * FatSz);
      SetLength(Dir, 4 * (Clusters + 2));
      for C := 0 to Clusters + 1 do
        Put32(Dir, C * 4, Fat[C]);
      S.WriteBuffer(Dir[0], Length(Dir));
    end;

    { Каталоги й файли. }
    SetLength(Chunk, 65536);
    for I := 0 to High(Nodes) do
    begin
      if Nodes[I].IsDir then
      begin
        SetLength(Dir, Nodes[I].ClusterCount * ClusterBytes);
        FillChar(Dir[0], Length(Dir), 0);
        EntryPos := 0;
        if I = 0 then
        begin
          if HasLabel then
          begin
            PutShortEntry(Dir, 0, Copy(LabelText + StringOfChar(' ', 11), 1, 11), $08, 0, 0);
            EntryPos := 32;
          end;
        end
        else
        begin
          PutShortEntry(Dir, 0, '.          ', $10, Nodes[I].FirstCluster, 0);
          if Nodes[I].Parent = 0 then
            PutShortEntry(Dir, 32, '..         ', $10, 0, 0)
          else
            PutShortEntry(Dir, 32, '..         ', $10, Nodes[Nodes[I].Parent].FirstCluster, 0);
          EntryPos := 64;
        end;
        for K := 1 to High(Nodes) do
          if Nodes[K].Parent = I then
          begin
            Idx := LfnEntriesFor(Nodes[K]);
            while Idx >= 1 do
            begin
              PutLfn(Dir, EntryPos, Nodes[K].Name, Idx, LfnEntriesFor(Nodes[K]),
                LfnChecksum(Nodes[K].Short));
              Inc(EntryPos, 32);
              Dec(Idx);
            end;
            if Nodes[K].IsDir then
              PutShortEntry(Dir, EntryPos, Nodes[K].Short, $10, Nodes[K].FirstCluster, 0)
            else
              PutShortEntry(Dir, EntryPos, Nodes[K].Short, $20, Nodes[K].FirstCluster,
                Nodes[K].Size);
            Inc(EntryPos, 32);
          end;
        SeekCluster(Nodes[I].FirstCluster);
        S.WriteBuffer(Dir[0], Length(Dir));
      end
      else if Nodes[I].Size > 0 then
      begin
        Src := TFileStream.Create(Nodes[I].Source, fmOpenRead or fmShareDenyNone);
        try
          if Src.Size <> Nodes[I].Size then
          begin
            Err := NodePath(I) + ': вихідний файл змінився під час запису';
            Exit;
          end;
          SeekCluster(Nodes[I].FirstCluster);
          Total := 0;
          while Total < Src.Size do
          begin
            Got := Src.Read(Chunk[0], Length(Chunk));
            if Got <= 0 then
              Break;
            S.WriteBuffer(Chunk[0], Got);
            Inc(Total, Got);
          end;
          if Total <> Src.Size then
          begin
            Err := NodePath(I) + ': не вдалося прочитати вихідний файл повністю';
            Exit;
          end;
          { добиваємо останній кластер нулями }
          Total := Int64(Nodes[I].ClusterCount) * ClusterBytes - Total;
          if Total > 0 then
          begin
            FillChar(Chunk[0], Length(Chunk), 0);
            while Total > 0 do
            begin
              Got := Total;
              if Got > Length(Chunk) then
                Got := Length(Chunk);
              S.WriteBuffer(Chunk[0], Got);
              Dec(Total, Got);
            end;
          end;
        finally
          Src.Free;
        end;
      end;
    end;
    Found := True;
  except
    on E: Exception do
    begin
      Err := 'запис FAT32: ' + E.Message;
      Found := False;
    end;
  end;
  Result := Found;
end;

{ ---------------- читання назад ---------------- }

function FatVerify(S: TStream; Base: Int64; Sectors: QWord; out Listing: TFatListings;
  out VolumeId: LongWord; out Err: string): Boolean;
var
  Boot, Info, Backup, FatBytes, FatBytes2: TBytes;
  Spc, FatSz, Reserved, Clusters, DataStart, ClusterBytes, RootCl: LongWord;
  Fat: TLongWords;
  Visited: array of Boolean;
  C: LongWord;
  I: LongInt;
  TypeText: string;

  function Fail(const Msg: string): Boolean;
  begin
    if Err = '' then
      Err := Msg;
    Result := False;
  end;

  function ReadAt(Sector: QWord; Count: LongWord; out B: TBytes): Boolean;
  begin
    Result := False;
    try
      SetLength(B, Int64(Count) * FatSectorSize);
      S.Seek(Base + Int64(Sector) * FatSectorSize, soBeginning);
      S.ReadBuffer(B[0], Length(B));
      Result := True;
    except
      on E: Exception do
        Err := 'читання: ' + E.Message;
    end;
  end;

  { Ланцюг кластерів; відмічає Visited; повертає кількість. }
  function WalkChain(Start: LongWord; out Chain: TLongWords; const What: string): Boolean;
  var
    Cur, V: LongWord;
    N: LongInt;
  begin
    Result := False;
    SetLength(Chain, 0);
    Cur := Start;
    N := 0;
    while True do
    begin
      if (Cur < 2) or (Cur > Clusters + 1) then
        Exit(Fail(What + ': кластер ' + IntToStr(Cur) + ' поза томом'));
      if Visited[Cur] then
        Exit(Fail(What + ': кластер ' + IntToStr(Cur) + ' уже зайнятий (цикл або перехресне посилання)'));
      Visited[Cur] := True;
      SetLength(Chain, N + 1);
      Chain[N] := Cur;
      Inc(N);
      V := Fat[Cur] and $0FFFFFFF;
      if V >= $0FFFFFF8 then
        Break;
      if V = 0 then
        Exit(Fail(What + ': ланцюг обривається на вільному кластері'));
      if V = BadCluster then
        Exit(Fail(What + ': ланцюг веде на поганий кластер'));
      Cur := V;
    end;
    Result := True;
  end;

  function ReadChainData(const Chain: TLongWords; Size: LongWord; M: TMemoryStream): Boolean;
  var
    K: LongInt;
    Buf: TBytes;
    Left: Int64;
    Take: Int64;
  begin
    Result := False;
    Left := Size;
    for K := 0 to High(Chain) do
    begin
      if not ReadAt(DataStart + QWord(Chain[K] - 2) * Spc, Spc, Buf) then
        Exit;
      Take := Left;
      if Take > Length(Buf) then
        Take := Length(Buf);
      if Take > 0 then
        M.WriteBuffer(Buf[0], Take);
      Dec(Left, Take);
    end;
    M.Position := 0;
    Result := True;
  end;

  function Walk(Cluster: LongWord; const Prefix: string; Depth: LongInt; Parent: LongWord): Boolean;
  var
    Chain, FileChain: TLongWords;
    Data, Buf: TBytes;
    Mem: TMemoryStream;
    Pos, K, J, Expect, Seq: LongInt;
    Entry: LongInt;
    Attr: Byte;
    ShortRaw, LongName, Base8, Ext3, Full: string;
    LfnChars: array[0..255] of Word;
    LfnCount, LfnCheck, LfnNext: LongInt;
    HaveLfn: Boolean;
    First, Size: LongWord;
    Ch: Word;
    X: LongInt;
    IsDirEntry: Boolean;
    SelfCl, DotDot: LongWord;
  begin
    Result := False;
    if Depth > FatMaxDepth then
      Exit(Fail('вкладеність тек більша за ' + IntToStr(FatMaxDepth)));
    if not WalkChain(Cluster, Chain, 'тека ' + Prefix) then
      Exit;
    SetLength(Data, 0);
    for K := 0 to High(Chain) do
    begin
      if not ReadAt(DataStart + QWord(Chain[K] - 2) * Spc, Spc, Buf) then
        Exit;
      SetLength(Data, Length(Data) + Length(Buf));
      Move(Buf[0], Data[Length(Data) - Length(Buf)], Length(Buf));
    end;
    HaveLfn := False;
    LfnCount := 0;
    LfnNext := 0;
    LfnCheck := 0;
    Pos := 0;
    Entry := 0;
    while Pos + 32 <= Length(Data) do
    begin
      if Data[Pos] = 0 then
      begin
        for X := Pos to Length(Data) - 1 do
          if Data[X] <> 0 then
            Exit(Fail('тека ' + Prefix + ': дані після кінця переліку'));
        Break;
      end;
      Attr := Data[Pos + 11];
      if Data[Pos] = $E5 then
      begin
        HaveLfn := False;
        Inc(Pos, 32);
        Continue;
      end;
      if (Attr and $3F) = $0F then
      begin
        Seq := Data[Pos] and $1F;
        if (Data[Pos] and $40) <> 0 then
        begin
          HaveLfn := True;
          LfnCount := Seq;
          LfnNext := Seq;
          LfnCheck := Data[Pos + 13];
          FillChar(LfnChars, SizeOf(LfnChars), 0);
        end;
        if (not HaveLfn) or (Seq <> LfnNext) or (Seq < 1) or (Seq > 20) or
           (Data[Pos + 13] <> LfnCheck) then
          Exit(Fail('тека ' + Prefix + ': порушена послідовність довгого імені'));
        for J := 0 to 12 do
        begin
          case J of
            0..4: X := 1 + J * 2;
            5..10: X := 14 + (J - 5) * 2;
          else
            X := 28 + (J - 11) * 2;
          end;
          Ch := Get16(Data, Pos + X);
          if (Seq - 1) * 13 + J <= 255 then
            LfnChars[(Seq - 1) * 13 + J] := Ch;
        end;
        Dec(LfnNext);
        Inc(Pos, 32);
        Continue;
      end;

      ShortRaw := '';
      for J := 0 to 10 do
        ShortRaw := ShortRaw + Chr(Data[Pos + J]);
      if (Attr and $08) <> 0 then
      begin
        if (Depth <> 0) or (HaveLfn) then
          Exit(Fail('тека ' + Prefix + ': мітка тому не в корені'));
        Inc(Pos, 32);
        Continue;
      end;
      First := (LongWord(Get16(Data, Pos + 20)) shl 16) or Get16(Data, Pos + 26);
      Size := Get32(Data, Pos + 28);
      IsDirEntry := (Attr and $10) <> 0;

      if (ShortRaw = '.          ') or (ShortRaw = '..         ') then
      begin
        if (Depth = 0) or (not IsDirEntry) or (Entry > 1) then
          Exit(Fail('тека ' + Prefix + ': неочікуваний запис . або ..'));
        if ShortRaw = '.          ' then
        begin
          SelfCl := Cluster;
          if First <> SelfCl then
            Exit(Fail('тека ' + Prefix + ': запис . не вказує на теку'));
        end
        else
        begin
          DotDot := Parent;
          if Parent = RootCl then
            DotDot := 0;   { за стандартом .. кореневої теки це 0 }
          if First <> DotDot then
            Exit(Fail('тека ' + Prefix + ': запис .. не вказує на батьківську теку'));
        end;
        Inc(Entry);
        Inc(Pos, 32);
        Continue;
      end;
      Inc(Entry);

      Base8 := TrimRight(Copy(ShortRaw, 1, 8));
      Ext3 := TrimRight(Copy(ShortRaw, 9, 3));
      if Ext3 <> '' then
        Full := Base8 + '.' + Ext3
      else
        Full := Base8;
      if HaveLfn then
      begin
        if LfnNext <> 0 then
          Exit(Fail('тека ' + Prefix + ': довге ім''я обірване'));
        if LfnCheck <> LfnChecksum(ShortRaw) then
          Exit(Fail('тека ' + Prefix + ': контрольна сума довгого імені не збігається з ' + Full));
        LongName := '';
        for J := 0 to LfnCount * 13 - 1 do
        begin
          if LfnChars[J] = 0 then
          begin
            for X := J + 1 to LfnCount * 13 - 1 do
              if LfnChars[X] <> $FFFF then
                Exit(Fail('тека ' + Prefix + ': довге ім''я не добите $FFFF після нуля'));
            Break;
          end;
          if (LfnChars[J] < 32) or (LfnChars[J] > 126) then
            Exit(Fail('тека ' + Prefix + ': довге ім''я містить не-ASCII'));
          LongName := LongName + Chr(LfnChars[J]);
        end;
        Full := LongName;
        HaveLfn := False;
      end;
      if Full = '' then
        Exit(Fail('тека ' + Prefix + ': порожнє ім''я запису'));
      if Prefix <> '' then
        Full := Prefix + '/' + Full;

      SetLength(Listing, Length(Listing) + 1);
      Listing[High(Listing)].Path := Full;
      Listing[High(Listing)].IsDir := IsDirEntry;
      Listing[High(Listing)].Size := Size;
      Listing[High(Listing)].Sha256 := '';
      if IsDirEntry then
      begin
        if Size <> 0 then
          Exit(Fail(Full + ': у теки ненульовий розмір'));
        if not Walk(First, Full, Depth + 1, Cluster) then
          Exit;
      end
      else
      begin
        Expect := LongInt((Int64(Size) + ClusterBytes - 1) div ClusterBytes);
        if Size = 0 then
        begin
          if First <> 0 then
            Exit(Fail(Full + ': порожній файл із кластером'));
          Mem := TMemoryStream.Create;
          try
            Listing[High(Listing)].Sha256 := Sha256Stream(Mem);
          finally
            Mem.Free;
          end;
        end
        else
        begin
          if not WalkChain(First, FileChain, Full) then
            Exit;
          if Length(FileChain) <> Expect then
            Exit(Fail(Full + ': довжина ланцюга не відповідає розміру'));
          Mem := TMemoryStream.Create;
          try
            if not ReadChainData(FileChain, Size, Mem) then
              Exit;
            Listing[High(Listing)].Sha256 := Sha256Stream(Mem);
          finally
            Mem.Free;
          end;
        end;
      end;
      Inc(Pos, 32);
    end;
    if HaveLfn then
      Exit(Fail('тека ' + Prefix + ': довге ім''я без короткого запису'));
    Result := True;
  end;

begin
  Result := False;
  Err := '';
  VolumeId := 0;
  SetLength(Listing, 0);
  if (Sectors < 64) or (Base < 0) or ((Base mod FatSectorSize) <> 0) then
  begin
    Err := 'некоректна область';
    Exit;
  end;
  if not ReadAt(0, 1, Boot) then
    Exit;
  if (Boot[510] <> $55) or (Boot[511] <> $AA) then
    Exit(Fail('немає підпису 55AA'));
  if Get16(Boot, 11) <> FatSectorSize then
    Exit(Fail('розмір сектора не 512'));
  Spc := Boot[13];
  if (Spc = 0) or ((Spc and (Spc - 1)) <> 0) or (Spc > 128) then
    Exit(Fail('некоректне число секторів у кластері'));
  Reserved := Get16(Boot, 14);
  if (Boot[16] <> FatCount) then
    Exit(Fail('очікується 2 копії FAT'));
  if (Get16(Boot, 17) <> 0) or (Get16(Boot, 19) <> 0) or (Get16(Boot, 22) <> 0) then
    Exit(Fail('поля FAT12/16 не нульові'));
  if (Boot[21] <> $F8) then
    Exit(Fail('очікується media F8'));
  if Get32(Boot, 32) <> Sectors then
    Exit(Fail('кількість секторів у BPB не збігається з областю'));
  FatSz := Get32(Boot, 36);
  if (FatSz = 0) or (Get16(Boot, 40) <> 0) or (Get16(Boot, 42) <> 0) then
    Exit(Fail('некоректні поля FAT32 (розмір FAT, прапорці, версія)'));
  RootCl := Get32(Boot, 44);
  if (RootCl <> 2) or (Get16(Boot, 48) <> FsInfoSector) or (Get16(Boot, 50) <> BackupBootSector) then
    Exit(Fail('некоректні корінь, FSInfo або резервний сектор'));
  if (Boot[66] <> $29) and (Boot[66] <> $28) then
    Exit(Fail('немає розширеного підпису BPB'));
  VolumeId := Get32(Boot, 67);
  TypeText := '';
  for I := 82 to 89 do
    TypeText := TypeText + Chr(Boot[I]);
  if TypeText <> 'FAT32   ' then
    Exit(Fail('поле типу ФС не FAT32'));
  if Reserved < 8 then
    Exit(Fail('замало зарезервованих секторів'));
  if QWord(Reserved) + QWord(FatCount) * FatSz >= Sectors then
    Exit(Fail('FAT виходить за область'));
  DataStart := Reserved + FatCount * FatSz;
  Clusters := LongWord((Sectors - DataStart) div Spc);
  if Clusters < FatMinClusters then
    Exit(Fail('кластерів менше 65525: це не FAT32'));
  if Clusters > $0FFFFFF0 then
    Exit(Fail('забагато кластерів'));
  if QWord(FatSz) * 128 < QWord(Clusters) + 2 then
    Exit(Fail('FAT замала для заявленої кількості кластерів'));
  ClusterBytes := Spc * FatSectorSize;

  if not ReadAt(BackupBootSector, 1, Backup) then
    Exit;
  for I := 0 to FatSectorSize - 1 do
    if Backup[I] <> Boot[I] then
      Exit(Fail('резервний завантажувальний сектор відрізняється'));

  if not ReadAt(FsInfoSector, 1, Info) then
    Exit;
  if (Get32(Info, 0) <> $41615252) or (Get32(Info, 484) <> $61417272) or
     (Get32(Info, 508) <> $AA550000) then
    Exit(Fail('FSInfo: неправильні підписи'));

  if not ReadAt(Reserved, FatSz, FatBytes) then
    Exit;
  if not ReadAt(Reserved + FatSz, FatSz, FatBytes2) then
    Exit;
  for I := 0 to High(FatBytes) do
    if FatBytes[I] <> FatBytes2[I] then
      Exit(Fail('дві копії FAT відрізняються'));
  SetLength(Fat, Clusters + 2);
  for C := 0 to Clusters + 1 do
    Fat[C] := Get32(FatBytes, C * 4);
  if ((Fat[0] and $0FFFFFFF) <> $0FFFFFF8) or ((Fat[1] and $0FFFFFFF) < $0FFFFFF8) then
    Exit(Fail('FAT[0]/FAT[1] неправильні'));

  SetLength(Visited, Clusters + 2);
  for C := 0 to Clusters + 1 do
    Visited[C] := False;
  if not Walk(RootCl, '', 0, 0) then
    Exit;

  { Кожен зайнятий запис FAT мусить бути досяжним, а лічильник FSInfo правдивим. }
  C := 0;
  for I := 2 to Clusters + 1 do
  begin
    if ((Fat[I] and $0FFFFFFF) <> 0) and (not Visited[I]) then
      Exit(Fail('кластер ' + IntToStr(I) + ' позначено зайнятим, але до нього ніхто не веде'));
    if (Fat[I] and $0FFFFFFF) = 0 then
      Inc(C);
  end;
  if (Get32(Info, 488) <> $FFFFFFFF) and (Get32(Info, 488) <> C) then
    Exit(Fail('FSInfo: лічильник вільних кластерів не відповідає FAT'));
  Err := '';
  Result := True;
end;

end.
