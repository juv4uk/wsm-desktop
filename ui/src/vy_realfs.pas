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

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
  begin
    RealIsDir := False;
    Exit;
  end;
  RealIsDir := fpS_ISDIR(St.st_mode);
end;
{$ELSE}
begin
  RealIsDir := (Attr and OS_FA_DIRECTORY) <> 0;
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
    if Root = '' then RealPath := '/' else RealPath := Root + '/';
  end
  else
    RealPath := Root + P;
end;

function RealFsList(var R: TRealFs; const Dir: string;
  var E: TEntryArray): Boolean;
var
  SR: TOsSearchRec;
  N: LongInt;
  Base: string;
begin
  SetLength(E, 0);
  R.Trunc := False;
  RealFsList := False;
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
    RealFsList := OsDirExists(RealPath(R.Root, Dir)) = osOk;
    Exit;
  end;
  RealFsList := True;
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
  RealFsExists := (Pos('..', P) = 0) and
    ((OsFileExists(RealPath(R.Root, P)) = osOk) or
     (OsDirExists(RealPath(R.Root, P)) = osOk));
end;

function RealFsIsDir(const R: TRealFs; const P: string): Boolean;
begin
  RealFsIsDir := (Pos('..', P) = 0) and RealIsDir(RealPath(R.Root, P), OS_FA_DIRECTORY)
    and (OsDirExists(RealPath(R.Root, P)) = osOk);
end;

function RealFsReadHead(var R: TRealFs; const P: string; Max: LongInt;
  var Text: string): string;
{$IFDEF UNIX}
var
  St: Stat;
  Fd: cint;
  N: ssize_t;
  Full: string;
begin
  Text := '';
  RealFsReadHead := '';
  if Pos('..', P) > 0 then
  begin
    RealFsReadHead := 'шлях не дозволено';
    Exit;
  end;
  Full := RealPath(R.Root, P);
  { лише звичайні файли: ні посилання, ні пристрої, ні канали, ні сокети (щоб не зависнути) }
  if fpLStat(PChar(Full), @St) <> 0 then
  begin
    RealFsReadHead := 'немає такого файла';
    Exit;
  end;
  if not fpS_ISREG(St.st_mode) then
  begin
    RealFsReadHead := 'не звичайний файл, не показується';
    Exit;
  end;
  Fd := fpOpen(PChar(Full), O_RDONLY or O_NONBLOCK);
  if Fd < 0 then
  begin
    RealFsReadHead := 'немає доступу';
    Exit;
  end;
  SetLength(Text, Max);
  N := fpRead(Fd, Text[1], Max);
  if N < 0 then
  begin
    Text := '';
    fpClose(Fd);
    RealFsReadHead := 'не вдалося прочитати';
    Exit;
  end;
  SetLength(Text, N);
  fpClose(Fd);
end;
{$ELSE}
var
  F: TOsFile;
begin
  Text := '';
  RealFsReadHead := '';
  if Pos('..', P) > 0 then
  begin
    RealFsReadHead := 'шлях не дозволено';
    Exit;
  end;
  if OsFileExists(RealPath(R.Root, P)) <> osOk then
  begin
    RealFsReadHead := 'не звичайний файл, не показується';
    Exit;
  end;
  { ReadUpTo, а не ReadAll із обрізанням: ReadHead показує лише
    початок, і для великого файла ReadAll виділив би його весь. }

  OsFileInit(F);
  if OsFileOpen(F, RealPath(R.Root, P)) <> osOk then
  begin
    Text := '';
    RealFsReadHead := 'немає доступу';
    Exit;
  end;
  if OsFileReadUpTo(F, Max, Text) <> osOk then
  begin
    Text := '';
    RealFsReadHead := 'немає доступу';
  end;
end;
{$ENDIF}

{ Поля таблиці TFs для TRealFs: лише передають контекст далі. }

function RealFsReadOnlyProc(Ctx: TFsContext): Boolean;
begin
  { Справжня система лише для читання: жодна дія не дозволена. }
  RealFsReadOnlyProc := True;
end;

function RealFsTruncatedProc(Ctx: TFsContext): Boolean;
begin
  RealFsTruncatedProc := PRealFs(Ctx)^.Trunc;
end;

function RealFsReadHeadProc(Ctx: TFsContext; const P: string; Max: LongInt;
  var Text: string): string;
begin
  RealFsReadHeadProc := RealFsReadHead(PRealFs(Ctx)^, P, Max, Text);
end;

function RealFsListProc(Ctx: TFsContext; const Dir: string;
  var E: TEntryArray): Boolean;
begin
  RealFsListProc := RealFsList(PRealFs(Ctx)^, Dir, E);
end;

function RealFsExistsProc(Ctx: TFsContext; const P: string): Boolean;
begin
  RealFsExistsProc := RealFsExists(PRealFs(Ctx)^, P);
end;

function RealFsIsDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  RealFsIsDirProc := RealFsIsDir(PRealFs(Ctx)^, P);
end;

function RealFsNeverProc(Ctx: TFsContext; const P: string): Boolean;
begin
  { MakeDir і Remove справжньої системи завжди відмовляють. }
  RealFsNeverProc := False;
end;

function RealFsNeverPairProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  { Copy і Move справжньої системи завжди відмовляють. }
  RealFsNeverPairProc := False;
end;

function RealFsAsFs(var R: TRealFs): TFs;
begin
  RealFsAsFs.Ctx := @R;
  RealFsAsFs.ReadOnly := @RealFsReadOnlyProc;
  RealFsAsFs.Truncated := @RealFsTruncatedProc;
  RealFsAsFs.ReadHead := @RealFsReadHeadProc;
  RealFsAsFs.List := @RealFsListProc;
  RealFsAsFs.Exists := @RealFsExistsProc;
  RealFsAsFs.IsDir := @RealFsIsDirProc;
  RealFsAsFs.MakeDir := @RealFsNeverProc;
  RealFsAsFs.Copy := @RealFsNeverPairProc;
  RealFsAsFs.Move := @RealFsNeverPairProc;
  RealFsAsFs.Remove := @RealFsNeverProc;
  RealFsAsFs.FreeBytes := nil;      { вільного місця не знає }
end;

end.
