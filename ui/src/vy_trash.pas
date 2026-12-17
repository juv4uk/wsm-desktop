{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Смітник: відкладене видалення й спорожнення за налаштуванням.

  Ідея з вивчення Lisa (docs/UI-LISA-NOTES.md): видалене лежить у смітнику, а
  справжнє знищення відкладене; коли місця бракує, система сама спорожнює
  смітник і каже, скільки звільнила. Ми додаємо три режими на вибір:

    tpKeep      — ніколи сама не чіпати, лише ручне спорожнення;
    tpWhenFull  — лише коли для дії бракує місця, найстаріше першим
                  (типовий; нічого не знищується без потреби);
    tpLimit     — тримати смітник у межах обсягу й числа предметів.

  Порядок «найстаріше першим» дає номер видалення (Seq), який веде Командер;
  предмети без номера (лишилися з минулого сеансу) вважаються найстаршими.
  Щойно видалене (від ProtectSeq) план не чіпає, щоб «Скасувати» працювало.

  Усе чистими кроками: Scan — прочитати, Plan — позначити, Purge — виконати;
  кожен можна перевірити окремо. Нічого не кидає. }
unit vy_trash;

{$mode objfpc}{$H+}

interface

uses
  vy_fm;

const
  TRASH_MAX_ENTRIES = 256;
  TRASH_PATH_MAX_BYTES = 255;

type
  TTrashMode = (tpKeep, tpWhenFull, tpLimit);

  TTrashPolicy = record
    Mode: TTrashMode;
    MaxBytes: Int64;      { tpLimit: 0 — без межі за обсягом }
    MaxItems: LongInt;    { tpLimit: 0 — без межі за числом }
  end;

  TTrashEntry = record
    Path: string[255];
    Bytes: Int64;
    Seq: LongInt;         { 0 — невідомо (найстаріше) }
    Purge: Boolean;       { позначено планом }
  end;

  TTrashList = record
    N: LongInt;
    More: Boolean;        { у смітнику більше за TRASH_MAX_ENTRIES }
    E: array[0..TRASH_MAX_ENTRIES - 1] of TTrashEntry;
  end;

procedure TrashPolicyDefault(out P: TTrashPolicy);

{ Скільки байтів займає дерево (файл — його розмір). Глибина обмежена. }
function TreeBytes(Fs: TFs; const P: string): Int64;

{ Повний шлях має вміщатися у bounded Path record. PathLength — кількість UTF-8 байтів,
  не символів; PAnsiChar є позиченим span і не копіює та не обрізає шлях. }
function TrashPathFits(Path: PAnsiChar; PathLength: SizeInt): Boolean;

{ Читає верхній рівень смітника. False, якщо смітника нема, воно не читається
  або хоча б один повний шлях не вміщується в bounded record. }
function TrashScan(Fs: TFs; const TrashDir: string; out L: TTrashList): Boolean;
procedure TrashSetSeq(var L: TTrashList; Path: PAnsiChar;
  PathLength: SizeInt; Seq: LongInt);
function TrashBytes(const L: TTrashList): Int64;

{ Позначає, що прибрати. NeededBytes/FreeBytes — для tpWhenFull (FreeBytes < 0
  означає «невідомо»: тоді нічого не позначається). ProtectSeq > 0 захищає
  предмети з Seq >= ProtectSeq. Повертає True, якщо мету досягнуто. }
function TrashPlan(const Policy: TTrashPolicy; var L: TTrashList;
  NeededBytes, FreeBytes: Int64; ProtectSeq: LongInt): Boolean;

{ Виконує позначене. Повертає скільки предметів прибрано. }
function TrashPurge(Fs: TFs; var L: TTrashList; out FreedBytes: Int64;
  out Failed: LongInt): LongInt;

{ Ручне спорожнення: усе. }
function TrashEmpty(Fs: TFs; const TrashDir: string; out FreedBytes: Int64;
  out Failed: LongInt): LongInt;

implementation

uses
  vy_transfer;

const
  MaxDepth = 64;

procedure TrashPolicyDefault(out P: TTrashPolicy);
begin
  P.Mode := tpWhenFull;
  P.MaxBytes := 0;
  P.MaxItems := 0;
end;

function TrashPathFits(Path: PAnsiChar; PathLength: SizeInt): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if (Path = nil) or (PathLength <= 0) or
     (PathLength > TRASH_PATH_MAX_BYTES) then
    Exit;
  for I := 0 to PathLength - 1 do
    if Path[I] = #0 then
      Exit;
  Result := True;
end;

function TreeBytesDepth(Fs: TFs; const P: string; Depth: LongInt): Int64;
var
  E: TEntryArray;
  I: LongInt;
begin
  Result := 0;
  if not Fs.Exists(P) then
    Exit;
  if not Fs.IsDir(P) then
  begin
    { Розмір файла дає лише List батька. }
    if Fs.List(ParentPath(P), E) then
      for I := 0 to High(E) do
        if E[I].Name = BaseName(P) then
          Exit(E[I].Size);
    Exit;
  end;
  if Depth >= MaxDepth then
    Exit;
  if not Fs.List(P, E) then
    Exit;
  for I := 0 to High(E) do
    if (E[I].Name <> '..') and (E[I].Name <> '.') then
    begin
      if E[I].IsDir then
        Result := Result + TreeBytesDepth(Fs, JoinPath(P, E[I].Name), Depth + 1)
      else
        Result := Result + E[I].Size;
    end;
end;

function TreeBytes(Fs: TFs; const P: string): Int64;
begin
  Result := TreeBytesDepth(Fs, P, 0);
end;

function TrashScan(Fs: TFs; const TrashDir: string; out L: TTrashList): Boolean;
var
  E: TEntryArray;
  I: LongInt;
  FullPath: string;
begin
  L.N := 0;
  L.More := False;
  Result := False;
  if (not Fs.Exists(TrashDir)) or (not Fs.IsDir(TrashDir)) then
    Exit;
  if not Fs.List(TrashDir, E) then
    Exit;
  Result := True;
  for I := 0 to High(E) do
  begin
    if (E[I].Name = '..') or (E[I].Name = '.') then
      Continue;
    if L.N >= TRASH_MAX_ENTRIES then
    begin
      L.More := True;
      Break;
    end;
    FullPath := JoinPath(TrashDir, E[I].Name);
    if not TrashPathFits(PAnsiChar(FullPath), Length(FullPath)) then
    begin
      { Не публікуємо частковий список: жоден обрізаний шлях не може стати
        ціллю Purge або Undo. Увесь scan відхиляється fail-closed. }
      L.N := 0;
      L.More := False;
      Exit(False);
    end;
    L.E[L.N].Path := FullPath;
    if E[I].IsDir then
      L.E[L.N].Bytes := TreeBytes(Fs, FullPath)
    else
      L.E[L.N].Bytes := E[I].Size;
    L.E[L.N].Seq := 0;
    L.E[L.N].Purge := False;
    Inc(L.N);
  end;
end;

procedure TrashSetSeq(var L: TTrashList; Path: PAnsiChar;
  PathLength: SizeInt; Seq: LongInt);
var
  I, J: LongInt;
  Equal: Boolean;
begin
  if not TrashPathFits(Path, PathLength) then
    Exit;
  for I := 0 to L.N - 1 do
    if Length(L.E[I].Path) = PathLength then
    begin
      Equal := True;
      for J := 0 to PathLength - 1 do
        if L.E[I].Path[J + 1] <> Path[J] then
        begin
          Equal := False;
          Break;
        end;
      if Equal then
      begin
        L.E[I].Seq := Seq;
        Exit;
      end;
    end;
end;

function TrashBytes(const L: TTrashList): Int64;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to L.N - 1 do
    Result := Result + L.E[I].Bytes;
end;

{ Найстаріший ще не позначений і не захищений; -1, якщо таких нема. }
function Oldest(const L: TTrashList; ProtectSeq: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  for I := 0 to L.N - 1 do
  begin
    if L.E[I].Purge then
      Continue;
    if (ProtectSeq > 0) and (L.E[I].Seq >= ProtectSeq) then
      Continue;
    if (Result < 0) or (L.E[I].Seq < L.E[Result].Seq) then
      Result := I;
  end;
end;

function TrashPlan(const Policy: TTrashPolicy; var L: TTrashList;
  NeededBytes, FreeBytes: Int64; ProtectSeq: LongInt): Boolean;
var
  I, K, Items: LongInt;
  Total, Freed: Int64;
begin
  for I := 0 to L.N - 1 do
    L.E[I].Purge := False;
  case Policy.Mode of
    tpKeep:
      Result := (NeededBytes <= 0) or (FreeBytes < 0) or (NeededBytes <= FreeBytes);

    tpWhenFull:
      begin
        if (NeededBytes <= 0) or (FreeBytes < 0) or (NeededBytes <= FreeBytes) then
          Exit(True);
        Freed := 0;
        while FreeBytes + Freed < NeededBytes do
        begin
          K := Oldest(L, ProtectSeq);
          if K < 0 then
            Exit(False);            { усе дозволене прибрано, місця все одно мало }
          L.E[K].Purge := True;
          Freed := Freed + L.E[K].Bytes;
        end;
        Result := True;
      end;

    tpLimit:
      begin
        Total := TrashBytes(L);
        Items := L.N;
        Result := True;
        while ((Policy.MaxBytes > 0) and (Total > Policy.MaxBytes)) or
              ((Policy.MaxItems > 0) and (Items > Policy.MaxItems)) do
        begin
          K := Oldest(L, ProtectSeq);
          if K < 0 then
          begin
            Result := False;        { решта захищена: межу не досягнуто }
            Break;
          end;
          L.E[K].Purge := True;
          Total := Total - L.E[K].Bytes;
          Dec(Items);
        end;
      end;
  else
    Result := False;
  end;
end;

function TrashPurge(Fs: TFs; var L: TTrashList; out FreedBytes: Int64;
  out Failed: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  FreedBytes := 0;
  Failed := 0;
  for I := 0 to L.N - 1 do
    if L.E[I].Purge then
    begin
      if RemoveTree(Fs, L.E[I].Path) then
      begin
        Inc(Result);
        FreedBytes := FreedBytes + L.E[I].Bytes;
      end
      else
        Inc(Failed);
    end;
end;

function TrashEmpty(Fs: TFs; const TrashDir: string; out FreedBytes: Int64;
  out Failed: LongInt): LongInt;
var
  L: TTrashList;
  I: LongInt;
begin
  Result := 0;
  FreedBytes := 0;
  Failed := 0;
  if Fs.ReadOnly then
    Exit;
  if not TrashScan(Fs, TrashDir, L) then
    Exit;
  for I := 0 to L.N - 1 do
    L.E[I].Purge := True;
  Result := TrashPurge(Fs, L, FreedBytes, Failed);
end;

end.
