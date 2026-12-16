{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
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

{$IFDEF LINUX}
{ Use the libc *at family because FPC 3.2.2 exposes open(), but not openat().
  Every child is created relative to an already-open directory descriptor. }
function WsmOpenAt(DirFD: cint; const PathName: PChar; Flags: cint;
  Mode: TMode): cint; cdecl; external 'c' name 'openat';
function WsmMkdirAt(DirFD: cint; const PathName: PChar;
  Mode: TMode): cint; cdecl; external 'c' name 'mkdirat';
function WsmSymlinkAt(const Target: PChar; DirFD: cint;
  const LinkPath: PChar): cint; cdecl; external 'c' name 'symlinkat';
function WsmFchmod(FD: cint; Mode: TMode): cint; cdecl; external 'c' name 'fchmod';
{$ENDIF}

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

{$IFDEF LINUX}
{ Відкриває абсолютний каталог покомпонентно. Жоден ancestor не проходить
  через symlink: кожен крок відносний до вже перевіреного directory FD. }
function OpenDirectoryPathNoFollow(const DirPath: string): cint;
var
  FullPath, Component: string;
  I, StartAt: SizeInt;
  CurrentFD, NextFD: cint;
  St: Stat;
begin
  if (DirPath = '') or (Pos(#0, DirPath) > 0) then
    raise ENar.Create('порожній або некоректний шлях батьківського каталогу');

  FullPath := ExcludeTrailingPathDelimiter(ExpandFileName(DirPath));
  if FullPath = '' then
    FullPath := PathDelim;
  if (FullPath = '') or (FullPath[1] <> PathDelim) then
    raise ENar.Create('батьківський каталог не є абсолютним шляхом');

  CurrentFD := fpOpen(PChar(PathDelim),
    O_RDONLY or O_DIRECTORY or O_NOFOLLOW);
  if CurrentFD < 0 then
    raise ENar.Create('не вдалося відкрити кореневий каталог для безпечного NAR');

  try
    I := 2;
    while I <= Length(FullPath) do
    begin
      while (I <= Length(FullPath)) and (FullPath[I] = PathDelim) do
        Inc(I);
      StartAt := I;
      while (I <= Length(FullPath)) and (FullPath[I] <> PathDelim) do
        Inc(I);
      Component := Copy(FullPath, StartAt, I - StartAt);
      if (Component = '') or (Component = '.') then
        Continue;
      if Component = '..' then
        raise ENar.Create('батьківський шлях містить компонент ..');

      NextFD := WsmOpenAt(CurrentFD, PChar(Component),
        O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
      if NextFD < 0 then
        raise ENar.Create('openat відхилив компонент батьківського шляху: ' +
          Component + ' (errno ' + IntToStr(fpGetErrno) + ')');
      if (fpFStat(NextFD, St) <> 0) or not fpS_ISDIR(St.st_mode) then
      begin
        fpClose(NextFD);
        raise ENar.Create('компонент батьківського шляху не є звичайним каталогом: ' +
          Component);
      end;
      fpClose(CurrentFD);
      CurrentFD := NextFD;
    end;
    Result := CurrentFD;
    CurrentFD := -1;
  finally
    if CurrentFD >= 0 then
      fpClose(CurrentFD);
  end;
end;

{ NAR decoder anchored to directory descriptors. Directory names are opened
  with O_NOFOLLOW; regular files are created O_EXCL|O_NOFOLLOW and then
  verified with fstat. No descendant operation re-resolves an absolute path. }
procedure UnpackNodeAt(S: TStream; ParentFD: cint; const NodeName: string;
  Depth: LongInt; var NodeCount: LongInt; var Buffer: TNarIoBuffer);
var
  Typ, Tok, Name, Prev, Target: string;
  Len, Left: QWord;
  Exec: Boolean;
  ChildFD, FileFD: cint;
  St: Stat;
  N, Offset: Integer;
  Written: TSSize;
begin
  if Depth > NarMaxDepth then
    raise ENar.Create('архів має надмірну глибину дерева (понад ' +
      IntToStr(NarMaxDepth) + ')');
  if NodeCount >= NarMaxNodes then
    raise ENar.Create('архів має забагато вузлів (понад ' +
      IntToStr(NarMaxNodes) + ')');
  CheckName(NodeName);
  Inc(NodeCount);
  Expect(S, '(');
  Expect(S, 'type');
  Typ := GetStr(S);
  if Typ = 'directory' then
  begin
    if WsmMkdirAt(ParentFD, PChar(NodeName), &755) <> 0 then
      raise ENar.Create('не вдалось ексклюзивно створити каталог NAR «' +
        NodeName + '» (errno ' + IntToStr(fpGetErrno) + ')');
    ChildFD := WsmOpenAt(ParentFD, PChar(NodeName),
      O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
    if ChildFD < 0 then
      raise ENar.Create('не вдалося безпечно відкрити створений каталог NAR «' +
        NodeName + '» (errno ' + IntToStr(fpGetErrno) + ')');
    try
      if (fpFStat(ChildFD, St) <> 0) or not fpS_ISDIR(St.st_mode) then
        raise ENar.Create('відкритий вузол NAR не є каталогом: ' + NodeName);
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
        UnpackNodeAt(S, ChildFD, Name, Depth + 1, NodeCount, Buffer);
        Expect(S, ')');
      end;
    finally
      fpClose(ChildFD);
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

    { O_EXCL prevents replacement of an existing entry; O_NOFOLLOW makes a
      raced symlink fail instead of redirecting writes outside the staging tree. }
    FileFD := WsmOpenAt(ParentFD, PChar(NodeName),
      O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW, &600);
    if FileFD < 0 then
      raise ENar.Create('не вдалось ексклюзивно створити файл NAR «' +
        NodeName + '» (errno ' + IntToStr(fpGetErrno) + ')');
    try
      if (fpFStat(FileFD, St) <> 0) or not fpS_ISREG(St.st_mode) then
        raise ENar.Create('відкритий вузол NAR не є звичайним файлом: ' + NodeName);
      Left := Len;
      while Left > 0 do
      begin
        if Left > SizeOf(Buffer) then
          N := SizeOf(Buffer)
        else
          N := Integer(Left);
        if S.Read(Buffer, N) <> N then
          raise ENar.Create('архів обірвано');
        Offset := 0;
        while Offset < N do
        begin
          Written := fpWrite(FileFD, @Buffer[Offset], TSize(N - Offset));
          if Written <= 0 then
            raise ENar.Create('помилка запису файла NAR «' + NodeName +
              '» (errno ' + IntToStr(fpGetErrno) + ')');
          Inc(Offset, Written);
        end;
        Dec(Left, N);
      end;
      SkipPad(S, Len);
      if Exec then
      begin
        if WsmFchmod(FileFD, &755) <> 0 then
          raise ENar.Create('не вдалося встановити executable mode для «' +
            NodeName + '»');
      end
      else if WsmFchmod(FileFD, &644) <> 0 then
        raise ENar.Create('не вдалося встановити file mode для «' + NodeName + '»');
    finally
      fpClose(FileFD);
    end;
    Expect(S, ')');
  end
  else if Typ = 'symlink' then
  begin
    Expect(S, 'target');
    Target := GetStr(S);
    if Pos(#0, Target) > 0 then
      raise ENar.Create('ціль символьного посилання містить NUL');
    if WsmSymlinkAt(PChar(Target), ParentFD, PChar(NodeName)) <> 0 then
      raise ENar.Create('не вдалось створити symlink NAR «' + NodeName +
        '» (errno ' + IntToStr(fpGetErrno) + ')');
    Expect(S, ')');
  end
  else
    raise ENar.Create('невідомий тип вузла «' + Typ + '»');
end;
{$ENDIF}

{$IFNDEF LINUX}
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
{$ENDIF}

procedure NarUnpack(S: TStream; const Dir: string);
{$IFDEF LINUX}
var
  TargetPath, ParentPath, NodeName: string;
  ParentFD, NodeCount: LongInt;
  Buffer: TNarIoBuffer;
begin
  TargetPath := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  if TargetPath = '' then
    TargetPath := PathDelim;
  if TargetPath = PathDelim then
    raise ENar.Create('не можна розпакувати NAR у корінь файлової системи');
  NodeName := ExtractFileName(TargetPath);
  ParentPath := ExtractFileDir(TargetPath);
  if ParentPath = '' then
    ParentPath := PathDelim;
  CheckName(NodeName);
  ParentFD := OpenDirectoryPathNoFollow(ParentPath);
  try
    NodeCount := 0;
    Expect(S, Magic);
    UnpackNodeAt(S, ParentFD, NodeName, 0, NodeCount, Buffer);
    if S.Position <> S.Size then
      raise ENar.Create('після архіву є зайві дані');
  finally
    fpClose(ParentFD);
  end;
end;
{$ELSE}
var
  NodeCount: LongInt;
  Buffer: TNarIoBuffer;
begin
  if DirectoryExists(Dir) or FileExists(Dir) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + Dir);
  NodeCount := 0;
  Expect(S, Magic);
  UnpackNode(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount, Buffer);
  if S.Position <> S.Size then
    raise ENar.Create('після архіву є зайві дані');
end;
{$ENDIF}

procedure RemoveTree(const Dir: string);
var
  SR: TSearchRec;
  P: string;
begin
  if IsLink(Dir) then
  begin
    DeleteFile(Dir);
    Exit;
  end;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        P := IncludeTrailingPathDelimiter(Dir) + SR.Name;
        if IsLink(P) then
          DeleteFile(P)
        else if (SR.Attr and faDirectory) <> 0 then
          RemoveTree(P)
        else
          DeleteFile(P);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  RemoveDir(Dir);
end;

{ Створює приватний staging-каталог для потокового хешування NAR.
  На Unix права 0700 задаються атомарно під час mkdir. }
function CreateNarHashScratchDir: string;
var
  TempDir, Base, Candidate: string;
  I: LongInt;
begin
  TempDir := GetTempDir;
  if TempDir = '' then
    raise ENar.Create('система не повернула каталог для тимчасового NAR hash');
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
  raise ENar.Create('не знайдено вільного приватного NAR hash staging у ' + GetTempDir);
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
