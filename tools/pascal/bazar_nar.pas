{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  bazar_nar: детермінований архів папки (NAR) для bazar.
  Формат і правила розпакування описані в bazar.pas.
}
{$mode objfpc}{$H+}
unit bazar_nar;

interface

uses
  SysUtils, Classes;

const
  Magic = 'nix-archive-1';
  NarMaxDepth = 256;
  NarMaxNodes = 65536;
  NarMaxToken = 1 shl 20;

type
  ENar = class(Exception);

procedure NarPack(const Dir: string; S: TStream);
{ Нормалізований абсолютний temp path Bazar без кінцевого PathDelim. }
function BazarTempDirectory: string;
{ Потокове SHA-256 NAR-представлення каталогу через приватний scratch-файл. }
function NarHash(const Dir: string): string;
{ Розпаковує в нову (неіснуючу) папку Dir; наявну не перезаписує. }
procedure NarUnpack(S: TStream; const Dir: string);
function NarTokenLengthAllowed(Len: QWord): Boolean;
procedure PutStr(S: TStream; const T: string);
function IsLink(const Path: string): Boolean;
function PathExistsNoFollow(const Path: string): Boolean;
{ True only for an ordinary file (uses lstat on Unix; does not follow symlinks). }
function IsRegularFile(const Path: string): Boolean;
function IsExec(const Path: string): Boolean;
function LinkTarget(const Path: string): string;
function ByteLess(const A, B: string): Integer;
{ Видаляє дерево, не ходячи за символьними посиланнями. }
procedure RemoveTree(const Dir: string);

implementation

uses
  bazar_sha256
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

type
  { One scratch buffer shared by the whole recursive decoder; allocating 64 KiB
    in every recursive frame overflows the default process stack at deep paths. }
  TNarIoBuffer = array[0..65535] of Byte;

{ ---------- запис ---------- }

procedure PutU64(S: TStream; V: QWord);
var
  B: array[0..7] of Byte;
  I: Integer;
begin
  for I := 0 to 7 do
  begin
    B[I] := V and $FF;
    V := V shr 8;
  end;
  S.WriteBuffer(B, 8);
end;

procedure PutPad(S: TStream; Len: QWord);
var
  Z: array[0..7] of Byte;
  N: Integer;
begin
  N := Integer((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    FillChar(Z, SizeOf(Z), 0);
    S.WriteBuffer(Z, N);
  end;
end;

function NarTokenLengthAllowed(Len: QWord): Boolean;
begin
  Result := Len <= NarMaxToken;
end;

procedure PutStr(S: TStream; const T: string);
begin
  if not NarTokenLengthAllowed(QWord(Length(T))) then
    raise ENar.Create('службовий рядок NAR завеликий (понад 1 MiB)');
  PutU64(S, Length(T));
  if Length(T) > 0 then
    S.WriteBuffer(T[1], Length(T));
  PutPad(S, Length(T));
end;

function IsLink(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpLStat(Path, St) = 0) and fpS_ISLNK(St.st_mode);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function PathExistsNoFollow(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := fpLStat(Path, St) = 0;
end;
{$ELSE}
begin
  Result := FileExists(Path) or DirectoryExists(Path);
end;
{$ENDIF}

function IsRegularFile(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpLStat(Path, St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  Result := FileExists(Path) and (not DirectoryExists(Path)) and (not IsLink(Path));
end;
{$ENDIF}

function IsExec(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpStat(Path, St) = 0) and ((St.st_mode and S_IXUSR) <> 0);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function LinkTarget(const Path: string): string;
begin
{$IFDEF UNIX}
  Result := fpReadLink(Path);
{$ELSE}
  Result := '';
{$ENDIF}
end;

function ByteLess(const A, B: string): Integer;
begin
  Result := CompareStr(A, B);   { побайтове порівняння: порядок однаковий на всіх системах }
end;

procedure SiftDownNames(L: TStringList; Start, Count: Integer);
var
  Root, Child: Integer;
  T: string;
begin
  Root := Start;
  while Root * 2 + 1 < Count do
  begin
    Child := Root * 2 + 1;
    if (Child + 1 < Count) and (ByteLess(L[Child], L[Child + 1]) < 0) then
      Inc(Child);
    if ByteLess(L[Root], L[Child]) >= 0 then
      Break;
    T := L[Root];
    L[Root] := L[Child];
    L[Child] := T;
    Root := Child;
  end;
end;

{ Heapsort: deterministic byte order with O(n log n) worst-case work.
  Insertion sort made a directory with 65k entries a quadratic CPU trap. }
procedure SortNames(L: TStringList);
var
  Start, Finish: Integer;
  T: string;
begin
  if L.Count < 2 then
    Exit;
  for Start := (L.Count div 2) - 1 downto 0 do
    SiftDownNames(L, Start, L.Count);
  for Finish := L.Count - 1 downto 1 do
  begin
    T := L[0];
    L[0] := L[Finish];
    L[Finish] := T;
    SiftDownNames(L, 0, Finish);
  end;
end;

procedure CheckName(const N: string); forward;

procedure PackNode(S: TStream; const Path: string; Depth: LongInt;
  var NodeCount: LongInt);
var
  F: TFileStream;
  Names: TStringList;
  SR: TSearchRec;
  I: Integer;
  Size: Int64;
begin
  if Depth > NarMaxDepth then
    raise ENar.Create('дерево для NAR має надмірну глибину (понад ' +
      IntToStr(NarMaxDepth) + ')');
  if NodeCount >= NarMaxNodes then
    raise ENar.Create('дерево для NAR має забагато вузлів (понад ' +
      IntToStr(NarMaxNodes) + ')');
  Inc(NodeCount);
  PutStr(S, '(');
  PutStr(S, 'type');
  if IsLink(Path) then
  begin
    PutStr(S, 'symlink');
    PutStr(S, 'target');
    PutStr(S, LinkTarget(Path));
  end
  else if DirectoryExists(Path) then
  begin
    PutStr(S, 'directory');
    Names := TStringList.Create;
    try
      if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SR) <> 0 then
        raise ENar.Create('не вдалося перелічити каталог для NAR: ' + Path);
      try
        repeat
          if (SR.Name <> '.') and (SR.Name <> '..') then
          begin
            { Обмежуємо пам'ять до накопичення всіх імен каталогу. }
            if NodeCount + Names.Count >= NarMaxNodes then
              raise ENar.Create('дерево для NAR має забагато вузлів (понад ' +
                IntToStr(NarMaxNodes) + ')');
            Names.Add(SR.Name);
          end;
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
      SortNames(Names);
      for I := 0 to Names.Count - 1 do
      begin
        { Пакувальник і розпаковувач мають приймати ту саму переносиму граматику імен. }
        CheckName(Names[I]);
        PutStr(S, 'entry');
        PutStr(S, '(');
        PutStr(S, 'name');
        PutStr(S, Names[I]);
        PutStr(S, 'node');
        PackNode(S, IncludeTrailingPathDelimiter(Path) + Names[I],
          Depth + 1, NodeCount);
        PutStr(S, ')');
      end;
    finally
      Names.Free;
    end;
  end
  else if IsRegularFile(Path) then
  begin
    PutStr(S, 'regular');
    if IsExec(Path) then
    begin
      PutStr(S, 'executable');
      PutStr(S, '');
    end;
    PutStr(S, 'contents');
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      Size := F.Size;
      PutU64(S, QWord(Size));
      if Size > 0 then
        S.CopyFrom(F, Size);
      PutPad(S, QWord(Size));
    finally
      F.Free;
    end;
  end
  else
    raise ENar.Create('непідтримуваний тип файлової системи у NAR: ' + Path +
      ' (дозволено: звичайний файл, каталог або symlink)');
  PutStr(S, ')');
end;

procedure NarPack(const Dir: string; S: TStream);
var
  NodeCount: LongInt;
begin
  if not (DirectoryExists(Dir) or FileExists(Dir)) then
    raise ENar.Create('немає що пакувати: ' + Dir);
  NodeCount := 0;
  PutStr(S, Magic);
  PackNode(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount);
end;

{ ---------- читання ---------- }

function GetU64(S: TStream): QWord;
var
  B: array[0..7] of Byte;
  I: Integer;
begin
  if S.Read(B, 8) <> 8 then
    raise ENar.Create('архів обірвано');
  Result := 0;
  for I := 7 downto 0 do
    Result := (Result shl 8) or B[I];
end;

procedure SkipPad(S: TStream; Len: QWord);
var
  Z: array[0..7] of Byte;
  N, I: Integer;
begin
  N := Integer((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    if S.Read(Z, N) <> N then
      raise ENar.Create('архів обірвано');
    for I := 0 to N - 1 do
      if Z[I] <> 0 then
        raise ENar.Create('доповнення не з нулів');
  end;
end;

function GetStr(S: TStream): string;
var
  L: QWord;
begin
  L := GetU64(S);
  if not NarTokenLengthAllowed(L) then
    raise ENar.Create('рядок завеликий');
  SetLength(Result, Integer(L));
  if L > 0 then
    if S.Read(Result[1], Integer(L)) <> Integer(L) then
      raise ENar.Create('архів обірвано');
  SkipPad(S, L);
end;

procedure Expect(S: TStream; const Want: string);
var
  Got: string;
begin
  Got := GetStr(S);
  if Got <> Want then
    raise ENar.Create('очікувалось «' + Want + '», знайдено «' + Got + '»');
end;

procedure CheckName(const N: string);
begin
  if (N = '') or (N = '.') or (N = '..') or (Pos('/', N) > 0) or (Pos('\', N) > 0) or (Pos(#0, N) > 0) then
    raise ENar.Create('недопустиме ім''я в архіві: «' + N + '»');
end;


{ Validate the complete archive before creating any filesystem nodes.
  In particular, a node-count bomb must be rejected during this allocation-free
  pass, not after creating tens of thousands of directories in the staging tree. }
procedure ValidateNode(S: TStream; Depth: LongInt; var NodeCount: LongInt);
var
  Typ, Tok, Name, Prev, Target: string;
  Len, Remaining: QWord;
begin
  if Depth > NarMaxDepth then
    raise ENar.Create('архів має надмірну глибину дерева (понад ' +
      IntToStr(NarMaxDepth) + ')');
  if NodeCount >= NarMaxNodes then
    raise ENar.Create('архів має забагато вузлів (понад ' +
      IntToStr(NarMaxNodes) + ')');
  Inc(NodeCount);

  Expect(S, '(');
  Expect(S, 'type');
  Typ := GetStr(S);
  if Typ = 'directory' then
  begin
    Prev := '';
    while True do
    begin
      Tok := GetStr(S);
      if Tok = ')' then
        Exit;
      if Tok <> 'entry' then
        raise ENar.Create('очікувалось entry або «)», знайдено «' + Tok + '»');
      Expect(S, '(');
      Expect(S, 'name');
      Name := GetStr(S);
      CheckName(Name);
      if (Prev <> '') and (ByteLess(Prev, Name) >= 0) then
        raise ENar.Create('імена в папці не за порядком: «' + Name + '»');
      Prev := Name;
      Expect(S, 'node');
      ValidateNode(S, Depth + 1, NodeCount);
      Expect(S, ')');
    end;
  end
  else if Typ = 'regular' then
  begin
    Tok := GetStr(S);
    if Tok = 'executable' then
    begin
      Expect(S, '');
      Tok := GetStr(S);
    end;
    if Tok <> 'contents' then
      raise ENar.Create('очікувалось contents, знайдено «' + Tok + '»');
    Len := GetU64(S);
    if S.Position > S.Size then
      raise ENar.Create('архів обірвано');
    Remaining := QWord(S.Size - S.Position);
    if Len > Remaining then
      raise ENar.Create('архів обірвано');
    if Len > 0 then
      S.Seek(Int64(Len), soCurrent);
    SkipPad(S, Len);
    Expect(S, ')');
  end
  else if Typ = 'symlink' then
  begin
    Expect(S, 'target');
    Target := GetStr(S);
    if Pos(#0, Target) > 0 then
      raise ENar.Create('ціль символьного посилання містить NUL');
    Expect(S, ')');
  end
  else
    raise ENar.Create('невідомий тип вузла «' + Typ + '»');
end;

procedure UnpackNode(S: TStream; const Path: string; Depth: LongInt;
  var NodeCount: LongInt; var Buffer: TNarIoBuffer);
var
  Typ, Tok, Name, Prev, Target: string;
  Len, Left: QWord;
  Exec: Boolean;
  F: TFileStream;
  N: Integer;
begin
  if Depth > NarMaxDepth then
    raise ENar.Create('архів має надмірну глибину дерева (понад ' +
      IntToStr(NarMaxDepth) + ')');
  if NodeCount >= NarMaxNodes then
    raise ENar.Create('архів має забагато вузлів (понад ' +
      IntToStr(NarMaxNodes) + ')');
  Inc(NodeCount);
  Expect(S, '(');
  Expect(S, 'type');
  Typ := GetStr(S);
  if Typ = 'directory' then
  begin
    if not CreateDir(Path) then
      raise ENar.Create('не вдалось створити папку ' + Path);
    Prev := '';
    while True do
    begin
      Tok := GetStr(S);
      if Tok = ')' then
        Exit;
      if Tok <> 'entry' then
        raise ENar.Create('очікувалось entry або «)», знайдено «' + Tok + '»');
      Expect(S, '(');
      Expect(S, 'name');
      Name := GetStr(S);
      CheckName(Name);
      if (Prev <> '') and (ByteLess(Prev, Name) >= 0) then
        raise ENar.Create('імена в папці не за порядком: «' + Name + '»');
      Prev := Name;
      Expect(S, 'node');
      UnpackNode(S, IncludeTrailingPathDelimiter(Path) + Name, Depth + 1, NodeCount, Buffer);
      Expect(S, ')');
    end;
  end
  else if Typ = 'regular' then
  begin
    Exec := False;
    Tok := GetStr(S);
    if Tok = 'executable' then
    begin
      Expect(S, '');
      Exec := True;
      Tok := GetStr(S);
    end;
    if Tok <> 'contents' then
      raise ENar.Create('очікувалось contents, знайдено «' + Tok + '»');
    Len := GetU64(S);
    F := TFileStream.Create(Path, fmCreate);
    try
      Left := Len;
      while Left > 0 do
      begin
        if Left > SizeOf(Buffer) then N := SizeOf(Buffer) else N := Integer(Left);
        if S.Read(Buffer, N) <> N then
          raise ENar.Create('архів обірвано');
        F.WriteBuffer(Buffer, N);
        Dec(Left, N);
      end;
    finally
      F.Free;
    end;
    SkipPad(S, Len);
{$IFDEF UNIX}
    if Exec then
      fpChmod(Path, &755)
    else
      fpChmod(Path, &644);
{$ELSE}
    if Exec then;
{$ENDIF}
    Expect(S, ')');
  end
  else if Typ = 'symlink' then
  begin
    Expect(S, 'target');
    Target := GetStr(S);
    { POSIX приймає symlink target як C-рядок: вбудований NUL тихо обрізав би
      значення й робив би розпаковане дерево відмінним від байтів NAR. }
    if Pos(#0, Target) > 0 then
      raise ENar.Create('ціль символьного посилання містить NUL');
{$IFDEF UNIX}
    if fpSymlink(PChar(Target), PChar(Path)) <> 0 then
      raise ENar.Create('не вдалось створити посилання ' + Path);
{$ELSE}
    raise ENar.Create('символьні посилання тут не підтримуються: ' + Path);
{$ENDIF}
    Expect(S, ')');
  end
  else
    raise ENar.Create('невідомий тип вузла «' + Typ + '»');
end;

procedure NarUnpack(S: TStream; const Dir: string);
var
  NodeCount: LongInt;
  Buffer: TNarIoBuffer;
  ArchiveStart: Int64;
begin
  if DirectoryExists(Dir) or FileExists(Dir) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + Dir);

  { First pass is allocation-free: depth, node count, field order, names,
    payload bounds, padding, links and trailing bytes are checked before mkdir. }
  ArchiveStart := S.Position;
  NodeCount := 0;
  Expect(S, Magic);
  ValidateNode(S, 0, NodeCount);
  if S.Position <> S.Size then
    raise ENar.Create('після архіву є зайві дані');

  { Only a fully validated archive can reach the filesystem-writing pass. }
  S.Position := ArchiveStart;
  Expect(S, Magic);
  NodeCount := 0;
  UnpackNode(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount, Buffer);
  if S.Position <> S.Size then
    raise ENar.Create('після архіву є зайві дані');
end;


{ Delete one directory entry without RTL path rewriting. On Unix, a backslash
  is a valid filename byte and must not be treated as a path separator. }
function UnlinkPath(const Path: string): Boolean;
begin
{$IFDEF UNIX}
  Result := fpUnlink(PChar(Path)) = 0;
{$ELSE}
  Result := DeleteFile(Path);
{$ENDIF}
end;


{ Snapshot raw directory entry names. FindFirst's ExtractFileName path handling
  can truncate a legal Unix filename at a literal backslash, so Unix must use
  dirent.d_name directly. }
procedure SnapshotDirectoryNames(const Dir: string; Names: TStrings);
{$IFDEF UNIX}
var
  Directory: PDir;
  Entry: PDirent;
  Name: string;
begin
  Directory := fpOpenDir(PChar(Dir));
  if Directory = nil then
    raise ENar.Create('не вдалося відкрити каталог для очищення: ' + Dir);
  try
    repeat
      Entry := fpReadDir(Directory^);
      if Entry = nil then
        Break;
      Name := StrPas(PChar(@Entry^.d_name[0]));
      if (Name <> '.') and (Name <> '..') then
        Names.Add(Name);
    until False;
  finally
    fpCloseDir(Directory^);
  end;
end;
{$ELSE}
var
  SR: TSearchRec;
  Found: Integer;
begin
  Found := FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR);
  if Found <> 0 then
    raise ENar.Create('не вдалося перелічити каталог для очищення: ' + Dir);
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
        Names.Add(SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;
{$ENDIF}

procedure RemoveTree(const Dir: string);
var
  Names: TStringList;
  P: string;
  I: Integer;
  TraceRemove, Removed: Boolean;
  StillExists: Boolean;
begin
  TraceRemove := GetEnvironmentVariable('BAZAR_TRACE_REMOVE') = '1';
  if TraceRemove then
    WriteLn('remove-tree enter path=', Dir,
      ' dir=', BoolToStr(DirectoryExists(Dir), True),
      ' file=', BoolToStr(FileExists(Dir), True),
      ' link=', BoolToStr(IsLink(Dir), True));
  if IsLink(Dir) then
  begin
    Removed := UnlinkPath(Dir);
    StillExists := PathExistsNoFollow(Dir);
    if TraceRemove then
      WriteLn('remove-tree unlink path=', Dir,
        ' returned=', BoolToStr(Removed, True),
        ' still-exists=', BoolToStr(StillExists, True));
    if StillExists then
      raise ENar.Create('не вдалося видалити symlink під час очищення: ' + Dir);
    Exit;
  end;
  if not DirectoryExists(Dir) then
  begin
    if FileExists(Dir) then
    begin
      Removed := UnlinkPath(Dir);
      StillExists := PathExistsNoFollow(Dir);
      if TraceRemove then
        WriteLn('remove-tree unlink path=', Dir,
          ' returned=', BoolToStr(Removed, True),
          ' still-exists=', BoolToStr(StillExists, True));
      if StillExists then
        raise ENar.Create('не вдалося видалити файл під час очищення: ' + Dir);
    end;
    Exit;
  end;

  { WASI FindFirst/FindNext uses RTL directory state that is not re-entrant.
    Snapshot names and close the parent search handle before descending into
    child directories; otherwise a nested FindFirst can clobber the parent. }
  Names := TStringList.Create;
  try
    SnapshotDirectoryNames(Dir, Names);
    if TraceRemove then
      WriteLn('remove-tree snapshot path=', Dir, ' names=', Names.Count);

    for I := 0 to Names.Count - 1 do
    begin
      P := IncludeTrailingPathDelimiter(Dir) + Names[I];
      if TraceRemove then
        WriteLn('remove-tree child path=', P,
          ' dir=', BoolToStr(DirectoryExists(P), True),
          ' file=', BoolToStr(FileExists(P), True),
          ' link=', BoolToStr(IsLink(P), True));

      if IsLink(P) then
      begin
        Removed := UnlinkPath(P);
        StillExists := PathExistsNoFollow(P);
        if TraceRemove then
          WriteLn('remove-tree unlink path=', P,
            ' returned=', BoolToStr(Removed, True),
            ' still-exists=', BoolToStr(StillExists, True));
        if StillExists then
          raise ENar.Create('не вдалося видалити symlink під час очищення: ' + P);
      end
      else if DirectoryExists(P) then
        RemoveTree(P)
      else if FileExists(P) or PathExistsNoFollow(P) then
      begin
        Removed := UnlinkPath(P);
        StillExists := PathExistsNoFollow(P);
        if TraceRemove then
          WriteLn('remove-tree unlink path=', P,
            ' returned=', BoolToStr(Removed, True),
            ' still-exists=', BoolToStr(StillExists, True));
        if StillExists then
          raise ENar.Create('не вдалося видалити файл або спеціальний вузол: ' + P);
      end;
    end;
  finally
    Names.Free;
  end;

  Removed := RemoveDir(Dir);
  StillExists := PathExistsNoFollow(Dir);
  if TraceRemove then
    WriteLn('remove-tree rmdir path=', Dir,
      ' returned=', BoolToStr(Removed, True),
      ' still-exists=', BoolToStr(StillExists, True));
  if StillExists then
    raise ENar.Create('не вдалося видалити каталог під час очищення: ' + Dir);
end;


function BazarTempDirectory: string;
var
  Candidate: string;
begin
{$IFDEF WSM_WASI}
  { The WASI RTL may return an empty/non-canonical GetTempDir. Prefer the
    explicit guest path supplied by the host, never a host filesystem path. }
  Candidate := GetEnvironmentVariable('TMPDIR');
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := GetEnvironmentVariable('TEMP');
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := GetEnvironmentVariable('TMP');
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := '/tmp';
{$ELSE}
  Candidate := GetTempDir;
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := GetEnvironmentVariable('TMPDIR');
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := GetEnvironmentVariable('TEMP');
  if (Candidate = '') or not DirectoryExists(Candidate) then
    Candidate := GetEnvironmentVariable('TMP');
{$ENDIF}
  if (Candidate = '') or not DirectoryExists(Candidate) then
    raise ENar.Create('не знайдено доступний каталог тимчасових файлів');
  Candidate := ExpandFileName(Candidate);
{$IFDEF WSM_WASI}
  { WASI's guest paths have one root; collapse duplicate leading separators. }
  while (Length(Candidate) > 1) and
        (Candidate[1] = PathDelim) and (Candidate[2] = PathDelim) do
    Delete(Candidate, 1, 1);
{$ENDIF}
  { Return one canonical form: no trailing separator (except filesystem root). }
  while (Length(Candidate) > 1) and
        (Candidate[Length(Candidate)] = PathDelim) do
    Delete(Candidate, Length(Candidate), 1);
  Result := Candidate;
end;

{ Створює приватний staging-каталог для потокового хешування NAR.
  На Unix права 0700 задаються атомарно під час mkdir. }
function CreateNarHashScratchDir: string;
var
  TempDir, Base, Candidate: string;
  I: LongInt;
begin
  TempDir := BazarTempDirectory;
  Base := IncludeTrailingPathDelimiter(TempDir) +
    '.bazar-nar-hash-' + IntToStr(GetTickCount64);
  for I := 0 to 999 do
  begin
    Candidate := Base + '-' + IntToStr(I);
{$IFDEF UNIX}
    if fpMkdir(PChar(Candidate), &700) = 0 then
      Exit(Candidate);
{$ELSE}
    if CreateDir(Candidate) then
      Exit(Candidate);
{$ENDIF}
    if not (DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)) then
      raise ENar.Create('не вдалося створити приватний NAR hash staging: ' + Candidate);
  end;
  raise ENar.Create('не знайдено вільного приватного NAR hash staging у ' + TempDir);
end;

{ Хешує NAR через тимчасовий файл: пам'ять не зростає разом із розміром пакета. }
function NarHash(const Dir: string): string;
var
  Stage, Payload: string;
  F: TFileStream;
begin
  Stage := CreateNarHashScratchDir;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload.nar';
  try
    F := TFileStream.Create(Payload, fmCreate);
    try
      NarPack(Dir, F);
    finally
      F.Free;
    end;

    F := TFileStream.Create(Payload, fmOpenRead or fmShareDenyWrite);
    try
      Result := Sha256Stream(F);
    finally
      F.Free;
    end;
  finally
    RemoveTree(Stage);
  end;
end;

end.
