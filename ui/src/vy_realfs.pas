{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Справжня файлова система для Командера, лише читання (ADR 0015, #948).

  Показує каталоги й файли під заданим коренем. Нічого не створює, не змінює й
  не видаляє: MakeDir, Copy, Move і Remove завжди відмовляють, а ReadOnly
  каже Командеру не пропонувати дії. Вміст файлів не читається, лише назви,
  ознака каталогу й розмір.

  Символічні посилання не відкриваються як каталоги (щоб не ходити по колу й
  не виходити з кореня), вони показуються як файли. Каталог із понад EntryMax
  записами віддає лише перші EntryMax.

  Класів тут немає (ADR 0043, #2209): стан - запис TRealFs, а таблицю процедур
  TFs для нього дає RealFsAsFs(R). Кожна процедура отримує контекст (адресу
  цього запису) явно першим параметром, без прихованого Self.
}
unit vy_realfs;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  vy_os_types, vy_os, vy_fm;

{ Каталог без проходу по посиланнях: lstat, а не stat. Винесено в
  interface, бо це єдина перевірка, яку самотест може зробити без
  справжнього дерева файлів. }
function RealIsDir(const Path: string; Attr: LongInt): Boolean;

type
  TRealFs = record
    Trunc: Boolean;    { останній List віддав не всі записи }
    Root: string;      { без кінцевого роздільника; порожній рядок це корінь системи }
  end;
  PRealFs = ^TRealFs;

{ Створює джерело над коренем ARoot (колишній TRealFs.Create). }
procedure RealFsInit(var R: TRealFs; const ARoot: string);

{ Таблиця процедур для цього запису (Ctx = @R). }
function RealFsAsFs(var R: TRealFs): TFs;

implementation

{ Каталог без проходу по посиланнях. FindFirst у FPC на Linux іде за посиланням і віддає
  посилання на каталог як каталог (перевірено), тому тут lstat. }
function RealIsDir(const Path: string; Attr: LongInt): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  if fpLStat(PChar(Path), St) <> 0 then
    Exit(False);
  Result := fpS_ISDIR(St.st_mode);
end;
{$ELSE}
begin
  Result := (Attr and OS_FA_DIRECTORY) <> 0;
end;
{$ENDIF}

procedure RealFsInit(var R: TRealFs; const ARoot: string);
begin
  R.Trunc := False;
  R.Root := ARoot;
  while (Length(R.Root) > 0) and (R.Root[Length(R.Root)] in ['/', '\']) do
    SetLength(R.Root, Length(R.Root) - 1);
end;

function RealPath(const Root, P: string): string;
begin
  if P = '/' then
  begin
    if Root = '' then Result := '/' else Result := Root + '/';
  end
  else
    Result := Root + P;
end;

function RealFsList(var R: TRealFs; const Dir: string;
  out E: TEntryArray): Boolean;
var
  SR: TOsSearchRec;
  N: LongInt;
  Base: string;
begin
  SetLength(E, 0);
  R.Trunc := False;
  Result := False;
  if Pos('..', Dir) > 0 then
    Exit;
  N := 0;
  Base := RealPath(R.Root, Dir);
  if Base[Length(Base)] <> '/' then
    Base := Base + '/';      { без цього "sub*" знайшло б сам каталог sub }
  if OsFindFirst(Base + '*', OS_FA_ANY, SR) <> osOk then
  begin
    { каталог без жодного запису або недоступний }
    OsFindClose(SR);
    Result := OsDirExists(RealPath(R.Root, Dir)) = osOk;
    Exit;
  end;
  Result := True;
  repeat
    if (SR.Name <> '.') and (SR.Name <> '..') and (N >= EntryMax) then
      R.Trunc := True
    else if (SR.Name <> '.') and (SR.Name <> '..') then
    begin
      SetLength(E, N + 1);
      E[N].Name := SR.Name;
      { посилання не відкриваємо як каталог }
      E[N].IsDir := RealIsDir(Base + SR.Name, SR.Attr);
      if E[N].IsDir then E[N].Size := 0 else E[N].Size := SR.Size;
      Inc(N);
    end;
  until OsFindNext(SR) <> osOk;
  OsFindClose(SR);
end;

function RealFsExists(const R: TRealFs; const P: string): Boolean;
begin
  Result := (Pos('..', P) = 0) and
    ((OsFileExists(RealPath(R.Root, P)) = osOk) or
     (OsDirExists(RealPath(R.Root, P)) = osOk));
end;

function RealFsIsDir(const R: TRealFs; const P: string): Boolean;
begin
  Result := (Pos('..', P) = 0) and RealIsDir(RealPath(R.Root, P), OS_FA_DIRECTORY)
    and (OsDirExists(RealPath(R.Root, P)) = osOk);
end;

function RealFsReadHead(var R: TRealFs; const P: string; Max: LongInt;
  out Text: string): string;
{$IFDEF UNIX}
var
  St: Stat;
  Fd: cint;
  N: ssize_t;
  Full: string;
begin
  Text := '';
  Result := '';
  if Pos('..', P) > 0 then
    Exit('шлях не дозволено');
  Full := RealPath(R.Root, P);
  { лише звичайні файли: ні посилання, ні пристрої, ні канали, ні сокети (щоб не зависнути) }
  if fpLStat(PChar(Full), @St) <> 0 then
    Exit('немає такого файла');
  if not fpS_ISREG(St.st_mode) then
    Exit('не звичайний файл, не показується');
  Fd := fpOpen(PChar(Full), O_RDONLY or O_NONBLOCK);
  if Fd < 0 then
    Exit('немає доступу');
  try
    SetLength(Text, Max);
    N := fpRead(Fd, Text[1], Max);
    if N < 0 then
    begin
      Text := '';
      Exit('не вдалося прочитати');
    end;
    SetLength(Text, N);
  finally
    fpClose(Fd);
  end;
end;
{$ELSE}
var
  F: TOsFile;
begin
  Text := '';
  Result := '';
  if Pos('..', P) > 0 then
    Exit('шлях не дозволено');
  if OsFileExists(RealPath(R.Root, P)) <> osOk then
    Exit('не звичайний файл, не показується');
  { ReadUpTo, а не ReadAll із обрізанням: ReadHead показує лише
    початок, і для великого файла ReadAll виділив би його весь. }

  try
    OsFileInit(F);
    if OsFileOpen(F, RealPath(R.Root, P)) <> osOk then
    begin
      Text := '';
      Exit('немає доступу');
    end;
    if OsFileReadUpTo(F, Max, Text) <> osOk then
    begin
      Text := '';
      Result := 'немає доступу';
    end;
  finally

  end;
end;
{$ENDIF}

{ Поля таблиці TFs для TRealFs: лише передають контекст далі. }

function RealFsReadOnlyProc(Ctx: TFsContext): Boolean;
begin
  { Справжня система лише для читання: жодна дія не дозволена. }
  Result := True;
end;

function RealFsTruncatedProc(Ctx: TFsContext): Boolean;
begin
  Result := PRealFs(Ctx)^.Trunc;
end;

function RealFsReadHeadProc(Ctx: TFsContext; const P: string; Max: LongInt;
  out Text: string): string;
begin
  Result := RealFsReadHead(PRealFs(Ctx)^, P, Max, Text);
end;

function RealFsListProc(Ctx: TFsContext; const Dir: string;
  out E: TEntryArray): Boolean;
begin
  Result := RealFsList(PRealFs(Ctx)^, Dir, E);
end;

function RealFsExistsProc(Ctx: TFsContext; const P: string): Boolean;
begin
  Result := RealFsExists(PRealFs(Ctx)^, P);
end;

function RealFsIsDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  Result := RealFsIsDir(PRealFs(Ctx)^, P);
end;

function RealFsNeverProc(Ctx: TFsContext; const P: string): Boolean;
begin
  { MakeDir і Remove справжньої системи завжди відмовляють. }
  Result := False;
end;

function RealFsNeverPairProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  { Copy і Move справжньої системи завжди відмовляють. }
  Result := False;
end;

function RealFsAsFs(var R: TRealFs): TFs;
begin
  Result.Ctx := @R;
  Result.ReadOnly := @RealFsReadOnlyProc;
  Result.Truncated := @RealFsTruncatedProc;
  Result.ReadHead := @RealFsReadHeadProc;
  Result.List := @RealFsListProc;
  Result.Exists := @RealFsExistsProc;
  Result.IsDir := @RealFsIsDirProc;
  Result.MakeDir := @RealFsNeverProc;
  Result.Copy := @RealFsNeverPairProc;
  Result.Move := @RealFsNeverPairProc;
  Result.Remove := @RealFsNeverProc;
  Result.FreeBytes := nil;      { вільного місця не знає }
end;

end.
