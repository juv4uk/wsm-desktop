{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  FAT32 для ESP (#1653, зр╕з 2): форматування област╕ потоку й запис дерева файл╕в,
  та незалежне читання назад ╕з перев╕ркою структури.

  Чому FAT: розд╕л ESP чита╓ прошивка UEFI, формат задано стандартом, ми його не
  вибира╓мо. Власна ФС для /bazar це ╕нша справа (#1328).

  Межа безпеки: модуль працю╓ лише з TStream ╕ сам н╕чого не в╕дкрива╓, окр╕м
  вих╕дних файл╕в для коп╕ювання. Пот╕к-ц╕ль створю╓ викликач (файл-образ або
  пам'ять), блочн╕ пристро╖ сюди не потрапляють.

  Що вм╕╓: FAT32 з 512-байтовими секторами, 2 коп╕╖ FAT, FSInfo, резервний завантажувальний
  сектор, каталоги, довг╕ ╕мена (LFN) з псевдон╕мами ~N, ф╕ксований час 1980-01-01
  ╕ ╕дентиф╕катор тому ╕з вх╕дних даних, тож однаков╕ входи дають однаков╕ байти.
  Не вм╕╓: FAT12/16, видалення, зм╕ну наявно╖ ФС, часов╕ м╕тки з вх╕дних даних.
  М╕н╕мум 65525 кластер╕в (╕накше це за стандартом уже не FAT32): ESP не менше ~33 М╕Б.
}
{$mode objfpc}{$H+}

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
  { Path: 'EFI/BOOT/BOOTX64.EFI' (розд╕льник /); SourceFile: звичайний файл на хост╕. }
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

{ Формату╓ область [Base, Base + Sectors*512) ╕ запису╓ файли. }
function FatFormat(S: TStream; Base: Int64; Sectors: QWord; const VolLabel: string;
  VolumeId: LongWord; const Sources: TFatSources; out Err: string): Boolean;

{ Чита╓ назад ╕ перев╕ря╓ всю структуру; поверта╓ перел╕к файл╕в ╕ тек ╕з SHA-256. }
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
    Name: string;                { довге ╕м'я }
    IsDir: Boolean;
    Parent: Integer;
    Short: string;               { 11 символ╕в, 8+3 }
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
  I: Integer;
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
  I: Integer;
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
  I: Integer;
begin
  Result := False;
  Err := '';
  if (N = '') or (Length(N) > 255) then
    Err := #$A6#$CD''''#$D1' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' 1..255 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7''
  else if (N = '.') or (N = '..') then
    Err := #$A6#$CD''''#$D1' . '#$A6' .. '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$A6''
  else if (N[Length(N)] = ' ') or (N[Length(N)] = '.') or (N[1] = ' ') then
    Err := #$A6#$CD''''#$D1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D0#$CF#$DE#$C9#$CE#$C1#$D4#$C9#$D3#$D1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$D5' '#$C1#$C2#$CF' '#$DA#$C1#$CB#$A6#$CE#$DE#$D5#$D7#$C1#$D4#$C9#$D3#$D1' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD' '#$DE#$C9' '#$CB#$D2#$C1#$D0#$CB#$CF#$C0''
  else
  begin
    for I := 1 to Length(N) do
      if (Ord(N[I]) < 32) or (Ord(N[I]) > 126) or (Pos(N[I], '\/:*?"<>|') > 0) then
      begin
        Err := #$CE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7' '#$A6#$CD#$C5#$CE#$A6': ' + N;
        Exit;
      end;
    Result := True;
  end;
end;

function SplitPath(const Path: string; out Parts: array of string; out Count: Integer;
  out Err: string): Boolean;
var
  I, Start: Integer;
  Piece: string;
begin
  Result := False;
  Count := 0;
  Err := '';
  if (Path = '') or (Path[1] = '/') or (Path[Length(Path)] = '/') then
  begin
    Err := #$DB#$CC#$D1#$C8' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$A6#$C4#$CE#$CF#$D3#$CE#$C9#$CD' '#$A6' '#$CE#$C5' '#$DA#$C1#$CB#$A6#$CE#$DE#$D5#$D7#$C1#$D4#$C9#$D3#$D1' '#$CE#$C1' /: ' + Path;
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
        Err := Path + ': '#$DA#$C1#$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$CF' ('#$C2#$A6#$CC#$D8#$DB#$C5' ' + IntToStr(FatMaxDepth) + ')';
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
  N: Integer;
begin
  Result := SplitPath(Path, Parts, N, Err);
end;

{ ---- коротк╕ ╕мена ---- }

function NaturalShort(const Name: string; out Short: string): Boolean;
var
  DotAt, I: Integer;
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

function AliasFor(const Name: string; Number: Integer): string;
var
  DotAt, I: Integer;
  Base, Ext, Tail: string;
  C: Char;

  function Clean(const S: string; Limit: Integer): string;
  var
    K: Integer;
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
  I: Integer;
begin
  Result := 0;
  for I := 1 to 11 do
    Result := Byte(((Result and 1) shl 7) + (Result shr 1) + Ord(Short[I]));
end;

function LfnEntriesFor(const N: TNode): Integer;
begin
  if N.NeedsLfn then
    Result := (Length(N.Name) + 12) div 13
  else
    Result := 0;
end;

{ ---- побудова дерева ---- }

function FindChild(const Nodes: TNodes; Parent: Integer; const Name: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 1 to High(Nodes) do
    if (Nodes[I].Parent = Parent) and SameText(Nodes[I].Name, Name) then
      Exit(I);
end;

function BuildTree(const Sources: TFatSources; out Nodes: TNodes; out Err: string): Boolean;
var
  I, J, K, Cur, Hit, Count: Integer;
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
    Err := #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$C6#$C1#$CA#$CC#$A6#$D7' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' 1..' + IntToStr(FatMaxFiles);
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
            Err := Sources[I].Path + ': ' + Parts[J] + ' '#$D5#$D6#$C5' '#$C6#$C1#$CA#$CC', '#$C1' '#$CE#$C5' '#$D4#$C5#$CB#$C1'';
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
          Err := Sources[I].Path + ': '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4'';
          Exit;
        end;
        if not FileExists(Sources[I].SourceFile) then
        begin
          Err := #$CE#$C5#$CD#$C1#$A4' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1': ' + Sources[I].SourceFile;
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
          Err := Sources[I].SourceFile + ': '#$C6#$C1#$CA#$CC' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' ' + IntToStr(FatMaxFileBytes div (1024 * 1024)) + ' '#$ED#$A6#$E2'';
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

  { Коротк╕ ╕мена: спершу "природн╕", тод╕ псевдон╕ми ~N, ун╕кальн╕ в тец╕. }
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
          Err := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$A6#$C4#$A6#$C2#$D2#$C1#$D4#$C9' '#$CB#$CF#$D2#$CF#$D4#$CB#$C5' '#$A6#$CD''''#$D1' '#$C4#$CC#$D1' ' + Nodes[I].Name;
          Exit;
        end;
      until Hit = 0;
    end;
  Result := True;
end;

function DirEntryCount(const Nodes: TNodes; Dir: Integer; HasLabel: Boolean): Integer;
var
  I: Integer;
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
  Spc, I, K, Idx, EntryPos: Integer;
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

  procedure PutShortEntry(var D: TBytes; Pos: Integer; const Short: string; Attr: Byte;
    Cluster, Size: LongWord);
  var
    X: Integer;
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

  procedure PutLfn(var D: TBytes; Pos: Integer; const Name: string; Seq, Last: Integer;
    Check: Byte);
  const
    Offs: array[0..12] of Integer = (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);
  var
    X, At: Integer;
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

  function NodePath(N: Integer): string;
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
    Err := #$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CD#$C1#$A4' '#$D0#$CF#$DE#$C9#$CE#$C1#$D4#$C9#$D3#$D1' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1'';
    Exit;
  end;
  LabelText := UpperCase(VolLabel);
  if Length(LabelText) > 11 then
  begin
    Err := #$CD#$A6#$D4#$CB#$C1' '#$D4#$CF#$CD#$D5' '#$C4#$CF#$D7#$DB#$C1' '#$DA#$C1' 11 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'';
    Exit;
  end;
  for I := 1 to Length(LabelText) do
    if not (IsShortChar(LabelText[I]) or (LabelText[I] = ' ')) then
    begin
      Err := #$CE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D5' '#$CD#$A6#$D4#$C3#$A6' '#$D4#$CF#$CD#$D5'';
      Exit;
    end;
  HasLabel := LabelText <> '';
  if not BuildTree(Sources, Nodes, Err) then
    Exit;

  { Геометр╕я: найб╕льший кластер, що лиша╓ >= 65525 кластер╕в. }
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
    Err := #$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C1' '#$C4#$CC#$D1' FAT32 ('#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' '#$DD#$CF#$CE#$C1#$CA#$CD#$C5#$CE#$DB#$C5' 65525 '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7', ESP '#$D7#$A6#$C4' ~33 '#$ED#$A6#$E2')';
    Exit;
  end;
  if Clusters > $0FFFFFF0 then
    Clusters := $0FFFFFF0;
  ClusterBytes := LongWord(Spc) * FatSectorSize;
  DataStart := ReservedSectors + FatCount * FatSz;

  { Розпод╕л кластер╕в: кор╕нь = 2, дал╕ за порядком вузл╕в. }
  NextFree := 2;
  for I := 0 to High(Nodes) do
  begin
    if Nodes[I].IsDir then
    begin
      Nodes[I].Size := 0;
      Nodes[I].ClusterCount := LongWord((DirEntryCount(Nodes, I, HasLabel) * 32 + Integer(ClusterBytes) - 1) div Integer(ClusterBytes));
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
        Err := #$D7#$CD#$A6#$D3#$D4' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' (' + IntToStr(Clusters) + ' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7' '#$D0#$CF' ' +
          IntToStr(ClusterBytes) + ' '#$C2#$C1#$CA#$D4')';
        Exit;
      end;
    end;
  end;
  Used := NextFree - 2;

  { FAT-таблиця в пам'ят╕. }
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
            Err := NodePath(I) + ': '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1' '#$D0#$A6#$C4' '#$DE#$C1#$D3' '#$DA#$C1#$D0#$C9#$D3#$D5'';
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
            Err := NodePath(I) + ': '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0'';
            Exit;
          end;
          { добива╓мо останн╕й кластер нулями }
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
      Err := #$DA#$C1#$D0#$C9#$D3' FAT32: ' + E.Message;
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
  I: Integer;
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
        Err := #$DE#$C9#$D4#$C1#$CE#$CE#$D1': ' + E.Message;
    end;
  end;

  { Ланцюг кластер╕в; в╕дм╕ча╓ Visited; поверта╓ к╕льк╕сть. }
  function WalkChain(Start: LongWord; out Chain: TLongWords; const What: string): Boolean;
  var
    Cur, V: LongWord;
    N: Integer;
  begin
    Result := False;
    SetLength(Chain, 0);
    Cur := Start;
    N := 0;
    while True do
    begin
      if (Cur < 2) or (Cur > Clusters + 1) then
        Exit(Fail(What + ': '#$CB#$CC#$C1#$D3#$D4#$C5#$D2' ' + IntToStr(Cur) + ' '#$D0#$CF#$DA#$C1' '#$D4#$CF#$CD#$CF#$CD''));
      if Visited[Cur] then
        Exit(Fail(What + ': '#$CB#$CC#$C1#$D3#$D4#$C5#$D2' ' + IntToStr(Cur) + ' '#$D5#$D6#$C5' '#$DA#$C1#$CA#$CE#$D1#$D4#$C9#$CA' ('#$C3#$C9#$CB#$CC' '#$C1#$C2#$CF' '#$D0#$C5#$D2#$C5#$C8#$D2#$C5#$D3#$CE#$C5' '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1')'));
      Visited[Cur] := True;
      SetLength(Chain, N + 1);
      Chain[N] := Cur;
      Inc(N);
      V := Fat[Cur] and $0FFFFFFF;
      if V >= $0FFFFFF8 then
        Break;
      if V = 0 then
        Exit(Fail(What + ': '#$CC#$C1#$CE#$C3#$C0#$C7' '#$CF#$C2#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$D7#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6''));
      if V = BadCluster then
        Exit(Fail(What + ': '#$CC#$C1#$CE#$C3#$C0#$C7' '#$D7#$C5#$C4#$C5' '#$CE#$C1' '#$D0#$CF#$C7#$C1#$CE#$C9#$CA' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2''));
      Cur := V;
    end;
    Result := True;
  end;

  function ReadChainData(const Chain: TLongWords; Size: LongWord; M: TMemoryStream): Boolean;
  var
    K: Integer;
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

  function Walk(Cluster: LongWord; const Prefix: string; Depth: Integer; Parent: LongWord): Boolean;
  var
    Chain, FileChain: TLongWords;
    Data, Buf: TBytes;
    Mem: TMemoryStream;
    Pos, K, J, Expect, Seq: Integer;
    Entry: Integer;
    Attr: Byte;
    ShortRaw, LongName, Base8, Ext3, Full: string;
    LfnChars: array[0..255] of Word;
    LfnCount, LfnCheck, LfnNext: Integer;
    HaveLfn: Boolean;
    First, Size: LongWord;
    Ch: Word;
    X: Integer;
    IsDirEntry: Boolean;
    SelfCl, DotDot: LongWord;
  begin
    Result := False;
    if Depth > FatMaxDepth then
      Exit(Fail(#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6#$D3#$D4#$D8' '#$D4#$C5#$CB' '#$C2#$A6#$CC#$D8#$DB#$C1' '#$DA#$C1' ' + IntToStr(FatMaxDepth)));
    if not WalkChain(Cluster, Chain, #$D4#$C5#$CB#$C1' ' + Prefix) then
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
            Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$C4#$C1#$CE#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$A6#$CE#$C3#$D1' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5''));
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
          Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$C1' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$A6#$CD#$C5#$CE#$A6''));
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
          Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$CD#$A6#$D4#$CB#$C1' '#$D4#$CF#$CD#$D5' '#$CE#$C5' '#$D7' '#$CB#$CF#$D2#$C5#$CE#$A6''));
        Inc(Pos, 32);
        Continue;
      end;
      First := (LongWord(Get16(Data, Pos + 20)) shl 16) or Get16(Data, Pos + 26);
      Size := Get32(Data, Pos + 28);
      IsDirEntry := (Attr and $10) <> 0;

      if (ShortRaw = '.          ') or (ShortRaw = '..         ') then
      begin
        if (Depth = 0) or (not IsDirEntry) or (Entry > 1) then
          Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$CE#$C5#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' . '#$C1#$C2#$CF' ..'));
        if ShortRaw = '.          ' then
        begin
          SelfCl := Cluster;
          if First <> SelfCl then
            Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$DA#$C1#$D0#$C9#$D3' . '#$CE#$C5' '#$D7#$CB#$C1#$DA#$D5#$A4' '#$CE#$C1' '#$D4#$C5#$CB#$D5''));
        end
        else
        begin
          DotDot := Parent;
          if Parent = RootCl then
            DotDot := 0;   { за стандартом .. коренево╖ теки це 0 }
          if First <> DotDot then
            Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$DA#$C1#$D0#$C9#$D3' .. '#$CE#$C5' '#$D7#$CB#$C1#$DA#$D5#$A4' '#$CE#$C1' '#$C2#$C1#$D4#$D8#$CB#$A6#$D7#$D3#$D8#$CB#$D5' '#$D4#$C5#$CB#$D5''));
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
          Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C5''));
        if LfnCheck <> LfnChecksum(ShortRaw) then
          Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$C1' '#$D3#$D5#$CD#$C1' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$A6#$CD#$C5#$CE#$A6' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' ' + Full));
        LongName := '';
        for J := 0 to LfnCount * 13 - 1 do
        begin
          if LfnChars[J] = 0 then
          begin
            for X := J + 1 to LfnCount * 13 - 1 do
              if LfnChars[X] <> $FFFF then
                Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' '#$CE#$C5' '#$C4#$CF#$C2#$C9#$D4#$C5' $FFFF '#$D0#$A6#$D3#$CC#$D1' '#$CE#$D5#$CC#$D1''));
            Break;
          end;
          if (LfnChars[J] < 32) or (LfnChars[J] > 126) then
            Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CE#$C5'-ASCII'));
          LongName := LongName + Chr(LfnChars[J]);
        end;
        Full := LongName;
        HaveLfn := False;
      end;
      if Full = '' then
        Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$A6#$CD''''#$D1' '#$DA#$C1#$D0#$C9#$D3#$D5''));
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
          Exit(Fail(Full + ': '#$D5' '#$D4#$C5#$CB#$C9' '#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2''));
        if not Walk(First, Full, Depth + 1, Cluster) then
          Exit;
      end
      else
      begin
        Expect := Integer((Int64(Size) + ClusterBytes - 1) div ClusterBytes);
        if Size = 0 then
        begin
          if First <> 0 then
            Exit(Fail(Full + ': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$A6#$DA' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$CF#$CD''));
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
            Exit(Fail(Full + ': '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$CC#$C1#$CE#$C3#$C0#$C7#$C1' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5''));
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
      Exit(Fail(#$D4#$C5#$CB#$C1' ' + Prefix + ': '#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' '#$C2#$C5#$DA' '#$CB#$CF#$D2#$CF#$D4#$CB#$CF#$C7#$CF' '#$DA#$C1#$D0#$C9#$D3#$D5''));
    Result := True;
  end;

begin
  Result := False;
  Err := '';
  VolumeId := 0;
  SetLength(Listing, 0);
  if (Sectors < 64) or (Base < 0) or ((Base mod FatSectorSize) <> 0) then
  begin
    Err := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8'';
    Exit;
  end;
  if not ReadAt(0, 1, Boot) then
    Exit;
  if (Boot[510] <> $55) or (Boot[511] <> $AA) then
    Exit(Fail(#$CE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' 55AA'));
  if Get16(Boot, 11) <> FatSectorSize then
    Exit(Fail(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1' '#$CE#$C5' 512'));
  Spc := Boot[13];
  if (Spc = 0) or ((Spc and (Spc - 1)) <> 0) or (Spc > 128) then
    Exit(Fail(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7' '#$D5' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6''));
  Reserved := Get16(Boot, 14);
  if (Boot[16] <> FatCount) then
    Exit(Fail(#$CF#$DE#$A6#$CB#$D5#$A4#$D4#$D8#$D3#$D1' 2 '#$CB#$CF#$D0#$A6#$A7' FAT'));
  if (Get16(Boot, 17) <> 0) or (Get16(Boot, 19) <> 0) or (Get16(Boot, 22) <> 0) then
    Exit(Fail(#$D0#$CF#$CC#$D1' FAT12/16 '#$CE#$C5' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6''));
  if (Boot[21] <> $F8) then
    Exit(Fail(#$CF#$DE#$A6#$CB#$D5#$A4#$D4#$D8#$D3#$D1' media F8'));
  if Get32(Boot, 32) <> Sectors then
    Exit(Fail(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7' '#$D5' BPB '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CF#$C2#$CC#$C1#$D3#$D4#$C0''));
  FatSz := Get32(Boot, 36);
  if (FatSz = 0) or (Get16(Boot, 40) <> 0) or (Get16(Boot, 42) <> 0) then
    Exit(Fail(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$A6' '#$D0#$CF#$CC#$D1' FAT32 ('#$D2#$CF#$DA#$CD#$A6#$D2' FAT, '#$D0#$D2#$C1#$D0#$CF#$D2#$C3#$A6', '#$D7#$C5#$D2#$D3#$A6#$D1')'));
  RootCl := Get32(Boot, 44);
  if (RootCl <> 2) or (Get16(Boot, 48) <> FsInfoSector) or (Get16(Boot, 50) <> BackupBootSector) then
    Exit(Fail(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$A6' '#$CB#$CF#$D2#$A6#$CE#$D8', FSInfo '#$C1#$C2#$CF' '#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2''));
  if (Boot[66] <> $29) and (Boot[66] <> $28) then
    Exit(Fail(#$CE#$C5#$CD#$C1#$A4' '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$CF#$C7#$CF' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' BPB'));
  VolumeId := Get32(Boot, 67);
  TypeText := '';
  for I := 82 to 89 do
    TypeText := TypeText + Chr(Boot[I]);
  if TypeText <> 'FAT32   ' then
    Exit(Fail(#$D0#$CF#$CC#$C5' '#$D4#$C9#$D0#$D5' '#$E6#$F3' '#$CE#$C5' FAT32'));
  if Reserved < 8 then
    Exit(Fail(#$DA#$C1#$CD#$C1#$CC#$CF' '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$C9#$C8' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7''));
  if QWord(Reserved) + QWord(FatCount) * FatSz >= Sectors then
    Exit(Fail('FAT '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8''));
  DataStart := Reserved + FatCount * FatSz;
  Clusters := LongWord((Sectors - DataStart) div Spc);
  if Clusters < FatMinClusters then
    Exit(Fail(#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7' '#$CD#$C5#$CE#$DB#$C5' 65525: '#$C3#$C5' '#$CE#$C5' FAT32'));
  if Clusters > $0FFFFFF0 then
    Exit(Fail(#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7''));
  if QWord(FatSz) * 128 < QWord(Clusters) + 2 then
    Exit(Fail('FAT '#$DA#$C1#$CD#$C1#$CC#$C1' '#$C4#$CC#$D1' '#$DA#$C1#$D1#$D7#$CC#$C5#$CE#$CF#$A7' '#$CB#$A6#$CC#$D8#$CB#$CF#$D3#$D4#$A6' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7''));
  ClusterBytes := Spc * FatSectorSize;

  if not ReadAt(BackupBootSector, 1, Backup) then
    Exit;
  for I := 0 to FatSectorSize - 1 do
    if Backup[I] <> Boot[I] then
      Exit(Fail(#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C9#$CA' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$D7#$C1#$CC#$D8#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2' '#$D7#$A6#$C4#$D2#$A6#$DA#$CE#$D1#$A4#$D4#$D8#$D3#$D1''));

  if not ReadAt(FsInfoSector, 1, Info) then
    Exit;
  if (Get32(Info, 0) <> $41615252) or (Get32(Info, 484) <> $61417272) or
     (Get32(Info, 508) <> $AA550000) then
    Exit(Fail('FSInfo: '#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$A6' '#$D0#$A6#$C4#$D0#$C9#$D3#$C9''));

  if not ReadAt(Reserved, FatSz, FatBytes) then
    Exit;
  if not ReadAt(Reserved + FatSz, FatSz, FatBytes2) then
    Exit;
  for I := 0 to High(FatBytes) do
    if FatBytes[I] <> FatBytes2[I] then
      Exit(Fail(#$C4#$D7#$A6' '#$CB#$CF#$D0#$A6#$A7' FAT '#$D7#$A6#$C4#$D2#$A6#$DA#$CE#$D1#$C0#$D4#$D8#$D3#$D1''));
  SetLength(Fat, Clusters + 2);
  for C := 0 to Clusters + 1 do
    Fat[C] := Get32(FatBytes, C * 4);
  if ((Fat[0] and $0FFFFFFF) <> $0FFFFFF8) or ((Fat[1] and $0FFFFFFF) < $0FFFFFF8) then
    Exit(Fail('FAT[0]/FAT[1] '#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$A6''));

  SetLength(Visited, Clusters + 2);
  for C := 0 to Clusters + 1 do
    Visited[C] := False;
  if not Walk(RootCl, '', 0, 0) then
    Exit;

  { Кожен зайнятий запис FAT мусить бути досяжним, а л╕чильник FSInfo правдивим. }
  C := 0;
  for I := 2 to Clusters + 1 do
  begin
    if ((Fat[I] and $0FFFFFFF) <> 0) and (not Visited[I]) then
      Exit(Fail(#$CB#$CC#$C1#$D3#$D4#$C5#$D2' ' + IntToStr(I) + ' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$DA#$C1#$CA#$CE#$D1#$D4#$C9#$CD', '#$C1#$CC#$C5' '#$C4#$CF' '#$CE#$D8#$CF#$C7#$CF' '#$CE#$A6#$C8#$D4#$CF' '#$CE#$C5' '#$D7#$C5#$C4#$C5''));
    if (Fat[I] and $0FFFFFFF) = 0 then
      Inc(C);
  end;
  if (Get32(Info, 488) <> $FFFFFFFF) and (Get32(Info, 488) <> C) then
    Exit(Fail('FSInfo: '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D7#$A6#$CC#$D8#$CE#$C9#$C8' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$A6#$D7' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' FAT'));
  Err := '';
  Result := True;
end;

end.
