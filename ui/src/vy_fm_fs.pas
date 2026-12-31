{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Джерело файлів Вишні: таблиця процедурних полів TFs, файлова система в
  пам'яті TMemFs і шляхові помічники (JoinPath, ParentPath, BaseName).
  Виділено з vy_fm.pas за правилом 4 #3390 (один модуль - одна
  відповідальність): Командер і малювання лишились у vy_fm.pas, а джерело
  файлів не знає про Командер. Тіла перенесено дослівно, поведінка та сама.
}
unit vy_fm_fs;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  EntryMax = 256;

type
  TEntry = record
    Name: string;
    IsDir: Boolean;
    Size: Int64;
  end;
  TEntryArray = array of TEntry;

  { Звичайні процедурні типи: без of object, без is nested, без cdecl.
    Контекст (запис TMemFs, TRealFs чи тестовий) приходить явно першим
    параметром і живе не менше, ніж запис TFs, що на нього вказує. }
  TFsContext = Pointer;
  TFsFlagProc = function(Ctx: TFsContext): Boolean;
  TFsReadHeadProc = function(Ctx: TFsContext; const P: string; Max: LongInt;
    var Text: string): string;
  TFsListProc = function(Ctx: TFsContext; const Dir: string;
    var E: TEntryArray): Boolean;
  TFsPathProc = function(Ctx: TFsContext; const P: string): Boolean;
  TFsPairProc = function(Ctx: TFsContext; const Src, Dst: string): Boolean;
  TFsFreeBytesProc = function(Ctx: TFsContext): Int64;

  { Джерело файлів. Шляхи з '/', корінь '/'. Замість класу з віртуальними
    методами - таблиця процедурних полів: Ctx вказує на запис-контекст, а
    кожна процедура отримує його першим параметром.

    Порожнє поле означає типову відповідь абстрактного джерела (як колись
    у базовому класі): ReadOnly - False, Truncated - False, ReadHead -
    "перегляд недоступний", FreeBytes - -1 (вільного місця не знаємо).
    Решта полів мусять бути заповнені. }
  TFs = record
    Ctx: TFsContext;
    { Лише читання: Командер не пропонує й не виконує жодних дій над такою системою. }
    ReadOnly: TFsFlagProc;
    { Останній List віддав не всі записи (їх більше за EntryMax). }
    Truncated: TFsFlagProc;
    { Перші Max байтів звичайного файла для перегляду. Повертає '' або опис помилки; ніколи не
      пише й не виконує. За замовчуванням перегляд недоступний. }
    ReadHead: TFsReadHeadProc;
    List: TFsListProc;
    Exists: TFsPathProc;
    IsDir: TFsPathProc;
    MakeDir: TFsPathProc;
    { Копіює файл або каталог із вмістом; не перезаписує існуюче. }
    CopyEntry: TFsPairProc;     { було Copy: поле з тією самою назвою, що
                                  вбудована Copy - звідси System.Copy у коді }
    Move: TFsPairProc;
    { Остаточне видалення (порожній каталог або файл); Командер користується ним лише
      для скасування власного створення. }
    Remove: TFsPathProc;
    { Скільки байтів вільно; -1, якщо система цього не знає (тоді місце не перевіряється). }
    FreeBytes: TFsFreeBytesProc;
  end;

  { Читач вмісту з-поза пам'яті (ядро: файли «Комори»). '' або опис помилки. }
  TMemFsRead = function(const P: string; Max: LongInt; var Text: string): string;

  { Запис змін поза пам'яттю; False, якщо не вдалося - тоді й у пам'яті нічого
    не міняється. Move отримує і теку з усім вмістом, Copy - лише файл. }
  TMemFsPath = function(const P: string): Boolean;
  TMemFsPair = function(const Src, Dst: string): Boolean;

  { Файлова система в пам'яті для перевірок. З Locked і OnRead — показ файлів, що
    лежать деінде: список тут, вміст віддає читач.

    Сам запис - це стан і контекст; таблицю процедур дає MemFsAsFs(Fs), яка
    кладе в TFs адресу цього запису (Ctx). Тому запис мусить жити не менше,
    ніж кожен TFs, що на нього вказує. }
  TMemFs = record
    Path: array of string;
    Dir: array of Boolean;
    Size: array of Int64;
    Locked: Boolean;          { лише читання: Командер не пропонує дій }
    OnRead: TMemFsRead;       { nil = демонстраційний вміст }
    OnRemove: TMemFsPath;     { nil = зміни лишаються тільки в пам'яті }
    OnMove: TMemFsPair;
    OnCopy: TMemFsPair;
    OnMkDir: TMemFsPath;
  end;
  PMemFs = ^TMemFs;

{ Явні процедури над записом TMemFs: стан приходить параметром var M. }
procedure MemFsInit(var M: TMemFs);
procedure MemFsAddFile(var M: TMemFs; const P: string; ASize: Int64);
procedure MemFsAddDir(var M: TMemFs; const P: string);
{ Додає файл або оновлює розмір наявного. }
procedure MemFsSetFile(var M: TMemFs; const P: string; ASize: Int64);
function MemFsCount(const M: TMemFs): LongInt;
{ Таблиця процедур для цього запису (Ctx = @M). }
function MemFsAsFs(var M: TMemFs): TFs;

{ Явні процедури над таблицею TFs: передають контекст і типову відповідь
  для порожніх полів. Саме їх кличуть усі, хто працює з джерелом файлів. }
function FsReadOnly(const Fs: TFs): Boolean;
function FsTruncated(const Fs: TFs): Boolean;
function FsReadHead(const Fs: TFs; const P: string; Max: LongInt;
  var Text: string): string;
function FsList(const Fs: TFs; const Dir: string; var E: TEntryArray): Boolean;
function FsExists(const Fs: TFs; const P: string): Boolean;
function FsIsDir(const Fs: TFs; const P: string): Boolean;
function FsMakeDir(const Fs: TFs; const P: string): Boolean;
function FsCopy(const Fs: TFs; const Src, Dst: string): Boolean;
function FsMove(const Fs: TFs; const Src, Dst: string): Boolean;
function FsRemove(const Fs: TFs; const P: string): Boolean;
{ Вільно байтів у джерелі; -1, якщо джерело цього не знає. }
function FsFreeBytes(const Fs: TFs): Int64;

function JoinPath(const Dir, Name: string): string;
function ParentPath(const P: string): string;
function BaseName(const P: string): string;
implementation

function JoinPath(const Dir, Name: string): string;
var
  D: string;
  N: LongInt;
begin
  { Прибираємо хвостові слеши, щоб 'a/' + 'x' не давало 'a//x'. }
  D := Dir;
  N := Length(D);
  while (N > 1) and (D[N] = '/') do
    Dec(N);
  D := Copy(D, 1, N);
  if (D = '') or (D = '/') then
    JoinPath := '/' + Name
  else
    JoinPath := D + '/' + Name;
end;

function ParentPath(const P: string): string;
var
  I: LongInt;
begin
  ParentPath := '/';
  for I := Length(P) downto 1 do
    if P[I] = '/' then
    begin
      if I > 1 then
        ParentPath := Copy(P, 1, I - 1);
      Exit;
    end;
end;

function BaseName(const P: string): string;
var
  I, Last: LongInt;
begin
  { Хвостові слеші не роблять останню складову порожньою:
    BaseName('a/b/') мусить бути 'b', як у POSIX basename. }
  Last := Length(P);
  while (Last > 1) and (P[Last] = '/') do
    Dec(Last);
  for I := Last downto 1 do
    if P[I] = '/' then
      begin BaseName := Copy(P, I + 1, Last - I); Exit; end;
  BaseName := Copy(P, 1, Last);
end;

{ ---- TFs: явні процедури над таблицею ---- }

function FsReadOnly(const Fs: TFs): Boolean;
begin
  if Assigned(Fs.ReadOnly) then
    FsReadOnly := Fs.ReadOnly(Fs.Ctx)
  else
    FsReadOnly := False;
end;

function FsTruncated(const Fs: TFs): Boolean;
begin
  if Assigned(Fs.Truncated) then
    FsTruncated := Fs.Truncated(Fs.Ctx)
  else
    FsTruncated := False;
end;

function FsReadHead(const Fs: TFs; const P: string; Max: LongInt;
  var Text: string): string;
begin
  if Assigned(Fs.ReadHead) then
    FsReadHead := Fs.ReadHead(Fs.Ctx, P, Max, Text)
  else
  begin
    Text := '';
    FsReadHead := 'перегляд недоступний';
  end;
end;

function FsList(const Fs: TFs; const Dir: string; var E: TEntryArray): Boolean;
begin
  FsList := Fs.List(Fs.Ctx, Dir, E);
end;

function FsExists(const Fs: TFs; const P: string): Boolean;
begin
  FsExists := Fs.Exists(Fs.Ctx, P);
end;

function FsIsDir(const Fs: TFs; const P: string): Boolean;
begin
  FsIsDir := Fs.IsDir(Fs.Ctx, P);
end;

function FsMakeDir(const Fs: TFs; const P: string): Boolean;
begin
  FsMakeDir := Fs.MakeDir(Fs.Ctx, P);
end;

function FsCopy(const Fs: TFs; const Src, Dst: string): Boolean;
begin
  FsCopy := Fs.CopyEntry(Fs.Ctx, Src, Dst);
end;

function FsMove(const Fs: TFs; const Src, Dst: string): Boolean;
begin
  FsMove := Fs.Move(Fs.Ctx, Src, Dst);
end;

function FsRemove(const Fs: TFs; const P: string): Boolean;
begin
  FsRemove := Fs.Remove(Fs.Ctx, P);
end;

function FsFreeBytes(const Fs: TFs): Int64;
begin
  if Assigned(Fs.FreeBytes) then
    FsFreeBytes := Fs.FreeBytes(Fs.Ctx)
  else
    FsFreeBytes := -1;
end;

{ ---- TMemFs ---- }

{ Кожна процедура нижче отримує запис-стан явно (var M), а поле таблиці TFs
  лише передає його через Ctx. }

function MemFsFind(const M: TMemFs; const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(M.Path) do
    if M.Path[I] = P then
      begin MemFsFind := I; Exit; end;
  MemFsFind := -1;
end;

procedure MemFsPut(var M: TMemFs; const P: string; ADir: Boolean; ASize: Int64);
var
  N: LongInt;
begin
  N := Length(M.Path);
  SetLength(M.Path, N + 1);
  SetLength(M.Dir, N + 1);
  SetLength(M.Size, N + 1);
  M.Path[N] := P;
  M.Dir[N] := ADir;
  M.Size[N] := ASize;
end;

function MemFsExists(const M: TMemFs; const P: string): Boolean;
begin
  MemFsExists := MemFsFind(M, P) >= 0;
end;

function MemFsIsDir(const M: TMemFs; const P: string): Boolean;
var
  I: LongInt;
begin
  I := MemFsFind(M, P);
  MemFsIsDir := (I >= 0) and M.Dir[I];
end;

function MemFsReadHead(var M: TMemFs; const P: string; Max: LongInt;
  var Text: string): string;
begin
  Text := '';
  MemFsReadHead := '';
  if (MemFsFind(M, P) < 0) or MemFsIsDir(M, P) then
    begin MemFsReadHead := 'немає такого файла'; Exit; end;
  if Assigned(M.OnRead) then
    begin MemFsReadHead := M.OnRead(P, Max, Text); Exit; end;
  Text := 'Демонстраційний файл ' + P + #10 + 'Вміст у пам''яті не зберігається.' + #10 + 'Їжак, ґанок, єнот, щука, юшка, яблуко.' + #10;
  if Length(Text) > Max then
    SetLength(Text, Max);
end;

function MemFsList(var M: TMemFs; const Dir: string;
  var E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  I := MemFsFind(M, Dir);
  if (I < 0) or (not M.Dir[I]) then
    begin MemFsList := False; Exit; end;
  for I := 1 to High(M.Path) do
    if (M.Path[I] <> '') and (ParentPath(M.Path[I]) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(M.Path[I]);
      E[N].IsDir := M.Dir[I];
      E[N].Size := M.Size[I];
    end;
  MemFsList := True;
end;

function MemFsMakeDir(var M: TMemFs; const P: string): Boolean;
begin
  if MemFsExists(M, P) or (not MemFsIsDir(M, ParentPath(P))) then
    begin MemFsMakeDir := False; Exit; end;
  if Assigned(M.OnMkDir) and not M.OnMkDir(P) then
    begin MemFsMakeDir := False; Exit; end;
  MemFsPut(M, P, True, 0);
  MemFsMakeDir := True;
end;

function MemFsCopy(var M: TMemFs; const Src, Dst: string): Boolean;
var
  I, N: LongInt;
  Old: array of string;
  OldDir: array of Boolean;
  OldSize: array of Int64;
begin
  MemFsCopy := False;
  I := MemFsFind(M, Src);
  if (I < 0) or MemFsExists(M, Dst) or (not MemFsIsDir(M, ParentPath(Dst))) then
    Exit;
  { каталог не копіюється сам у себе }
  if M.Dir[I] and ((Dst = Src) or (Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  SetLength(Old, Length(M.Path));
  SetLength(OldDir, Length(M.Path));
  SetLength(OldSize, Length(M.Path));
  for N := 0 to High(M.Path) do
  begin
    Old[N] := M.Path[N];
    OldDir[N] := M.Dir[N];
    OldSize[N] := M.Size[N];
  end;
  for N := 0 to High(Old) do
    if (Old[N] = Src) or (Copy(Old[N], 1, Length(Src) + 1) = Src + '/') then
    begin
      { Записуємо по одному: теки перед вмістом, бо вони додані раніше. }
      if OldDir[N] then
      begin
        if Assigned(M.OnMkDir) and
           not M.OnMkDir(Dst + Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
          Exit;
      end
      else if Assigned(M.OnCopy) and
         not M.OnCopy(Old[N], Dst + Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
        Exit;
      MemFsPut(M, Dst + Copy(Old[N], Length(Src) + 1, Length(Old[N])), OldDir[N], OldSize[N]);
    end;
  MemFsCopy := True;
end;

function MemFsMove(var M: TMemFs; const Src, Dst: string): Boolean;
var
  I, N: LongInt;
begin
  MemFsMove := False;
  I := MemFsFind(M, Src);
  if (I <= 0) or MemFsExists(M, Dst) or (not MemFsIsDir(M, ParentPath(Dst))) then
    Exit;
  if M.Dir[I] and ((Dst = Src) or (Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  if Assigned(M.OnMove) and not M.OnMove(Src, Dst) then
    Exit;
  for N := 1 to High(M.Path) do
    if (M.Path[N] = Src) or (Copy(M.Path[N], 1, Length(Src) + 1) = Src + '/') then
      M.Path[N] := Dst + Copy(M.Path[N], Length(Src) + 1, Length(M.Path[N]));
  MemFsMove := True;
end;

function MemFsRemove(var M: TMemFs; const P: string): Boolean;
var
  I, N: LongInt;
begin
  MemFsRemove := False;
  I := MemFsFind(M, P);
  if I <= 0 then
    Exit;
  if M.Dir[I] then
    for N := 1 to High(M.Path) do
      if ParentPath(M.Path[N]) = P then
        Exit;                  { непорожній каталог не видаляється }
  if Assigned(M.OnRemove) and not M.OnRemove(P) then
    Exit;
  for N := I to High(M.Path) - 1 do
  begin
    M.Path[N] := M.Path[N + 1];
    M.Dir[N] := M.Dir[N + 1];
    M.Size[N] := M.Size[N + 1];
  end;
  SetLength(M.Path, Length(M.Path) - 1);
  SetLength(M.Dir, Length(M.Dir) - 1);
  SetLength(M.Size, Length(M.Size) - 1);
  MemFsRemove := True;
end;

{ Поля таблиці TFs для TMemFs: лише передають контекст далі. }

function MemFsReadOnlyProc(Ctx: TFsContext): Boolean;
begin
  MemFsReadOnlyProc := PMemFs(Ctx)^.Locked;
end;

function MemFsReadHeadProc(Ctx: TFsContext; const P: string; Max: LongInt;
  var Text: string): string;
begin
  MemFsReadHeadProc := MemFsReadHead(PMemFs(Ctx)^, P, Max, Text);
end;

function MemFsListProc(Ctx: TFsContext; const Dir: string;
  var E: TEntryArray): Boolean;
begin
  MemFsListProc := MemFsList(PMemFs(Ctx)^, Dir, E);
end;

function MemFsExistsProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsExistsProc := MemFsExists(PMemFs(Ctx)^, P);
end;

function MemFsIsDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsIsDirProc := MemFsIsDir(PMemFs(Ctx)^, P);
end;

function MemFsMakeDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsMakeDirProc := MemFsMakeDir(PMemFs(Ctx)^, P);
end;

function MemFsCopyProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  MemFsCopyProc := MemFsCopy(PMemFs(Ctx)^, Src, Dst);
end;

function MemFsMoveProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  MemFsMoveProc := MemFsMove(PMemFs(Ctx)^, Src, Dst);
end;

function MemFsRemoveProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsRemoveProc := MemFsRemove(PMemFs(Ctx)^, P);
end;

function MemFsAsFs(var M: TMemFs): TFs;
begin
  MemFsAsFs.Ctx := @M;
  MemFsAsFs.ReadOnly := @MemFsReadOnlyProc;
  MemFsAsFs.Truncated := nil;      { не обрізає: записів стільки, скільки додали }
  MemFsAsFs.ReadHead := @MemFsReadHeadProc;
  MemFsAsFs.List := @MemFsListProc;
  MemFsAsFs.Exists := @MemFsExistsProc;
  MemFsAsFs.IsDir := @MemFsIsDirProc;
  MemFsAsFs.MakeDir := @MemFsMakeDirProc;
  MemFsAsFs.CopyEntry := @MemFsCopyProc;
  MemFsAsFs.Move := @MemFsMoveProc;
  MemFsAsFs.Remove := @MemFsRemoveProc;
  MemFsAsFs.FreeBytes := nil;      { вільного місця не знає }
end;

procedure MemFsInit(var M: TMemFs);
begin
  { Те саме, що й у CommanderInit: чистий запис, без сміття в полях. }
  FillChar(M, SizeOf(M), 0);
  SetLength(M.Path, 1);
  SetLength(M.Dir, 1);
  SetLength(M.Size, 1);
  M.Path[0] := '/';
  M.Dir[0] := True;
  M.Size[0] := 0;
end;

procedure MemFsAddFile(var M: TMemFs; const P: string; ASize: Int64);
begin
  if MemFsFind(M, P) < 0 then
    MemFsPut(M, P, False, ASize);
end;

procedure MemFsSetFile(var M: TMemFs; const P: string; ASize: Int64);
var
  I: LongInt;
begin
  I := MemFsFind(M, P);
  if I < 0 then
    MemFsAddFile(M, P, ASize)
  else
    M.Size[I] := ASize;
end;

procedure MemFsAddDir(var M: TMemFs; const P: string);
begin
  if MemFsFind(M, P) < 0 then
    MemFsPut(M, P, True, 0);
end;

function MemFsCount(const M: TMemFs): LongInt;
begin
  MemFsCount := Length(M.Path);
end;
end.
