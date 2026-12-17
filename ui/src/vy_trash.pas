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

type
  TTrashMode = (tpKeep, tpWhenFull, tpLimit);

  { Повний шлях зберігається як звичайний динамічний TEntry.Name. }
  TTrashEntry = record
    Path: TEntry;
    Seq: LongInt;
    Purge: Boolean;
  end;
  TTrashList = record
    N: LongInt;
    More: Boolean;
    E: array[0..TRASH_MAX_ENTRIES - 1] of TTrashEntry;
  end;

  TTrashPolicy = record
    Mode: TTrashMode;
    MaxBytes: Int64;      { tpLimit: 0 — без межі за обсягом }
    MaxItems: LongInt;    { tpLimit: 0 — без межі за числом }
  end;

procedure TrashPolicyDefault(out P: TTrashPolicy);

{ Розмір дерева; -1 означає невідомий (обрізаний перелік або межа глибини). }
function TreeBytes(Fs: TFs; const P: string): Int64;

{ Читає верхній рівень смітника. False, якщо смітника нема чи він не читається. }
function TrashScan(Fs: TFs; const TrashDir: string; out L: TTrashList): Boolean;
procedure TrashSetSeq(var L: TTrashList; Path: PAnsiChar;
  PathLength: LongInt; Seq: LongInt);
{ -1, якщо принаймні один розмір невідомий. }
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

function TreeBytesDepth(Fs: TFs; const P: string; Depth: LongInt): Int64;
var
  E: TEntryArray;
  I: LongInt;
  ChildBytes: Int64;
  More: Boolean;
begin
  Result := 0;
  if not Fs.Exists(P) then
    Exit;
  if not Fs.IsDir(P) then
  begin
    { Розмір файла дає лише List батька; невидимий хвіст означає невідомий розмір. }
    if not Fs.List(ParentPath(P), E) then
      Exit(-1);
    More := Fs.Truncated;
    for I := 0 to High(E) do
      if E[I].Name = BaseName(P) then
        Exit(E[I].Size);
    if More then
      Exit(-1);
    { Exists(P) і повний список батька мають узгоджуватися; розбіжність — не нуль байтів. }
    Exit(-1);
  end;
  if Depth >= MaxDepth then
    Exit(-1);
  if not Fs.List(P, E) then
    Exit(-1);
  { Без cursor API не можна дочитати хвіст, тому не видаємо часткову суму за точну. }
  More := Fs.Truncated;
  if More then
    Exit(-1);
  for I := 0 to High(E) do
    if (E[I].Name <> '..') and (E[I].Name <> '.') then
    begin
      if E[I].IsDir then
        ChildBytes := TreeBytesDepth(Fs, JoinPath(P, E[I].Name), Depth + 1)
      else
        ChildBytes := E[I].Size;
      if ChildBytes < 0 then
        Exit(-1);
      Result := Result + ChildBytes;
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
begin
  L.N := 0;
  L.More := False;
  Result := False;
  if (not Fs.Exists(TrashDir)) or (not Fs.IsDir(TrashDir)) then
    Exit;
  if not Fs.List(TrashDir, E) then
    Exit;
  { Реальна файлова система може сама обмежити List до EntryMax;
    її сигнал мусить продовжити сканування наступною сторінкою. }
  L.More := Fs.Truncated;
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
    L.E[L.N].Path.Name := JoinPath(TrashDir, E[I].Name);
    L.E[L.N].Path.IsDir := E[I].IsDir;
    if E[I].IsDir then
      L.E[L.N].Path.Size := TreeBytes(Fs, L.E[L.N].Path.Name)
    else
      L.E[L.N].Path.Size := E[I].Size;
    L.E[L.N].Seq := 0;
    L.E[L.N].Purge := False;
    Inc(L.N);
  end;
end;

procedure TrashSetSeq(var L: TTrashList; Path: PAnsiChar;
  PathLength: LongInt; Seq: LongInt);
var
  I, J: LongInt;
  SamePath: Boolean;
begin
  { Compare an exact byte span. Do not allocate or truncate a filesystem path. }
  if (Path = nil) or (PathLength <= 0) then
    Exit;
  for I := 0 to L.N - 1 do
  begin
    if Length(L.E[I].Path.Name) <> PathLength then
      Continue;
    SamePath := True;
    for J := 0 to PathLength - 1 do
      if L.E[I].Path.Name[J + 1] <> Path[J] then
      begin
        SamePath := False;
        Break;
      end;
    if SamePath then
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
  begin
    if L.E[I].Path.Size < 0 then
      Exit(-1);
    Result := Result + L.E[I].Path.Size;
  end;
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
        { За невідомого розміру не можна чесно обрати найстаріше, що звільнить місце. }
        for I := 0 to L.N - 1 do
          if L.E[I].Path.Size < 0 then
            Exit(False);
        Freed := 0;
        while FreeBytes + Freed < NeededBytes do
        begin
          K := Oldest(L, ProtectSeq);
          if K < 0 then
            Exit(False);            { усе дозволене прибрано, місця все одно мало }
          L.E[K].Purge := True;
          Freed := Freed + L.E[K].Path.Size;
        end;
        Result := True;
      end;

    tpLimit:
      begin
        Items := L.N;
        if Policy.MaxBytes > 0 then
        begin
          Total := TrashBytes(L);
          if Total < 0 then
            Exit(False);
        end
        else
          Total := 0;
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
          if Policy.MaxBytes > 0 then
            Total := Total - L.E[K].Path.Size;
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
      if RemoveTree(Fs, L.E[I].Path.Name) then
      begin
        Inc(Result);
        if L.E[I].Path.Size < 0 then
          FreedBytes := -1
        else if FreedBytes >= 0 then
          FreedBytes := FreedBytes + L.E[I].Path.Size;
      end
      else
        Inc(Failed);
    end;
end;

function TrashEmpty(Fs: TFs; const TrashDir: string; out FreedBytes: Int64;
  out Failed: LongInt): LongInt;
var
  L: TTrashList;
  I, PagePurged, PageFailed: LongInt;
  PageFreed: Int64;
begin
  Result := 0;
  FreedBytes := 0;
  Failed := 0;
  if Fs.ReadOnly then
    Exit;
  while True do
  begin
    if not TrashScan(Fs, TrashDir, L) then
    begin
      { Не скидаємо кеш послідовностей, якщо наявний Кошик не читається. }
      if Fs.Exists(TrashDir) then
        Failed := 1;
      Exit;
    end;
    if L.N = 0 then
      Exit;
    for I := 0 to L.N - 1 do
      L.E[I].Purge := True;
    PagePurged := TrashPurge(Fs, L, PageFreed, PageFailed);
    Inc(Result, PagePurged);
    if PageFreed < 0 then
      FreedBytes := -1
    else if FreedBytes >= 0 then
      FreedBytes := FreedBytes + PageFreed;
    Inc(Failed, PageFailed);
    { Невдалий запис може лишитися першим у наступному скануванні. }
    if PageFailed > 0 then
      Exit;
    if PagePurged = 0 then
    begin
      { Без поступу повторне сканування могло б зациклитися. }
      Inc(Failed);
      Exit;
    end;
    if not L.More then
      Exit;
  end;
end;

end.
