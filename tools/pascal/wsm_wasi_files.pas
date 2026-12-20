{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Таблиця в╕дкритих файл╕в для WASI-хоста (#1659).

  Друга половина задач╕ п╕сля п╕сочниц╕: в╕дкрити, прочитати, зсунути,
  закрити - ╕ все це лише в межах теки, видано╖ карткою.

  Навмисно без залежност╕ в╕д WASM: тут лише файли й дескриптори.
  Переклад у л╕н╕йну пам'ять робить vy_wasi, а не цей модуль - так
  таблицю можна перев╕рити без руш╕я.

  Дескриптори починаються з 3: 0-2 зарезервован╕ за stdin/stdout/stderr,
  як у WASI. }

unit wsm_wasi_files;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  SysUtils, Classes, wsm_wasi_sandbox;

const
  WasiFdFirst = 3;
  WasiFdMax = 64;
  { 'WSF1' - ознака ╕н╕ц╕ал╕зовано╖ таблиц╕. }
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
    Stream: TFileStream;
  end;

  TWasiFiles = record
    { Маг╕чне число, а не Boolean: локальний record у FPC не
      обнуля╓ться, ╕ см╕тт╓вий байт ц╕лком м╕г би виглядати як True.
      Зб╕г $57534631 у см╕тт╕ практично неможливий. }
    Magic: LongWord;
    Root: string;
    Entries: array[0..WasiFdMax - 1] of TFileEntry;
  end;

procedure WasiFilesInit(var F: TWasiFiles; const Root: string);
procedure WasiFilesCloseAll(var F: TWasiFiles);

{ В╕дкрива╓ файл у межах кореня. Поверта╓ дескриптор (>=3) або -errno. }
function WasiFileOpen(var F: TWasiFiles; const Requested: string): LongInt;

{ Чита╓ не б╕льше Count байт як незм╕нений байтовий пот╕к (без codepage conversion).
  Поверта╓ к╕льк╕сть або -errno. }
function WasiFileRead(var F: TWasiFiles; Fd: LongInt; Count: LongInt;
  out Data: RawByteString): LongInt;

{ Зсува╓ позиц╕ю. Поверта╓ 0 або -errno. }
function WasiFileSeek(var F: TWasiFiles; Fd: LongInt; Offset: Int64;
  Whence: LongInt): LongInt;

{ Поверта╓ поточну позиц╕ю в╕дкритого файла. 0 або -errno. }
function WasiFilePosition(var F: TWasiFiles; Fd: LongInt;
  out Position: Int64): LongInt;

{ Перев╕ря╓ ╕н╕ц╕ал╕зований кор╕нь файлово╖ capability. }
function WasiFilesHasRoot(const F: TWasiFiles): Boolean;

{ Перев╕ря╓, що дескриптор належить в╕дкритому файловому запису. }
function WasiFileIsOpen(const F: TWasiFiles; Fd: LongInt): Boolean;

{ Закрива╓. 0 або -errno. }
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
  S: TFileStream;
begin
  if F.Magic <> WasiFilesMagic then Exit(-ErrBadf);
  { П╕сочниця - першою. Н╕чого не в╕дкрива╓мо, поки шлях не перев╕рено. }
  if not ResolveInRoot(F.Root, Requested, Resolved, Why) then
  begin
    if Why = sbRootMissing then Exit(-ErrNoent);
    Exit(-ErrAccess);
  end;

  if not FileExists(Resolved) then Exit(-ErrNoent);

  for I := WasiFdFirst to WasiFdMax - 1 do
    if not F.Entries[I].Used then
    begin
      try
        S := TFileStream.Create(Resolved, fmOpenRead or fmShareDenyNone);
      except
        Exit(-ErrIo);
      end;
      F.Entries[I].Used := True;
      F.Entries[I].Stream := S;
      F.Entries[I].Name := Resolved;
      Exit(I);
    end;

  Result := -ErrNoSpace;
end;

function WasiFileRead(var F: TWasiFiles; Fd: LongInt; Count: LongInt;
  out Data: RawByteString): LongInt;
begin
  Data := '';
  if F.Magic <> WasiFilesMagic then Exit(-ErrBadf);
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    Exit(-ErrBadf);
  if Count <= 0 then Exit(0);
  SetLength(Data, Count);
  Result := F.Entries[Fd].Stream.Read(Data[1], Count);
  if Result < Count then SetLength(Data, Result);
end;

function WasiFileSeek(var F: TWasiFiles; Fd: LongInt; Offset: Int64;
  Whence: LongInt): LongInt;
var
  NewPos: Int64;
  Size: Int64;
begin
  if F.Magic <> WasiFilesMagic then Exit(-ErrBadf);
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    Exit(-ErrBadf);
  Size := F.Entries[Fd].Stream.Size;
  case Whence of
    0: NewPos := Offset;
    1: NewPos := F.Entries[Fd].Stream.Position + Offset;
    2: NewPos := Size + Offset;
    else Exit(-ErrIo);
  end;
  if (NewPos < 0) or (NewPos > Size) then Exit(-ErrIo);
  F.Entries[Fd].Stream.Position := NewPos;
  Result := 0;
end;

function WasiFilePosition(var F: TWasiFiles; Fd: LongInt;
  out Position: Int64): LongInt;
begin
  Position := 0;
  if F.Magic <> WasiFilesMagic then Exit(-ErrBadf);
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    Exit(-ErrBadf);
  Position := F.Entries[Fd].Stream.Position;
  Result := 0;
end;

function WasiFilesHasRoot(const F: TWasiFiles): Boolean;
begin
  Result := False;
  if F.Magic <> WasiFilesMagic then Exit;
  Result := DirectoryExists(F.Root);
end;

function WasiFileIsOpen(const F: TWasiFiles; Fd: LongInt): Boolean;
begin
  Result := False;
  if F.Magic <> WasiFilesMagic then Exit;
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) then Exit;
  Result := F.Entries[Fd].Used and (F.Entries[Fd].Stream <> nil);
end;

function WasiFileClose(var F: TWasiFiles; Fd: LongInt): LongInt;
begin
  if F.Magic <> WasiFilesMagic then Exit(-ErrBadf);
  if (Fd < WasiFdFirst) or (Fd >= WasiFdMax) or not F.Entries[Fd].Used
     or (F.Entries[Fd].Stream = nil) then
    Exit(-ErrBadf);
  F.Entries[Fd].Stream.Free;
  F.Entries[Fd].Stream := nil;
  F.Entries[Fd].Used := False;
  F.Entries[Fd].Name := '';
  Result := 0;
end;

end.
