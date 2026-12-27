{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar_nar: детермінований архів папки (NAR) для bazar.
  Формат і правила розпакування описані в bazar.pas.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_nar;

interface

uses
  SysUtils, Classes;

type
  { Тип для сумісності з ще не переведеними bazar-модулями: сам bazar_nar
    винятків не піднімає, але ті файли ще на objfpc і ловлять ENar. }
  ENar = Exception;

const
  Magic = 'nix-archive-1';
  NarMaxDepth = 256;
  NarMaxNodes = 65536;
  NarMaxToken = 1 shl 20;

function NarPack(const Dir: string; S: TStream; var Err: string): Boolean;
{ Потокове SHA-256 NAR-представлення каталогу через приватний scratch-файл. }
function NarHash(const Dir: string; var Err: string): string;
{ Розпаковує в нову (неіснуючу) папку Dir; наявну не перезаписує. }
function NarUnpack(S: TStream; const Dir: string; var Err: string): Boolean;
function NarTokenLengthAllowed(Len: QWord): Boolean;
{ Правило імен записів NAR: порожнє ім'я, «.», «..», будь-який «/», «\» і NUL
  заборонені. Експортовано, щоб самотест перевіряв рівно це правило — так само,
  як його перевіряє спільна таблиця ecosystem/scripts/spilne/nar-imena.tsv. }
function CheckName(const N: string; var Err: string): Boolean;
function PutStr(S: TStream; const T: string; var Err: string): Boolean;
function IsLink(const Path: string): Boolean;
function PathExistsNoFollow(const Path: string): Boolean;
{ True only for an ordinary file (uses lstat on Unix; does not follow symlinks). }
function IsRegularFile(const Path: string): Boolean;
function IsExec(const Path: string): Boolean;
function LinkTarget(const Path: string): string;
function ByteLess(const A, B: RawByteString): LongInt;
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
  I: LongInt;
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
  N: LongInt;
begin
  N := LongInt((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    FillChar(Z, SizeOf(Z), 0);
    S.WriteBuffer(Z, N);
  end;
end;

function NarTokenLengthAllowed(Len: QWord): Boolean;
begin
  NarTokenLengthAllowed := Len <= NarMaxToken;
end;

function PutStr(S: TStream; const T: string; var Err: string): Boolean;
begin
  Err := '';
  if not NarTokenLengthAllowed(QWord(Length(T))) then
  begin
    Err := 'службовий рядок NAR завеликий (понад 1 MiB)';
    Exit(False);
  end;
  PutU64(S, Length(T));
  if Length(T) > 0 then
    S.WriteBuffer(T[1], Length(T));
  PutPad(S, Length(T));
  PutStr := True;
end;

function IsLink(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsLink := (fpLStat(Path, St) = 0) and fpS_ISLNK(St.st_mode);
end;
{$ELSE}
begin
  IsLink := False;
end;
{$ENDIF}

function PathExistsNoFollow(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  PathExistsNoFollow := fpLStat(Path, St) = 0;
end;
{$ELSE}
begin
  PathExistsNoFollow := FileExists(Path) or DirectoryExists(Path);
end;
{$ENDIF}

function IsRegularFile(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsRegularFile := (fpLStat(Path, St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  IsRegularFile := FileExists(Path) and (not DirectoryExists(Path)) and (not IsLink(Path));
end;
{$ENDIF}

function IsExec(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsExec := (fpStat(Path, St) = 0) and ((St.st_mode and S_IXUSR) <> 0);
end;
{$ELSE}
begin
  IsExec := False;
end;
{$ENDIF}

function LinkTarget(const Path: string): string;
begin
{$IFDEF UNIX}
  LinkTarget := fpReadLink(Path);
{$ELSE}
  LinkTarget := '';
{$ENDIF}
end;

function ByteLess(const A, B: RawByteString): LongInt;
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
      ByteLess := -1;
      Exit;
    end;
    if Ord(A[I]) > Ord(B[I]) then
    begin
      ByteLess := 1;
      Exit;
    end;
  end;
  if Length(A) < Length(B) then
    ByteLess := -1
  else if Length(A) > Length(B) then
    ByteLess := 1
  else
    ByteLess := 0;
end;

procedure SiftDownNames(L: TStringList; Start, Count: LongInt);
var
  Root, Child: LongInt;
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
  Start, Finish: LongInt;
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

function PackNode(S: TStream; const Path: string; Depth: LongInt;
  var NodeCount: LongInt; var Err: string): Boolean;
var
  F: TFileStream;
  Names: TStringList;
  SR: TSearchRec;
  I: LongInt;
  Size: Int64;
  Ok: Boolean;
begin
  Err := '';
  if Depth > NarMaxDepth then
  begin
    Err := 'дерево для NAR має надмірну глибину (понад ' + IntToStr(NarMaxDepth) + ')';
    Exit(False);
  end;
  if NodeCount >= NarMaxNodes then
  begin
    Err := 'дерево для NAR має забагато вузлів (понад ' + IntToStr(NarMaxNodes) + ')';
    Exit(False);
  end;
  Inc(NodeCount);
  if not (PutStr(S, '(', Err) and PutStr(S, 'type', Err)) then
    Exit(False);
  if IsLink(Path) then
  begin
    if not (PutStr(S, 'symlink', Err) and PutStr(S, 'target', Err) and
            PutStr(S, LinkTarget(Path), Err)) then
      Exit(False);
  end
  else if DirectoryExists(Path) then
  begin
    if not PutStr(S, 'directory', Err) then
      Exit(False);
    Names := TStringList.Create;
    if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SR) <> 0 then
    begin
      Err := 'не вдалося перелічити каталог для NAR: ' + Path;
      Ok := False;
    end
    else
    begin
      Ok := True;
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') then
        begin
          { Обмежуємо пам'ять до накопичення всіх імен каталогу. }
          if NodeCount + Names.Count >= NarMaxNodes then
          begin
            Err := 'дерево для NAR має забагато вузлів (понад ' +
              IntToStr(NarMaxNodes) + ')';
            Ok := False;
            Break;
          end;
          Names.Add(SR.Name);
        end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    if Ok then
    begin
      SortNames(Names);
      for I := 0 to Names.Count - 1 do
      begin
        { Пакувальник і розпаковувач мають приймати ту саму переносну граматику імен. }
        if not CheckName(Names[I], Err) then
        begin
          Ok := False;
          Break;
        end;
        if not (PutStr(S, 'entry', Err) and PutStr(S, '(', Err) and
                PutStr(S, 'name', Err) and PutStr(S, Names[I], Err) and
                PutStr(S, 'node', Err)) then
        begin
          Ok := False;
          Break;
        end;
        if not PackNode(S, IncludeTrailingPathDelimiter(Path) + Names[I],
          Depth + 1, NodeCount, Err) then
        begin
          Ok := False;
          Break;
        end;
        if not PutStr(S, ')', Err) then
        begin
          Ok := False;
          Break;
        end;
      end;
    end;
    Names.Free;
    if not Ok then
      Exit(False);
  end
  else if IsRegularFile(Path) then
  begin
    if not PutStr(S, 'regular', Err) then
      Exit(False);
    if IsExec(Path) then
    begin
      if not (PutStr(S, 'executable', Err) and PutStr(S, '', Err)) then
        Exit(False);
    end;
    if not PutStr(S, 'contents', Err) then
      Exit(False);
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    Size := F.Size;
    PutU64(S, QWord(Size));
    if Size > 0 then
      S.CopyFrom(F, Size);
    PutPad(S, QWord(Size));
    F.Free;
  end
  else
  begin
    Err := 'непідтримуваний тип файлової системи у NAR: ' + Path +
      ' (дозволено: звичайний файл, каталог або symlink)';
    Exit(False);
  end;
  PackNode := PutStr(S, ')', Err);
end;

function NarPack(const Dir: string; S: TStream; var Err: string): Boolean;
var
  NodeCount: LongInt;
begin
  Err := '';
  if not (DirectoryExists(Dir) or FileExists(Dir)) then
  begin
    Err := 'немає що пакувати: ' + Dir;
    Exit(False);
  end;
  NodeCount := 0;
  if not PutStr(S, Magic, Err) then
    Exit(False);
  NarPack := PackNode(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount, Err);
end;


{ ---------- читання ---------- }

function GetU64(S: TStream; var Value: QWord; var Err: string): Boolean;
var
  B: array[0..7] of Byte;
  I: LongInt;
begin
  Err := '';
  Value := 0;
  if S.Read(B, 8) <> 8 then
  begin
    Err := 'архів обірвано';
    Exit(False);
  end;
  for I := 7 downto 0 do
    Value := (Value shl 8) or B[I];
  GetU64 := True;
end;

function SkipPad(S: TStream; Len: QWord; var Err: string): Boolean;
var
  Z: array[0..7] of Byte;
  N, I: LongInt;
begin
  Err := '';
  N := LongInt((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    if S.Read(Z, N) <> N then
    begin
      Err := 'архів обірвано';
      Exit(False);
    end;
    for I := 0 to N - 1 do
      if Z[I] <> 0 then
      begin
        Err := 'доповнення не з нулів';
        Exit(False);
      end;
  end;
  SkipPad := True;
end;

function GetStr(S: TStream; var Value: string; var Err: string): Boolean;
var
  L: QWord;
begin
  Err := '';
  Value := '';
  if not GetU64(S, L, Err) then
    Exit(False);
  if not NarTokenLengthAllowed(L) then
  begin
    Err := 'рядок завеликий';
    Exit(False);
  end;
  SetLength(Value, LongInt(L));
  if L > 0 then
    if S.Read(Value[1], LongInt(L)) <> LongInt(L) then
    begin
      Err := 'архів обірвано';
      Exit(False);
    end;
  if not SkipPad(S, L, Err) then
    Exit(False);
  GetStr := True;
end;

function Expect(S: TStream; const Want: string; var Err: string): Boolean;
var
  Got: string;
begin
  Err := '';
  if not GetStr(S, Got, Err) then
    Exit(False);
  if Got <> Want then
  begin
    Err := 'очікувалось "' + Want + '", знайдено "' + Got + '"';
    Exit(False);
  end;
  Expect := True;
end;

function CheckName(const N: string; var Err: string): Boolean;
begin
  Err := '';
  if (N = '') or (N = '.') or (N = '..') or (Pos('/', N) > 0) or (Pos('\', N) > 0) or (Pos(#0, N) > 0) then
  begin
    Err := 'недопустиме ім''я в архіві: "' + N + '"';
    Exit(False);
  end;
  CheckName := True;
end;

{$IFNDEF UNIX}
function UnpackNodePath(S: TStream; const Path: string; Depth: LongInt;
  var NodeCount: LongInt; var Buffer: TNarIoBuffer; var Err: string): Boolean;
var
  Typ, Tok, Name, Prev, Target: string;
  Len, Left: QWord;
  Exec, Ok: Boolean;
  F: TFileStream;
  N: LongInt;
begin
  Err := '';
  if Depth > NarMaxDepth then
  begin
    Err := 'архів має надмірну глибину дерева (понад ' + IntToStr(NarMaxDepth) + ')';
    Exit(False);
  end;
  if NodeCount >= NarMaxNodes then
  begin
    Err := 'архів має забагато вузлів (понад ' + IntToStr(NarMaxNodes) + ')';
    Exit(False);
  end;
  Inc(NodeCount);
  if not (Expect(S, '(', Err) and Expect(S, 'type', Err)) then
    Exit(False);
  if not GetStr(S, Typ, Err) then
    Exit(False);
  if Typ = 'directory' then
  begin
    if not CreateDir(Path) then
    begin
      Err := 'не вдалось створити папку ' + Path;
      Exit(False);
    end;
    Prev := '';
    while True do
    begin
      if not GetStr(S, Tok, Err) then
        Exit(False);
      if Tok = ')' then
        Exit(True);
      if Tok <> 'entry' then
      begin
        Err := 'очікувалось entry або ")", знайдено "' + Tok + '"';
        Exit(False);
      end;
      if not (Expect(S, '(', Err) and Expect(S, 'name', Err)) then
        Exit(False);
      if not GetStr(S, Name, Err) then
        Exit(False);
      if not CheckName(Name, Err) then
        Exit(False);
      if (Prev <> '') and (ByteLess(Prev, Name) >= 0) then
      begin
        Err := 'імена в папці не за порядком: "' + Name + '"';
        Exit(False);
      end;
      Prev := Name;
      if not Expect(S, 'node', Err) then
        Exit(False);
      if not UnpackNodePath(S, IncludeTrailingPathDelimiter(Path) + Name,
        Depth + 1, NodeCount, Buffer, Err) then
        Exit(False);
      if not Expect(S, ')', Err) then
        Exit(False);
    end;
  end
  else if Typ = 'regular' then
  begin
    Exec := False;
    if not GetStr(S, Tok, Err) then
      Exit(False);
    if Tok = 'executable' then
    begin
      if not Expect(S, '', Err) then
        Exit(False);
      Exec := True;
      if not GetStr(S, Tok, Err) then
        Exit(False);
    end;
    if Tok <> 'contents' then
    begin
      Err := 'очікувалось contents, знайдено "' + Tok + '"';
      Exit(False);
    end;
    if not GetU64(S, Len, Err) then
      Exit(False);
    F := TFileStream.Create(Path, fmCreate);
    Ok := True;
    Left := Len;
    while Left > 0 do
    begin
      if Left > SizeOf(Buffer) then N := SizeOf(Buffer) else N := LongInt(Left);
      if S.Read(Buffer, N) <> N then
      begin
        Err := 'архів обірвано';
        Ok := False;
        Break;
      end;
      F.WriteBuffer(Buffer, N);
      Dec(Left, N);
    end;
    F.Free;
    if not Ok then
      Exit(False);
    if not SkipPad(S, Len, Err) then
      Exit(False);
{$IFDEF UNIX}
    if Exec then
      fpChmod(Path, &755)
    else
      fpChmod(Path, &644);
{$ELSE}
    if Exec then;
{$ENDIF}
    if not Expect(S, ')', Err) then
      Exit(False);
  end
  else if Typ = 'symlink' then
  begin
    if not Expect(S, 'target', Err) then
      Exit(False);
    if not GetStr(S, Target, Err) then
      Exit(False);
    { POSIX приймає symlink target як C-рядок: вбудований NUL тихо обрізав би
      значення й робив би розпаковане дерево відмінним від байтів NAR. }
    if Pos(#0, Target) > 0 then
    begin
      Err := 'ціль символьного посилання містить NUL';
      Exit(False);
    end;
{$IFDEF UNIX}
    if fpSymlink(PChar(Target), PChar(Path)) <> 0 then
    begin
      Err := 'не вдалось створити посилання ' + Path;
      Exit(False);
    end;
{$ELSE}
    Err := 'символьні посилання тут не підтримуються: ' + Path;
    Exit(False);
{$ENDIF}
    if not Expect(S, ')', Err) then
      Exit(False);
  end
  else
  begin
    Err := 'невідомий тип вузла "' + Typ + '"';
    Exit(False);
  end;
  UnpackNodePath := True;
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

function NarSystemError(const Operation, Name: string): string;
var
  ErrNo: cint;
begin
  ErrNo := fpGetErrno;
  NarSystemError := Operation + ' "' + Name + '" (errno ' + IntToStr(ErrNo) + ')';
end;

{ Walk an absolute path one component at a time. O_NOFOLLOW applies to every
  component, not merely the final directory passed to NarUnpack. }
function OpenDirectoryPathNoFollow(const Path: string; var Err: string): cint;
var
  AbsolutePath, Rest, Part, RootPath: string;
  SlashAt: SizeInt;
  NextFD, FD: cint;
begin
  Err := '';
  OpenDirectoryPathNoFollow := -1;
  AbsolutePath := ExpandFileName(Path);
  while (Length(AbsolutePath) > 1) and
    (AbsolutePath[Length(AbsolutePath)] = PathDelim) do
    Delete(AbsolutePath, Length(AbsolutePath), 1);
  if AbsolutePath = '' then
  begin
    Err := 'порожній шлях до батьківського каталогу розпакування';
    Exit;
  end;
  if AbsolutePath[1] <> PathDelim then
  begin
    Err := 'шлях батьківського каталогу не є абсолютним: ' + Path;
    Exit;
  end;
  RootPath := PathDelim;
  FD := fpOpen(PChar(RootPath), O_RDONLY or O_DIRECTORY or O_NOFOLLOW);
  if FD < 0 then
  begin
    Err := NarSystemError('не вдалося відкрити корінь файлової системи', PathDelim);
    Exit;
  end;
  if AbsolutePath = PathDelim then
  begin
    OpenDirectoryPathNoFollow := FD;
    Exit;
  end;
  Rest := Copy(AbsolutePath, 2, MaxInt);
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
    begin
      Err := 'небезпечний компонент шляху каталогу: ' + Part;
      fpClose(FD);
      Exit;
    end;
    NextFD := BazarOpenAt(FD, PChar(Part),
      O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
    if NextFD < 0 then
    begin
      Err := NarSystemError('компонент шляху не є звичайним каталогом або є symlink', Part);
      fpClose(FD);
      Exit;
    end;
    fpClose(FD);
    FD := NextFD;
  end;
  OpenDirectoryPathNoFollow := FD;
end;

function WriteFDAll(FD: cint; var Buffer: TNarIoBuffer; Count: SizeInt;
  var Err: string): Boolean;
var
  Done: SizeInt;
  Written: TsSize;
begin
  Err := '';
  Done := 0;
  while Done < Count do
  begin
    { fpWrite's untyped-buffer overload takes the address of Buffer[Done]. }
    Written := fpWrite(FD, Buffer[Done], Count - Done);
    if Written < 0 then
    begin
      Err := NarSystemError('не вдалося записати файл NAR', 'відкритий дескриптор');
      Exit(False);
    end;
    if Written = 0 then
    begin
      Err := 'короткий запис файла NAR';
      Exit(False);
    end;
    Inc(Done, Written);
  end;
  WriteFDAll := True;
end;

function UnpackNodeAt(S: TStream; ParentFD: cint; const Name: string;
  Depth: LongInt; var NodeCount: LongInt; var Buffer: TNarIoBuffer;
  var Err: string): Boolean;
var
  Typ, Tok, EntryName, Prev, Target: string;
  Len, Left: QWord;
  Exec, Ok: Boolean;
  NodeFD, FileFD: cint;
  N: LongInt;
begin
  Err := '';
  if Depth > NarMaxDepth then
  begin
    Err := 'архів має надмірну глибину дерева (понад ' + IntToStr(NarMaxDepth) + ')';
    Exit(False);
  end;
  if NodeCount >= NarMaxNodes then
  begin
    Err := 'архів має забагато вузлів (понад ' + IntToStr(NarMaxNodes) + ')';
    Exit(False);
  end;
  Inc(NodeCount);
  if not (Expect(S, '(', Err) and Expect(S, 'type', Err)) then
    Exit(False);
  if not GetStr(S, Typ, Err) then
    Exit(False);
  if Typ = 'directory' then
  begin
    if BazarMkdirAt(ParentFD, PChar(Name), &700) <> 0 then
    begin
      Err := NarSystemError('не вдалося ексклюзивно створити каталог NAR', Name);
      Exit(False);
    end;
    NodeFD := BazarOpenAt(ParentFD, PChar(Name),
      O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
    if NodeFD < 0 then
    begin
      Err := NarSystemError('не вдалося відкрити створений каталог NAR', Name);
      Exit(False);
    end;
    Ok := True;
    Prev := '';
    while True do
    begin
      if not GetStr(S, Tok, Err) then
      begin
        Ok := False;
        Break;
      end;
      if Tok = ')' then
        Break;
      if Tok <> 'entry' then
      begin
        Err := 'очікувалось entry або ")", знайдено "' + Tok + '"';
        Ok := False;
        Break;
      end;
      if not (Expect(S, '(', Err) and Expect(S, 'name', Err)) then
      begin
        Ok := False;
        Break;
      end;
      if not GetStr(S, EntryName, Err) then
      begin
        Ok := False;
        Break;
      end;
      if not CheckName(EntryName, Err) then
      begin
        Ok := False;
        Break;
      end;
      if (Prev <> '') and (ByteLess(Prev, EntryName) >= 0) then
      begin
        Err := 'імена в папці не за порядком: "' + EntryName + '"';
        Ok := False;
        Break;
      end;
      Prev := EntryName;
      if not Expect(S, 'node', Err) then
      begin
        Ok := False;
        Break;
      end;
      if not UnpackNodeAt(S, NodeFD, EntryName, Depth + 1, NodeCount, Buffer, Err) then
      begin
        Ok := False;
        Break;
      end;
      if not Expect(S, ')', Err) then
      begin
        Ok := False;
        Break;
      end;
    end;
    if Ok then
    begin
      { Directories are kept private while being populated. Their final mode
        matches the historical Bazar/Guix unpack convention. }
      if BazarFChmod(NodeFD, &755) <> 0 then
      begin
        Err := NarSystemError('не вдалося встановити права каталогу NAR', Name);
        Ok := False;
      end;
    end;
    fpClose(NodeFD);
    if not Ok then
      Exit(False);
  end
  else if Typ = 'regular' then
  begin
    Exec := False;
    if not GetStr(S, Tok, Err) then
      Exit(False);
    if Tok = 'executable' then
    begin
      if not Expect(S, '', Err) then
        Exit(False);
      Exec := True;
      if not GetStr(S, Tok, Err) then
        Exit(False);
    end;
    if Tok <> 'contents' then
    begin
      Err := 'очікувалось contents, знайдено "' + Tok + '"';
      Exit(False);
    end;
    if not GetU64(S, Len, Err) then
      Exit(False);
    FileFD := BazarOpenAt(ParentFD, PChar(Name),
      O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW, &600);
    if FileFD < 0 then
    begin
      Err := NarSystemError('не вдалося ексклюзивно створити файл NAR', Name);
      Exit(False);
    end;
    Ok := True;
    Left := Len;
    while Left > 0 do
    begin
      if Left > SizeOf(Buffer) then N := SizeOf(Buffer) else N := LongInt(Left);
      if S.Read(Buffer, N) <> N then
      begin
        Err := 'архів обірвано';
        Ok := False;
        Break;
      end;
      if not WriteFDAll(FileFD, Buffer, N, Err) then
      begin
        Ok := False;
        Break;
      end;
      Dec(Left, N);
    end;
    if Ok then
    begin
      if Exec then
      begin
        if BazarFChmod(FileFD, &755) <> 0 then
        begin
          Err := NarSystemError('не вдалося встановити права виконуваного файла NAR', Name);
          Ok := False;
        end;
      end
      else if BazarFChmod(FileFD, &644) <> 0 then
      begin
        Err := NarSystemError('не вдалося встановити права звичайного файла NAR', Name);
        Ok := False;
      end;
    end;
    fpClose(FileFD);
    if not Ok then
      Exit(False);
    if not SkipPad(S, Len, Err) then
      Exit(False);
    if not Expect(S, ')', Err) then
      Exit(False);
  end
  else if Typ = 'symlink' then
  begin
    if not Expect(S, 'target', Err) then
      Exit(False);
    if not GetStr(S, Target, Err) then
      Exit(False);
    if Pos(#0, Target) > 0 then
    begin
      Err := 'ціль символьного посилання містить NUL';
      Exit(False);
    end;
    if BazarSymlinkAt(PChar(Target), ParentFD, PChar(Name)) <> 0 then
    begin
      Err := NarSystemError('не вдалося ексклюзивно створити symlink NAR', Name);
      Exit(False);
    end;
    if not Expect(S, ')', Err) then
      Exit(False);
  end
  else
  begin
    Err := 'невідомий тип вузла "' + Typ + '"';
    Exit(False);
  end;
  UnpackNodeAt := True;
end;

{$ENDIF}

function NarUnpack(S: TStream; const Dir: string; var Err: string): Boolean;
var
  NodeCount: LongInt;
  Buffer: TNarIoBuffer;
{$IFDEF UNIX}
  AbsoluteDest, ParentPath, LeafName: string;
  ParentFD: cint;
  Ok: Boolean;
{$ENDIF}
begin
  Err := '';
{$IFDEF UNIX}
  AbsoluteDest := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  if (AbsoluteDest = '') or (AbsoluteDest = PathDelim) then
  begin
    Err := 'неприпустиме кореневе призначення NAR: ' + Dir;
    Exit(False);
  end;
  if PathExistsNoFollow(AbsoluteDest) then
  begin
    Err := 'призначення вже існує, не перезаписую: ' + AbsoluteDest;
    Exit(False);
  end;
  ParentPath := ExtractFileDir(AbsoluteDest);
  LeafName := ExtractFileName(AbsoluteDest);
  if (ParentPath = '') or (LeafName = '') or (Pos(#0, LeafName) > 0) then
  begin
    Err := 'неприпустимий шлях призначення NAR: ' + Dir;
    Exit(False);
  end;
  ParentFD := OpenDirectoryPathNoFollow(ParentPath, Err);
  if ParentFD < 0 then
    Exit(False);
  NodeCount := 0;
  Ok := Expect(S, Magic, Err) and
    UnpackNodeAt(S, ParentFD, LeafName, 0, NodeCount, Buffer, Err);
  if Ok and (S.Position <> S.Size) then
  begin
    Err := 'після архіву є зайві дані';
    Ok := False;
  end;
  fpClose(ParentFD);
  if not Ok then
    Exit(False);
{$ELSE}
  if DirectoryExists(Dir) or FileExists(Dir) then
  begin
    Err := 'призначення вже існує, не перезаписую: ' + Dir;
    Exit(False);
  end;
  NodeCount := 0;
  if not Expect(S, Magic, Err) then
    Exit(False);
  if not UnpackNodePath(S, ExcludeTrailingPathDelimiter(Dir), 0, NodeCount, Buffer, Err) then
    Exit(False);
  if S.Position <> S.Size then
  begin
    Err := 'після архіву є зайві дані';
    Exit(False);
  end;
{$ENDIF}
  NarUnpack := True;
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
function CreateNarHashScratchDir(var Err: string): string;
var
  TempDir, Base, Candidate: string;
  I: LongInt;
begin
  Err := '';
  CreateNarHashScratchDir := '';
  TempDir := GetTempDir;
  if TempDir = '' then
  begin
    Err := 'система не повернула каталог для тимчасового NAR hash';
    Exit;
  end;
  Base := IncludeTrailingPathDelimiter(TempDir) +
    '.bazar-nar-hash-' + IntToStr(GetTickCount64);
  for I := 0 to 999 do
  begin
    Candidate := Base + '-' + IntToStr(I);
{$IFDEF UNIX}
    if fpMkdir(PChar(Candidate), &700) = 0 then
    begin
      CreateNarHashScratchDir := Candidate;
      Exit;
    end;
{$ELSE}
    if CreateDir(Candidate) then
    begin
      CreateNarHashScratchDir := Candidate;
      Exit;
    end;
{$ENDIF}
    if not (DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)) then
    begin
      Err := 'не вдалося створити приватний NAR hash staging: ' + Candidate;
      Exit;
    end;
  end;
  Err := 'не знайдено вільного приватного NAR hash staging у ' + GetTempDir;
end;

{ Хешує NAR через тимчасовий файл: пам'ять не зростає разом із розміром пакета. }
function NarHash(const Dir: string; var Err: string): string;
var
  Stage, Payload: string;
  F: TFileStream;
  Ok: Boolean;
begin
  Err := '';
  NarHash := '';
  Stage := CreateNarHashScratchDir(Err);
  if Stage = '' then
    Exit;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload.nar';
  Ok := True;
  F := TFileStream.Create(Payload, fmCreate);
  if not NarPack(Dir, F, Err) then
    Ok := False;
  F.Free;
  if Ok then
  begin
    F := TFileStream.Create(Payload, fmOpenRead or fmShareDenyWrite);
    NarHash := Sha256Stream(F);
    F.Free;
  end;
  RemoveTree(Stage);
end;

end.
