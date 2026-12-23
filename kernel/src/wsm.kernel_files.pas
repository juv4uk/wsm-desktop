{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Файли користувача з тому «Комори» (пакет wsm.home) для Вишня Командера.
  Плоска тека, лише читання: Командер бачить і переглядає те, що лежить на диску.
}
unit wsm.kernel_files;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_fm;

type
  TKomoraFs = class(TFs)
  public
    function ReadOnly: Boolean; override;
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; override;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

implementation

uses
  wsm_komora_types,
  wsm_komora_read,
  wsm.kernel_komora;

type
  TDirList = record
    Count: Integer;
    Items: array[0..63] of TKmDirEntry;
  end;
  PDirList = ^TDirList;

var
  { Поза стеком: 16 КіБ записів теки. }
  Found: TDirList;

function Collect(Context: Pointer; const E: TKmDirEntry): Boolean;
begin
  with PDirList(Context)^ do
  begin
    if Count > High(Items) then
      Exit(False);
    Items[Count] := E;
    Inc(Count);
  end;
  Result := True;
end;

function Scan: Boolean;
var
  Rc: Integer;
begin
  Found.Count := 0;
  Rc := WsmKernelKomoraHomeEach(@Collect, @Found);
  { Пакета ще нема — порожня тека, а не помилка. }
  Result := (Rc = KmOk) or (Rc = KmErrNotFound);
end;

function EntryName(const E: TKmDirEntry): string;
var
  I: Integer;
begin
  SetLength(Result, E.NameLen);
  for I := 1 to E.NameLen do
    Result[I] := AnsiChar(E.Name[I - 1]);
end;

{ '/ім'я' -> запис у Found; False, якщо такого файла нема. }
function Find(const P: string; out Index: Integer): Boolean;
var
  I: Integer;
begin
  Index := -1;
  if (Length(P) < 2) or (P[1] <> '/') or (not Scan) then
    Exit(False);
  for I := 0 to Found.Count - 1 do
    if EntryName(Found.Items[I]) = System.Copy(P, 2, Length(P) - 1) then
    begin
      Index := I;
      Exit(True);
    end;
  Result := False;
end;

function SizeOfEntry(const E: TKmDirEntry): Int64;
begin
  { Довжина вказівника файла — його розмір у байтах. }
  Result := 0;
  if E.Kind = KmKindFile then
    Result := E.Child.Length;
end;

function TKomoraFs.ReadOnly: Boolean;
begin
  Result := True;
end;

function TKomoraFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  I: Integer;
begin
  SetLength(E, 0);
  if (Dir <> '/') or (not Scan) then
    Exit(False);
  SetLength(E, Found.Count);
  for I := 0 to Found.Count - 1 do
  begin
    E[I].Name := EntryName(Found.Items[I]);
    E[I].IsDir := False;
    E[I].Size := SizeOfEntry(Found.Items[I]);
  end;
  Result := True;
end;

function TKomoraFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
var
  I: Integer;
  Got: QWord;
begin
  Text := '';
  if (Max <= 0) or (not Find(P, I)) then
    Exit('файла нема');
  SetLength(Text, Max);
  Got := 0;
  if WsmKernelKomoraReadFile(Found.Items[I], 0, Max, @Text[1], Got) <> KmOk then
  begin
    Text := '';
    Exit('файл не читається');
  end;
  SetLength(Text, Got);
  Result := '';
end;

function TKomoraFs.Exists(const P: string): Boolean;
var
  I: Integer;
begin
  Result := (P = '/') or Find(P, I);
end;

function TKomoraFs.IsDir(const P: string): Boolean;
begin
  Result := P = '/';
end;

function TKomoraFs.MakeDir(const P: string): Boolean;
begin
  Result := False;
end;

function TKomoraFs.Copy(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TKomoraFs.Move(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TKomoraFs.Remove(const P: string): Boolean;
begin
  Result := False;
end;

end.
