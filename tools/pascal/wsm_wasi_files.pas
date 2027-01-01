{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Таблиця відкритих файлів для WASI-хоста (#1659).

  Друга половина задачі після пісочниці: відкрити, прочитати, зсунути,
  закрити - і все це лише в межах теки, виданої карткою.

  Навмисно без залежності від WASM: тут лише файли й дескриптори.
  Переклад у лінійну пам'ять робить vy_wasi, а не цей модуль - так
  таблицю можна перевірити без рушія.

  Дескриптори починаються з 3: 0-2 зарезервовані за stdin/stdout/stderr,
  як у WASI. }

unit wsm_wasi_files;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, wsm_wasi_sandbox;

const
  WasiFdFirst = 3;
  WasiFdMax = 64;
  { 'WSF1' - ознака ініціалізованої таблиці. }
  WasiFilesMagic = LongWord($57534631);
  ErrBadf = 8;
  ErrNoent = 44;
  ErrIo = 29;
  ErrAccess = 2;
  ErrNoSpace = 54;

type
  TFileEntry = record
    Used: Boolean;
    Name: string;
    Stream: THandleStream;
  end;

  TWasiFiles = record
    { Магічне число, а не Boolean: локальний record у FPC не
      обнуляється, і сміттєвий байт цілком міг би виглядати як True.
      Збіг $57534631 у смітті практично неможливий. }
    Magic: LongWord;
    Root: string;
    Entries: array[0..WasiFdMax - 1] of TFileEntry;
  end;

procedure WasiFilesInit(var F: TWasiFiles; const Root: string);
procedure WasiFilesCloseAll(var F: TWasiFiles);

{ Відкриває файл у межах кореня. Повертає дескриптор (>=3) або -errno. }
function WasiFileOpen(var F: TWasiFiles; const Requested: string): LongInt;

{ Читає не більше Count байт як незмінений байтовий потік (без codepage conversion).
  Повертає кількість або -errno. }
function WasiFileRead(var F: TWasiFiles; Fd: LongInt; Count: LongInt;
  var Data: RawByteString): LongInt;

{ Зсуває позицію. Повертає 0 або -errno. }
function WasiFileSeek(var F: TWasiFiles; Fd: LongInt; Offset: Int64;
  Whence: LongInt): LongInt;

{ Повертає поточну позицію відкритого файла. 0 або -errno. }
function WasiFilePosition(var F: TWasiFiles; Fd: LongInt;
  var Position: Int64): LongInt;

{ Перевіряє ініціалізований корінь файлової capability. }
function WasiFilesHasRoot(const F: TWasiFiles): Boolean;

{ Перевіряє, що дескриптор належить відкритому файловому запису. }
function WasiFileIsOpen(const F: TWasiFiles; Fd: LongInt): Boolean;

{ Закриває. 0 або -errno. }
function WasiFileClose(var F: TWasiFiles; Fd: LongInt): LongInt;

implementation

procedure WasiFilesInit(var F: TWasiFiles; const Root: string);
var
  I: LongInt;
begin
  F.Magic := WasiFilesMagic;
  F.Root := Root;
  for I := 0 to WasiFdMax - 1 do
  begin
    F.Entries[I].Used := False;
    F.Entries[I].Stream := nil;
    F.Entries[I].Name := '';
  end;
end;

procedure WasiFilesCloseAll(var F: TWasiFiles);
var
  I: LongInt;
begin
  for I := 0 to WasiFdMax - 1 do
    if F.Entries[I].Used then
    begin
      F.Entries[I].Stream.Free;
      F.Entries[I].Stream := nil;
      F.Entries[I].Used := False;
    end;
end;

function WasiFileOpen(var F: TWasiFiles; const Requested: string): LongInt;
var
  Resolved: string;
  Why: TSandboxResult;
  I: LongInt;
  S: THandleStream;
  Handle: THandle;
begin
  if F.Magic <> WasiFilesMagic then begin WasiFileOpen := -ErrBadf; Exit; end;
  { Пісочниця - першою. Нічого не відкриваємо, поки шлях не перевірено. }
  if not ResolveInRoot(F.Root, Requested, Resolved, Why) then
  begin
    if Why = sbRootMissing then begin WasiFileOpen := -ErrNoent; Exit; end;
    WasiFileOpen := -ErrAccess; Exit;
  end;

  if not FileExists(Resolved) then begin WasiFileOpen := -ErrNoent; Exit; end;

  for I := WasiFdFirst to WasiFdMax - 1 do
    if not F.Entries[I].Used then
    begin
      { Без винятків: FileOpen повертає -1 на відмову, тож try..except не потрібен. }
      Handle := FileOpen(Resolved, fmOpenRead or fmShareDenyNone);
      if Handle = THandle(-1) then begin WasiFileOpen := -ErrIo; Exit; end;
      S := THandleStream.Create(Handle);
      F.Entries[I].Used := True;
      F.Entries[I].Stream := S;
      F.Entries[I].Name := Resolved;
      WasiFileOpen := I; Exit;
    end;

  WasiFileOpen := -ErrNoSpace;
end;

function WasiFileRead(var F: TWasiFiles; Fd: LongInt; Count: LongInt;
  var Data: RawByteString): LongInt;
begin
  Data := '';
  if F.Magic <> WasiFilesMagic then begin WasiFileRead := -ErrBadf; Exit; end;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    begin WasiFileRead := -ErrBadf; Exit; end;
  if Count <= 0 then begin WasiFileRead := 0; Exit; end;
  SetLength(Data, Count);
  WasiFileRead := F.Entries[Fd].Stream.Read(Data[1], Count);
  if WasiFileRead < Count then SetLength(Data, WasiFileRead);
end;

function WasiFileSeek(var F: TWasiFiles; Fd: LongInt; Offset: Int64;
  Whence: LongInt): LongInt;
var
  NewPos: Int64;
  Size: Int64;
begin
  if F.Magic <> WasiFilesMagic then begin WasiFileSeek := -ErrBadf; Exit; end;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    begin WasiFileSeek := -ErrBadf; Exit; end;
  Size := F.Entries[Fd].Stream.Size;
  case Whence of
    0: NewPos := Offset;
    1: NewPos := F.Entries[Fd].Stream.Position + Offset;
    2: NewPos := Size + Offset;
    else begin WasiFileSeek := -ErrIo; Exit; end;
  end;
  if (NewPos < 0) or (NewPos > Size) then begin WasiFileSeek := -ErrIo; Exit; end;
  F.Entries[Fd].Stream.Position := NewPos;
  WasiFileSeek := 0;
end;

function WasiFilePosition(var F: TWasiFiles; Fd: LongInt;
  var Position: Int64): LongInt;
begin
  Position := 0;
  if F.Magic <> WasiFilesMagic then begin WasiFilePosition := -ErrBadf; Exit; end;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    begin WasiFilePosition := -ErrBadf; Exit; end;
  Position := F.Entries[Fd].Stream.Position;
  WasiFilePosition := 0;
end;

function WasiFilesHasRoot(const F: TWasiFiles): Boolean;
begin
  WasiFilesHasRoot := False;
  if F.Magic <> WasiFilesMagic then Exit;
  WasiFilesHasRoot := DirectoryExists(F.Root);
end;

function WasiFileIsOpen(const F: TWasiFiles; Fd: LongInt): Boolean;
begin
  WasiFileIsOpen := False;
  if F.Magic <> WasiFilesMagic then Exit;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) then Exit;
  WasiFileIsOpen := F.Entries[Fd].Used and (F.Entries[Fd].Stream <> nil);
end;

function WasiFileClose(var F: TWasiFiles; Fd: LongInt): LongInt;
begin
  if F.Magic <> WasiFilesMagic then begin WasiFileClose := -ErrBadf; Exit; end;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    begin WasiFileClose := -ErrBadf; Exit; end;
  F.Entries[Fd].Stream.Free;
  F.Entries[Fd].Stream := nil;
  F.Entries[Fd].Used := False;
  F.Entries[Fd].Name := '';
  WasiFileClose := 0;
end;

end.
