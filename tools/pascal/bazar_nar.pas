{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar_nar: детермінований архів папки (NAR) для bazar.
  Формат і правила розпакування описані в bazar.pas.
}
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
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
{ Правило імен записів NAR: порожнє ім'я, «.», «..», будь-який «/», «\» і NUL
  заборонені. Експортовано, щоб самотест перевіряв рівно це правило — так само,
  як його перевіряє спільна таблиця ecosystem/scripts/spilne/nar-imena.tsv. }
procedure CheckName(const N: string);
procedure PutStr(S: TStream; const T: string);
function IsLink(const Path: string): Boolean;
function PathExistsNoFollow(const Path: string): Boolean;
{ True only for an ordinary file (uses lstat on Unix; does not follow symlinks). }
function IsRegularFile(const Path: string): Boolean;
function IsExec(const Path: string): Boolean;
function LinkTarget(const Path: string): string;
function ByteLess(const A, B: RawByteString): Integer;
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

function ByteLess(const A, B: RawByteString): Integer;
var
  I, CommonLength: SizeInt;
begin
  { NAR імена — байтові послідовності, не мовний текст. Не передавати їх
    через CompareStr: порядок має бути однаковим за будь-якої codepage. }
  if Length(A) < Length(B) then
    CommonLength := Length(A)
  else
    CommonLength := Length(B);
  for I := 1 to CommonLength do
  begin
    if Ord(A[I]) < Ord(B[I]) then
    begin
      Result := -1;
      Exit;
    end;
    if Ord(A[I]) > Ord(B[I]) then
    begin
      Result := 1;
      Exit;
    end;
  end;
  if Length(A) < Length(B) then
    Result := -1
  else if Length(A) > Length(B) then
    Result := 1
  else
    Result := 0;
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
    raise ENar.Create('очікувалось "' + Want + '", знайдено "' + Got + '"');
end;

procedure CheckName(const N: string);
begin
  if (N = '') or (N = '.') or (N = '..') or (Pos('/', N) > 0) or (Pos('\', N) > 0) or (Pos(#0, N) > 0) then
    raise ENar.Create('недопустиме ім''я в архіві: "' + N + '"');
end;

{$IFNDEF UNIX}
procedure UnpackNodePath(S: TStream; const Path: string; Depth: LongInt;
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
        raise ENar.Create('очікувалось entry або ")", знайдено "' + Tok + '"');
      Expect(S, '(');
      Expect(S, 'name');
      Name := GetStr(S);
      CheckName(Name);
      if (Prev <> '') and (ByteLess(Prev, Name) >= 0) then
        raise ENar.Create('імена в папці не за порядком: "' + Name + '"');
      Prev := Name;
      Expect(S, 'node');
      UnpackNodePath(S, IncludeTrailingPathDelimiter(Path) + Name, Depth + 1, NodeCount, Buffer);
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
      raise ENar.Create('очікувалось contents, знайдено "' + Tok + '"');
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
    raise ENar.Create('невідомий тип вузла "' + Typ + '"');
end;

{$ENDIF} { not UNIX }

{$IFDEF UNIX}
{ The path-based RTL helpers above are not suitable for unpacking an untrusted
  tree: a concurrent symlink swap can redirect a later open. Keep every child
  lookup relative to a directory descriptor and never follow a symlink. }
function BazarOpenAt(DirFD: cint; Path: PChar; Flags: cint; Mode: cuint): cint;
  cdecl; external 'c' name 'openat';
function BazarMkdirAt(DirFD: cint; Path: PChar; Mode: cuint): cint;
  cdecl; external 'c' name 'mkdirat';
function BazarSymlinkAt(Target: PChar; DirFD: cint; LinkPath: PChar): cint;
  cdecl; external 'c' name 'symlinkat';
function BazarFChmod(FD: cint; Mode: cuint): cint;
  cdecl; external 'c' name 'fchmod';

procedure RaiseUnpackSystemError(const Operation, Name: string);
var
  Err: cint;
begin
  Err := fpGetErrno;
  raise ENar.Create(Operation + ' "' + Name + '" (errno ' + IntToStr(Err) + ')');
end;

{ Walk an absolute path one component at a time. O_NOFOLLOW applies to every
  component, not merely the final directory passed to NarUnpack. }
function OpenDirectoryPathNoFollow(const Path: string): cint;
var
  AbsolutePath, Rest, Part, RootPath: string;
  SlashAt: SizeInt;
  NextFD: cint;
begin
  AbsolutePath := ExpandFileName(Path);
  while (Length(AbsolutePath) > 1) and
    (AbsolutePath[Length(AbsolutePath)] = PathDelim) do
    Delete(AbsolutePath, Length(AbsolutePath), 1);
  if AbsolutePath = '' then
    raise ENar.Create('порожній шлях до батьківського каталогу розпакування');
  if AbsolutePath[1] <> PathDelim then
    raise ENar.Create('шлях батьківського каталогу не є абсолютним: ' + Path);
  RootPath := PathDelim;
  Result := fpOpen(PChar(RootPath), O_RDONLY or O_DIRECTORY or O_NOFOLLOW);
  if Result < 0 then
    RaiseUnpackSystemError('не вдалося відкрити корінь файлової системи', PathDelim);
  if AbsolutePath = PathDelim then
    Exit;
  Rest := Copy(AbsolutePath, 2, MaxInt);
  try
    while Rest <> '' do
    begin
      SlashAt := Pos(PathDelim, Rest);
      if SlashAt = 0 then
      begin
        Part := Rest;
        Rest := '';
      end
      else
      begin
        Part := Copy(Rest, 1, SlashAt - 1);
        Rest := Copy(Rest, SlashAt + 1, MaxInt);
      end;
      if Part = '' then
        Continue;
      if (Part = '.') or (Part = '..') or (Pos(#0, Part) > 0) then
        raise ENar.Create('небезпечний компонент шляху каталогу: ' + Part);
      NextFD := BazarOpenAt(Result, PChar(Part),
        O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
      if NextFD < 0 then
        RaiseUnpackSystemError('компонент шляху не є звичайним каталогом або є symlink', Part);
      fpClose(Result);
      Result := NextFD;
    end;
  except
    fpClose(Result);
    Result := -1;
    raise;
  end;
end;

procedure WriteFDAll(FD: cint; var Buffer: TNarIoBuffer; Count: SizeInt);
var
  Done: SizeInt;
  Written: TsSize;
begin
  Done := 0;
  while Done < Count do
  begin
    { fpWrite's untyped-buffer overload takes the address of Buffer[Done]. }
    Written := fpWrite(FD, Buffer[Done], Count - Done);
    if Written < 0 then
      RaiseUnpackSystemError('не вдалося записати файл NAR', 'відкритий дескриптор');
    if Written = 0 then
      raise ENar.Create('короткий запис файла NAR');
    Inc(Done, Written);
  end;
end;

procedure UnpackNodeAt(S: TStream; ParentFD: cint; const Name: string;
  Depth: LongInt; var NodeCount: LongInt; var Buffer: TNarIoBuffer);
var
  Typ, Tok, EntryName, Prev, Target: string;
  Len, Left: QWord;
  Exec: Boolean;
  NodeFD, FileFD: cint;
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
    if BazarMkdirAt(ParentFD, PChar(Name), &700) <> 0 then
      RaiseUnpackSystemError('не вдалося ексклюзивно створити каталог NAR', Name);
    NodeFD := BazarOpenAt(ParentFD, PChar(Name),
      O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
    if NodeFD < 0 then
      RaiseUnpackSystemError('не вдалося відкрити створений каталог NAR', Name);
    try
      Prev := '';
      while True do
      begin
        Tok := GetStr(S);
        if Tok = ')' then
          Break;
        if Tok <> 'entry' then
          raise ENar.Create('очікувалось entry або ")", знайдено "' + Tok + '"');
        Expect(S, '(');
        Expect(S, 'name');
        EntryName := GetStr(S);
        CheckName(EntryName);
        if (Prev <> '') and (ByteLess(Prev, EntryName) >= 0) then
          raise ENar.Create('імена в папці не за порядком: "' + EntryName + '"');
        Prev := EntryName;
        Expect(S, 'node');
        UnpackNodeAt(S, NodeFD, EntryName, Depth + 1, NodeCount, Buffer);
        Expect(S, ')');
      end;
      { Directories are kept private while being populated. Their final mode
        matches the historical Bazar/Guix unpack convention. }
      if BazarFChmod(NodeFD, &755) <> 0 then
        RaiseUnpackSystemError('не вдалося встановити права каталогу NAR', Name);
    finally
      fpClose(NodeFD);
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
      raise ENar.Create('очікувалось contents, знайдено "' + Tok + '"');
    Len := GetU64(S);
    FileFD := BazarOpenAt(ParentFD, PChar(Name),
      O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW, &600);
    if FileFD < 0 then
      RaiseUnpackSystemError('не вдалося ексклюзивно створити файл NAR', Name);
    try
      Left := Len;
      while Left > 0 do
      begin
        if Left > SizeOf(Buffer) then N := SizeOf(Buffer) else N := Integer(Left);
        if S.Read(Buffer, N) <> N then
          raise ENar.Create('архів обірвано');
        WriteFDAll(FileFD, Buffer, N);
        Dec(Left, N);
      end;
      if Exec then
      begin
        if BazarFChmod(FileFD, &755) <> 0 then
          RaiseUnpackSystemError('не вдалося встановити права виконуваного файла NAR', Name);
      end
      else if BazarFChmod(FileFD, &644) <> 0 then
        RaiseUnpackSystemError('не вдалося встановити права звичайного файла NAR', Name);
    finally
      fpClose(FileFD);
    end;
    SkipPad(S, Len);
    Expect(S, ')');
  end
  else if Typ = 'symlink' then
  begin
    Expect(S, 'target');
    Target := GetStr(S);
    if Pos(#0, Target) > 0 then
      raise ENar.Create('ціль символьного посилання містить NUL');
    if BazarSymlinkAt(PChar(Target), ParentFD, PChar(Name)) <> 0 then
      RaiseUnpackSystemError('не вдалося ексклюзивно створити symlink NAR', Name);
    Expect(S, ')');
  end
  else
    raise ENar.Create('невідомий тип вузла "' + Typ + '"');
end;
{$ENDIF}

procedure NarUnpack(S: TStream; const Dir: string);
var
  NodeCount: LongInt;
  Buffer: TNarIoBuffer;
{$IFDEF UNIX}
  AbsoluteDest, ParentPath, LeafName: string;
  ParentFD: cint;
{$ENDIF}
begin
{$IFDEF UNIX}
  AbsoluteDest := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  if (AbsoluteDest = '') or (AbsoluteDest = PathDelim) then
    raise ENar.Create('неприпустиме кореневе призначення NAR: ' + Dir);
  if PathExistsNoFollow(AbsoluteDest) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + AbsoluteDest);
  ParentPath := ExtractFileDir(AbsoluteDest);
  LeafName := ExtractFileName(AbsoluteDest);
  if (ParentPath = '') or (LeafName = '') or (Pos(#0, LeafName) > 0) then
    raise ENar.Create('неприпустимий шлях призначення NAR: ' + Dir);
  ParentFD := OpenDirectoryPathNoFollow(ParentPath);
  try
    NodeCount := 0;
    Expect(S, Magic);
    { mkdirat/openat with exclusive creation closes the check/use race on
      the destination leaf. ParentFD pins every verified ancestor. }
    UnpackNodeAt(S, ParentFD, LeafName, 0, NodeCount, Buffer);
    if S.Position <> S.Size then
      raise ENar.Create('після архіву є зайві дані');
  finally
    fpClose(ParentFD);
  end;
{$ELSE}
  if DirectoryExists(Dir) or FileExists(Dir) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + Dir);
  NodeCount := 0;
  Expect(S, Magic);
  UnpackNodePath(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount, Buffer);
  if S.Position <> S.Size then
    raise ENar.Create('після архіву є зайві дані');
{$ENDIF}
end;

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
