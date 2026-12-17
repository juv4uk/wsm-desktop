{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест смітника: план спорожнення, межі, захист щойно видаленого, ручне
  спорожнення й місце під копію.

  Запуск: vy_trash_selftest --selftest }
program vy_trash_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fm, vy_trash;

type
  { Система з керованим вільним місцем. }
  TSizedFs = class(TMemFs)
  public
    Space: Int64;
    function FreeBytes: Int64; override;
    function Remove(const P: string): Boolean; override;
  end;

  { Відтворює контракт TRealFs: List віддає EntryMax і повідомляє про хвіст окремо. }
  TTruncatedFs = class(TMemFs)
  private
    FTruncated: Boolean;
  public
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Truncated: Boolean; override;
  end;

  { Exists і завершений List інколи можуть розійтися між двома читаннями. }
  THiddenEntryFs = class(TMemFs)
  public
    HiddenName: string;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
  end;

  TTruncatedSizedFs = class(TTruncatedFs)
  public
    Space: Int64;
    function FreeBytes: Int64; override;
  end;

  { Відмова одного Remove перевіряє, що часткове спорожнення не губить кеш. }
  TFailingFs = class(TTruncatedFs)
  public
    FailPath: string;
    function Remove(const P: string): Boolean; override;
  end;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

function TSizedFs.FreeBytes: Int64;
begin
  Result := Space;
end;

function TSizedFs.Remove(const P: string): Boolean;
var
  Size: Int64;
begin
  Size := TreeBytes(Self, P);          { вільне місце росте на розмір прибраного }
  Result := inherited Remove(P);
  if Result and (Space >= 0) then
    Space := Space + Size;
end;

function TTruncatedFs.List(const Dir: string; out E: TEntryArray): Boolean;
begin
  Result := inherited List(Dir, E);
  FTruncated := Result and (Length(E) > EntryMax);
  if FTruncated then
    SetLength(E, EntryMax);
end;

function TTruncatedFs.Truncated: Boolean;
begin
  Result := FTruncated;
end;

function THiddenEntryFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  I, J: LongInt;
begin
  Result := inherited List(Dir, E);
  if not Result then
    Exit;
  for I := 0 to High(E) do
    if E[I].Name = HiddenName then
    begin
      for J := I to High(E) - 1 do
        E[J] := E[J + 1];
      SetLength(E, Length(E) - 1);
      Break;
    end;
end;

function TTruncatedSizedFs.FreeBytes: Int64;
begin
  Result := Space;
end;

function TFailingFs.Remove(const P: string): Boolean;
begin
  if (FailPath <> '') and (P = FailPath) then
    Exit(False);
  Result := inherited Remove(P);
end;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

function MakeList(const Sizes: array of Int64): TTrashList;
var
  I: LongInt;
begin
  Result.N := Length(Sizes);
  Result.More := False;
  for I := 0 to High(Sizes) do
  begin
    Result.E[I].Path.Name := '/Кошик/' + IntToStr(I);
    Result.E[I].Path.IsDir := False;
    Result.E[I].Path.Size := Sizes[I];
    Result.E[I].Seq := I + 1;      { 0 найстаріший }
    Result.E[I].Purge := False;
  end;
end;

function Policy(M: TTrashMode; MaxBytes: Int64; MaxItems: LongInt): TTrashPolicy;
begin
  Result.Mode := M;
  Result.MaxBytes := MaxBytes;
  Result.MaxItems := MaxItems;
end;

procedure TestPlan;
var
  L: TTrashList;
  P: TTrashPolicy;
begin
  TrashPolicyDefault(P);
  Check('типова політика: коли бракує місця', P.Mode = tpWhenFull);

  L := MakeList([10, 20, 30, 40]);
  Check('коли бракує: місця досить — нічого не чіпаємо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 50, 100, 0) and
    (not L.E[0].Purge) and (not L.E[3].Purge));
  Check('коли бракує: невідоме вільне — нічого не чіпаємо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 500, -1, 0) and (not L.E[0].Purge));

  L := MakeList([10, 20, 30, 40]);
  Check('коли бракує: мету досягнуто',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 100, 70, 0));
  Check('коли бракує: найстаріші, і рівно стільки, скільки треба',
    L.E[0].Purge and L.E[1].Purge and (not L.E[2].Purge) and (not L.E[3].Purge));

  L := MakeList([10, 20]);
  Check('коли бракує: усього смітника мало — відмова',
    not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 0));
  Check('...але все дозволене позначено', L.E[0].Purge and L.E[1].Purge);

  L := MakeList([10, 20, 30]);
  Check('захищене не чіпається, навіть коли мети не досягнуто',
    (not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 2)) and
    L.E[0].Purge and (not L.E[1].Purge) and (not L.E[2].Purge));

  L := MakeList([10, 20, 30]);
  Check('режим «ніколи»: нічого не позначає',
    (not TrashPlan(Policy(tpKeep, 0, 0), L, 100, 0, 0)) and (not L.E[0].Purge));
  Check('режим «ніколи»: місця досить — Ok',
    TrashPlan(Policy(tpKeep, 0, 0), L, 100, 100, 0));

  L := MakeList([10, 20, 30, 40]);
  Check('межа за обсягом 60: прибрано три найстаріші (стало 40)',
    TrashPlan(Policy(tpLimit, 60, 0), L, 0, -1, 0) and L.E[0].Purge and
    L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('межа за числом 3: прибирає одне найстаріше',
    TrashPlan(Policy(tpLimit, 0, 3), L, 0, -1, 0) and L.E[0].Purge and
    (not L.E[1].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('межі в порядку: нічого не прибирає',
    TrashPlan(Policy(tpLimit, 1000, 10), L, 0, -1, 0) and (not L.E[0].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('межа 5 байтів, але нове захищене: межу не досягнуто, нове ціле',
    (not TrashPlan(Policy(tpLimit, 5, 0), L, 0, -1, 4)) and
    L.E[0].Purge and L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));

  { Невідомі Seq (0) — найстаріші. }
  L := MakeList([10, 20, 30]);
  L.E[2].Seq := 0;
  TrashPlan(Policy(tpLimit, 0, 2), L, 0, -1, 0);
  Check('предмет без номера вважається найстарішим', L.E[2].Purge and
    (not L.E[0].Purge));
end;

procedure TestUnknownTreeSize;
var
  Fs: TTruncatedFs;
  L: TTrashList;
  P: TTrashPolicy;
  Freed: Int64;
  Failed, Purged, I: LongInt;
begin
  Fs := TTruncatedFs.Create;
  Fs.AddDir('/Кошик');
  Fs.AddDir('/Кошик/велика');
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Кошик/велика/item' + Format('%.3d', [I]), 10);
  Fs.AddFile('/Кошик/точний', 1);

  Check('сканування зберігає предмети верхнього рівня',
    TrashScan(Fs, '/Кошик', L) and (L.N = 2) and (not L.More));
  Check('розмір теки з обрізаним переліком позначено невідомим',
    L.E[0].Path.Size = -1);
  Check('сума смітника не видає частковий розмір за точний',
    TrashBytes(L) = -1);

  P := Policy(tpLimit, 100, 0);
  Check('byte-limit відмовляє за невідомого розміру',
    (not TrashPlan(P, L, 0, -1, 0)) and
    (not L.E[0].Purge) and (not L.E[1].Purge));

  P := Policy(tpWhenFull, 0, 0);
  Check('when-full не чистить за невідомого розміру',
    (not TrashPlan(P, L, 100, 0, 0)) and
    (not L.E[0].Purge) and (not L.E[1].Purge));

  P := Policy(tpLimit, 0, 1);
  L.E[0].Seq := 1;
  L.E[1].Seq := 2;
  Check('item-limit залишається дієвим без потреби в байтах',
    TrashPlan(P, L, 0, -1, 0) and
    L.E[0].Purge and (not L.E[1].Purge));

  L.N := 1;
  L.E[0].Path.Name := '/Кошик/точний';
  L.E[0].Path.IsDir := False;
  L.E[0].Path.Size := -1;
  L.E[0].Purge := True;
  Purged := TrashPurge(Fs, L, Freed, Failed);
  Check('звіт про звільнені байти лишається невідомим',
    (Purged = 1) and (Failed = 0) and (Freed = -1));
  Fs.Free;
end;

procedure TestExistingFileMissingFromParentList;
var
  Fs: THiddenEntryFs;
  E: TEntryArray;
begin
  Fs := THiddenEntryFs.Create;
  Fs.AddDir('/Кошик');
  Fs.AddFile('/Кошик/прихований', 73);
  Fs.HiddenName := 'прихований';

  Check('Exists бачить файл перед повторним читанням списку',
    Fs.Exists('/Кошик/прихований'));
  Check('повний List батька не містить запису',
    Fs.List('/Кошик', E) and (Length(E) = 0) and (not Fs.Truncated));
  Check('розмір наявного, але не переліченого файла невідомий',
    TreeBytes(Fs, '/Кошик/прихований') = -1);

  Fs.Free;
end;

procedure TestLongPath;
var
  Fs: TSizedFs;
  L: TTrashList;
  LongPath: string;
  Freed: Int64;
  Failed, N: LongInt;
begin
  Fs := TSizedFs.Create;
  Fs.Space := -1;
  Fs.AddDir('/Кошик');
  { Коректна складова шляху POSIX завдовжки 250 байтів робить повний шлях довшим за 255 байтів. }
  LongPath := '/Кошик/' + StringOfChar('x', 250);
  Fs.AddFile(LongPath, 13);
  Check('повний шлях довший за 255 байтів', Length(LongPath) > 255);
  Check('сканування зберігає повний шлях',
    TrashScan(Fs, '/Кошик', L) and (L.N = 1) and
    (L.E[0].Path.Name = LongPath));
  TrashSetSeq(L, PAnsiChar(LongPath), Length(LongPath), 77);
  Check('номер послідовності зіставляється з повним шляхом', L.E[0].Seq = 77);
  L.E[0].Seq := 0;
  TrashSetSeq(L, PAnsiChar(LongPath), Length(LongPath) - 1, 88);
  Check('короткий префікс не збігається з повним шляхом', L.E[0].Seq = 0);
  TrashSetSeq(L, nil, 0, 99);
  Check('порожній byte-span не змінює послідовність', L.E[0].Seq = 0);
  L.E[0].Purge := True;
  N := TrashPurge(Fs, L, Freed, Failed);
  Check('остаточне видалення використовує повний шлях',
    (N = 1) and (Freed = 13) and (Failed = 0) and not Fs.Exists(LongPath));
  Fs.Free;
end;

procedure TestTrashSequenceCache;
var
  Fs: TMemFs;
  C: TCommander;
  L: TTrashList;
  I, Purged, Failed, SelectedCount: LongInt;
  Freed: Int64;
  Ok, FoundOldest, FoundMiddle, FoundNewest, FoundRepeated, PlanOk: Boolean;
  SelectedPath: string;
begin
  Fs := TMemFs.Create;
  Fs.AddDir('/Старі');
  Fs.AddDir('/Нові');
  Fs.AddFile('/Старі/seed', 1);
  C := TCommander.Create(Fs);
  C.TrashMode := Ord(tpKeep);

  { Одне справжнє видалення створює кеш; 300 моделює довгу попередню
    історію, щоб після ручного спорожнення глобальний номер не починався з нуля. }
  C.GoTo_(0, '/Старі');
  C.Panel[0].Cursor := 1;
  Ok := C.RequestDelete;
  if Ok then
    C.Confirm;
  Check('підготовка: предмет потрапив у Кошик', Ok and
    Fs.Exists('/Кошик/seed'));
  if not Ok then
  begin
    C.Free;
    Fs.Free;
    Exit;
  end;

  C.TrashSeq := 300;
  Ok := C.RequestEmptyTrash;
  if Ok then
    C.Confirm;
  Check('ручне спорожнення скидає кеш, але не глобальну послідовність',
    Ok and (C.TrashSeq = 300) and (C.TrashSeqCache.N = 0) and
    (not Fs.Exists('/Кошик/seed')));
  if not Ok then
  begin
    C.Free;
    Fs.Free;
    Exit;
  end;

  for I := 0 to 256 do
    Fs.AddFile('/Нові/new' + Format('%.3d', [I]), 1);

  { Після спорожнення надходять послідовності 301..557. Повний кеш
    витісняє найдавніший Seq, а не запис за остачею глобального номера. }
  Ok := True;
  for I := 0 to 256 do
  begin
    C.GoTo_(0, '/Нові');
    C.Panel[0].Cursor := 1;
    if not C.RequestDelete then
    begin
      Ok := False;
      Break;
    end;
    C.Confirm;
  end;
  Check('після спорожнення прийнято 257 нових видалень',
    Ok and (C.TrashSeq = 557) and (C.TrashSeqCache.N = TRASH_MAX_ENTRIES));
  if not Ok then
  begin
    C.Free;
    Fs.Free;
    Exit;
  end;

  FoundOldest := False;
  FoundMiddle := False;
  FoundNewest := False;
  for I := 0 to C.TrashSeqCache.N - 1 do
  begin
    FoundOldest := FoundOldest or
      (C.TrashSeqCache.E[I].Path.Name = '/Кошик/new000');
    FoundMiddle := FoundMiddle or
      (C.TrashSeqCache.E[I].Path.Name = '/Кошик/new044');
    FoundNewest := FoundNewest or
      (C.TrashSeqCache.E[I].Path.Name = '/Кошик/new256');
  end;
  Check('кеш витісняє найстаріший запис і зберігає середній та новий',
    (not FoundOldest) and FoundMiddle and FoundNewest);

  { Прибираємо перший предмет так, як це зробив би попередній прохід
    політики. Тепер найстарішим серед живих має бути new001. }
  Ok := TrashScan(Fs, C.Trash, L) and L.More;
  Purged := 0;
  Freed := 0;
  Failed := 0;
  if Ok then
  begin
    for I := 0 to L.N - 1 do
      if L.E[I].Path.Name = '/Кошик/new000' then
        L.E[I].Purge := True;
    Purged := TrashPurge(Fs, L, Freed, Failed);
  end;
  Check('підготовка плану: найстаріший предмет прибрано',
    Ok and (Purged = 1) and (Failed = 0) and
    (not Fs.Exists('/Кошик/new000')));

  Ok := TrashScan(Fs, C.Trash, L) and (L.N = TRASH_MAX_ENTRIES) and
    (not L.More);
  if Ok then
    for I := 0 to C.TrashSeqCache.N - 1 do
      TrashSetSeq(L, PAnsiChar(C.TrashSeqCache.E[I].Path.Name),
        Length(C.TrashSeqCache.E[I].Path.Name), C.TrashSeqCache.E[I].Seq);
  PlanOk := Ok and TrashPlan(Policy(tpLimit, 0, TRASH_MAX_ENTRIES - 1),
    L, 0, -1, 0);
  SelectedPath := '';
  SelectedCount := 0;
  if PlanOk then
    for I := 0 to L.N - 1 do
      if L.E[I].Purge then
      begin
        SelectedPath := L.E[I].Path.Name;
        Inc(SelectedCount);
      end;
  Check('політика вибирає справді найстаріший живий предмет',
    PlanOk and (SelectedCount = 1) and
    (SelectedPath = '/Кошик/new001'));

  { Повторне видалення повертає тому самому шляху новий вік. }
  Ok := Fs.Move('/Кошик/new200', '/Нові/new200');
  if Ok then
  begin
    C.GoTo_(0, '/Нові');
    C.Panel[0].Cursor := 1;
    Ok := C.RequestDelete;
    if Ok then
      C.Confirm;
  end;
  Check('повторне видалення оновлює послідовність наявного шляху',
    Ok and (C.TrashSeq = 558));

  for I := 0 to 200 do
    Fs.AddFile('/Нові/later' + Format('%.3d', [I]), 1);
  Ok := True;
  for I := 0 to 200 do
  begin
    C.GoTo_(0, '/Нові');
    C.Panel[0].Cursor := 1;
    if not C.RequestDelete then
    begin
      Ok := False;
      Break;
    end;
    C.Confirm;
  end;
  FoundRepeated := False;
  for I := 0 to C.TrashSeqCache.N - 1 do
    FoundRepeated := FoundRepeated or
      ((C.TrashSeqCache.E[I].Path.Name = '/Кошик/new200') and
       (C.TrashSeqCache.E[I].Seq = 558));
  Check('повторно видалений шлях не витісняється раніше за старіші записи',
    Ok and (C.TrashSeq = 759) and FoundRepeated);

  C.Free;
  Fs.Free;
end;

procedure TestTrashEmptyBeyondLimit;
var
  Fs: TTruncatedFs;
  C: TCommander;
  L: TTrashList;
  I: LongInt;
begin
  Fs := TTruncatedFs.Create;
  Fs.AddDir('/Кошик');
  { Перший запис — каталог: його TreeBytes змінить Truncated після List. }
  Fs.AddDir('/Кошик/порожня-тека');
  for I := 0 to TRASH_MAX_ENTRIES - 1 do
    Fs.AddFile('/Кошик/item' + Format('%.3d', [I]), 1);
  C := TCommander.Create(Fs);
  Check('сканер переносить сигнал обрізання файлової системи',
    TrashScan(Fs, '/Кошик', L) and
    (L.N = TRASH_MAX_ENTRIES) and L.More);
  C.TrashSeq := 300;
  C.TrashSeqCache.N := 1;
  C.TrashSeqCache.E[0].Path.Name := '/Кошик/item000';
  C.TrashSeqCache.E[0].Seq := 300;

  Check('запит ручного спорожнення приймає переповнений список',
    C.RequestEmptyTrash and (C.TrashCount = TRASH_MAX_ENTRIES));
  C.Confirm;
  Check('ручне спорожнення проходить усі сторінки понад 256 записів',
    (C.LastDone = TRASH_MAX_ENTRIES + 1) and (C.LastSkipped = 0) and
    TrashScan(Fs, C.Trash, L) and (L.N = 0) and (not L.More));
  Check('кеш послідовностей скидається лише після повного спорожнення',
    (C.TrashSeqCache.N = 0) and (C.TrashSeq = 300));

  C.Free;
  Fs.Free;
end;

procedure TestTrashEmptyNestedDirectoryBeyondLimit;
var
  Fs: TTruncatedFs;
  C: TCommander;
  I: LongInt;
begin
  Fs := TTruncatedFs.Create;
  Fs.AddDir('/Кошик');
  Fs.AddDir('/Кошик/велика');
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Кошик/велика/item' + Format('%.3d', [I]), 0);

  C := TCommander.Create(Fs);
  Check('запит спорожнення бачить вкладену теку', C.RequestEmptyTrash);
  C.Confirm;
  Check('вкладене видалення проходить усі сторінки понад EntryMax',
    (C.LastDone = 1) and (C.LastSkipped = 0) and
    (not Fs.Exists('/Кошик/велика')));
  Check('257-й дочірній запис також прибрано',
    (Fs.Count = 2) and
    (not Fs.Exists('/Кошик/велика/item256')));

  C.Free;
  Fs.Free;
end;

procedure TestTrashEmptyFailurePreservesCache;
var
  Fs: TFailingFs;
  C: TCommander;
  L: TTrashList;
  I: LongInt;
  Ok: Boolean;
begin
  Fs := TFailingFs.Create;
  Fs.AddDir('/Кошик');
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Кошик/item' + Format('%.3d', [I]), 1);
  Fs.FailPath := '/Кошик/item000';

  C := TCommander.Create(Fs);
  C.TrashSeq := 555;
  C.TrashSeqCache.N := TRASH_MAX_ENTRIES;
  for I := 0 to TRASH_MAX_ENTRIES - 1 do
  begin
    C.TrashSeqCache.E[I].Path.Name :=
      '/Кошик/item' + Format('%.3d', [I]);
    C.TrashSeqCache.E[I].Path.IsDir := False;
    C.TrashSeqCache.E[I].Path.Size := 1;
    C.TrashSeqCache.E[I].Seq := 300 + I;
  end;

  Ok := C.RequestEmptyTrash;
  Check('часткове спорожнення приймає першу сторінку', Ok and
    (C.TrashCount = TRASH_MAX_ENTRIES));
  if Ok then
    C.Confirm;

  Check('відмова одного Remove зупиняє наступну сторінку',
    Ok and (C.LastDone = TRASH_MAX_ENTRIES - 1) and
    (C.LastSkipped = 1) and Fs.Exists(Fs.FailPath) and
    Fs.Exists('/Кошик/item256'));
  Check('після часткової відмови кеш прибирає знищені шляхи',
    (C.TrashSeqCache.N = 1) and
    (C.TrashSeqCache.E[0].Path.Name = Fs.FailPath) and
    (C.TrashSeqCache.E[0].Seq = 300) and (C.TrashSeq = 555));
  Ok := True;
  for I := 1 to TRASH_MAX_ENTRIES - 1 do
    if (C.TrashSeqCache.E[I].Path.Name <> '') or
       (C.TrashSeqCache.E[I].Seq <> 0) then
      Ok := False;
  Check('хвостові слоти відпускають уже видалені шляхи', Ok);
  Check('після відмови в Кошику лишилися лише невдалий і наступна сторінка',
    TrashScan(Fs, C.Trash, L) and (L.N = 2) and (not L.More));

  C.Free;
  Fs.Free;
end;

procedure TestAutomaticPolicyRequiresCompleteList;
var
  Fs: TTruncatedFs;
  C: TCommander;
  I: LongInt;
begin
  Fs := TTruncatedFs.Create;
  Fs.AddDir('/Кошик');
  Fs.AddDir('/Док');
  Fs.AddFile('/Док/new', 1);
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Кошик/item' + Format('%.3d', [I]), 1);

  C := TCommander.Create(Fs);
  C.TrashMode := Ord(tpLimit);
  C.TrashMaxMB := 0;
  C.TrashMaxItems := 64;
  C.GoTo_(0, '/Док');
  C.Active := 0;
  C.Panel[0].Cursor := 1;

  Check('автоматичне видалення приймається', C.RequestDelete);
  C.Confirm;
  Check('новий предмет переміщено до Кошика',
    (C.LastDone = 1) and Fs.Exists('/Кошик/new') and
    not Fs.Exists('/Док/new'));
  Check('неповний перелік блокує автоматичне спорожнення',
    (C.LastPurged = 0) and
    (C.LastFailText = 'Кошик: неповний список'));
  Check('жоден предмет першої чи прихованої сторінки не знищено',
    Fs.Exists('/Кошик/item000') and Fs.Exists('/Кошик/item256'));

  Check('наступна підтверджена дія приймається', C.RequestMkDir('new-dir'));
  C.Confirm;
  Check('нова успішна дія прибирає старе попередження',
    (C.LastFailText = '') and Fs.Exists('/Док/new-dir'));

  C.Free;
  Fs.Free;
end;

procedure TestCopyRejectsUnknownSourceSize;
var
  Fs: TTruncatedSizedFs;
  C: TCommander;
  I: LongInt;
begin
  Fs := TTruncatedSizedFs.Create;
  Fs.Space := 100000;
  Fs.AddDir('/Док');
  Fs.AddDir('/Док/велика');
  Fs.AddDir('/Куди');
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Док/велика/item' + Format('%.3d', [I]), 10);

  C := TCommander.Create(Fs);
  C.TrashMode := Ord(tpWhenFull);
  C.GoTo_(0, '/Док');
  C.GoTo_(1, '/Куди');
  C.Active := 0;
  { На непорожньому шляху індекс 0 — це перехід «..». }
  C.Panel[0].Cursor := 1;
  Check('запит копіювання теки приймається', C.RequestCopy);
  C.Confirm;
  Check('копіювання відхилено за відомого вільного місця й невідомого розміру джерела',
    (C.LastDone = 0) and (C.LastSkipped = 1) and
    (not Fs.Exists('/Куди/велика')));
  Check('повідомлення про відмову вміщується у TFmShort',
    C.LastFailText = 'невідомий розмір: копію скасовано');

  C.Free;
  Fs.Free;
end;


procedure TestCopyIgnoresUnknownSizeOfSkippedSource;
var
  Fs: TTruncatedSizedFs;
  C: TCommander;
  I: LongInt;
begin
  Fs := TTruncatedSizedFs.Create;
  Fs.Space := 100000;
  Fs.AddDir('/Док');
  Fs.AddDir('/Док/велика');
  Fs.AddFile('/Док/мала', 1);
  Fs.AddDir('/Куди');
  { Ціль для великої теки вже зайнята: її не копіюватимемо. }
  Fs.AddDir('/Куди/велика');
  for I := 0 to TRASH_MAX_ENTRIES do
    Fs.AddFile('/Док/велика/item' + Format('%.3d', [I]), 10);

  C := TCommander.Create(Fs);
  C.TrashMode := Ord(tpWhenFull);
  C.GoTo_(0, '/Док');
  C.GoTo_(1, '/Куди');
  C.Active := 0;
  { Каталог і файл позначаються разом; каталог має невідомий розмір,
    але його ціль уже існує й тому він не входить до копіювання. }
  C.Panel[0].Cursor := 1;
  C.ToggleMark(0);
  C.Panel[0].Cursor := 2;
  C.ToggleMark(0);
  Check('вибрано два джерела, одне з конфліктною ціллю',
    C.RequestCopy and (C.Pend.N = 2) and (C.Pend.Conflicts = 1));
  C.Confirm;
  Check('невідомий розмір пропущеної теки не блокує копіювання іншого файла',
    (C.LastDone = 1) and (C.LastSkipped = 1) and
    Fs.Exists('/Куди/велика') and Fs.Exists('/Куди/мала') and
    (C.LastFailText = ''));

  C.Free;
  Fs.Free;
end;

procedure TestFsLevel;
var
  Fs: TSizedFs;
  L: TTrashList;
  Freed: Int64;
  Failed, N: LongInt;
begin
  Fs := TSizedFs.Create;
  Fs.Space := -1;
  Fs.AddDir('/Кошик');
  Fs.AddFile('/Кошик/a', 100);
  Fs.AddDir('/Кошик/d');
  Fs.AddFile('/Кошик/d/x', 40);
  Fs.AddFile('/Кошик/d/y', 60);
  Check('розмір дерева: каталог рахується з вмістом',
    TreeBytes(Fs, '/Кошик/d') = 100);
  Check('розмір файла береться з батька', TreeBytes(Fs, '/Кошик/a') = 100);
  Check('сканування смітника', TrashScan(Fs, '/Кошик', L) and (L.N = 2) and
    (TrashBytes(L) = 200));
  Check('нема смітника — False', not TrashScan(Fs, '/нема', L));

  TrashScan(Fs, '/Кошик', L);
  L.E[0].Purge := True;
  L.E[1].Purge := True;
  N := TrashPurge(Fs, L, Freed, Failed);
  Check('виконання: усе прибрано разом з вмістом каталогу',
    (N = 2) and (Freed = 200) and (Failed = 0) and
    (not Fs.Exists('/Кошик/d/x')) and (not Fs.Exists('/Кошик/a')));
  Check('сам смітник лишається', Fs.Exists('/Кошик'));

  Fs.AddFile('/Кошик/q', 5);
  Check('ручне спорожнення', (TrashEmpty(Fs, '/Кошик', Freed, Failed) = 1) and
    (Freed = 5) and (not Fs.Exists('/Кошик/q')));
  Fs.Space := -1;
end;

procedure MarkAll(C: TCommander; Count: LongInt);
var
  I: LongInt;
begin
  for I := 1 to Count do
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
end;

procedure TestCommander;
var
  Fs: TSizedFs;
  C: TCommander;
begin
  Fs := TSizedFs.Create;
  Fs.Space := -1;
  Fs.AddDir('/Док');
  Fs.AddFile('/Док/a', 100);
  Fs.AddFile('/Док/b', 100);
  Fs.AddFile('/Док/c', 100);
  Fs.AddDir('/Куди');
  C := TCommander.Create(Fs);
  C.GoTo_(0, '/Док');
  C.GoTo_(1, '/Куди');
  C.Active := 0;

  { Межа за числом: у смітнику не більше двох, найстаріше йде першим. }
  C.TrashMode := Ord(tpLimit);
  C.TrashMaxMB := 0;
  C.TrashMaxItems := 2;
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { a }
  C.GoTo_(0, '/Док');
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { b }
  C.GoTo_(0, '/Док');
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { c: перевищує межу }
  Check('межа 2 предмети: найстаріше прибрано',
    (not Fs.Exists('/Кошик/a')) and Fs.Exists('/Кошик/b') and
    Fs.Exists('/Кошик/c'));
  Check('щойно видалене лежить у смітнику (можна скасувати)',
    Fs.Exists('/Кошик/c') and (C.LastPurged = 1));
  Check('«Скасувати» повертає щойно видалене', C.Undo and Fs.Exists('/Док/c'));

  { Ручне спорожнення. }
  Check('запит спорожнення бачить предмети', C.RequestEmptyTrash and
    (C.TrashCount = 1));
  Check('до підтвердження нічого не зникло', Fs.Exists('/Кошик/b'));
  C.Cancel;
  Check('скасований запит нічого не лишає', Fs.Exists('/Кошик/b') and
    (C.Pend.Kind = opNone));
  C.RequestEmptyTrash;
  C.Confirm;
  Check('підтверджене спорожнення прибирає все', (not Fs.Exists('/Кошик/b')) and
    (C.LastDone = 1));
  Check('порожній смітник не пропонує спорожнення', not C.RequestEmptyTrash);
  Check('після спорожнення «Скасувати» вже не посилається на зниклі',
    not C.Undo);

  { Місце під копію: смітник звільняє, коли бракує. }
  C.TrashMode := Ord(tpWhenFull);
  Fs.AddDir('/Кошик');
  Fs.AddFile('/Кошик/old1', 300);
  Fs.AddFile('/Кошик/old2', 300);
  Fs.Space := 150;                        { потрібно 100 + 100, вільно 150 }
  Fs.AddFile('/Док/a', 100);
  Fs.AddFile('/Док/b', 100);
  C.GoTo_(0, '/Док');
  C.GoTo_(1, '/Куди');
  C.Active := 0;
  MarkAll(C, 2);
  Check('запит копіювання двох', C.RequestCopy and (C.Pend.N = 2));
  C.Confirm;
  Check('місця не вистачало: смітник звільнив рівно потрібне, копію зроблено',
    (C.LastDone = 2) and (C.LastPurged = 1) and
    (not Fs.Exists('/Кошик/old1')) and Fs.Exists('/Кошик/old2'));
  Check('копія на місці', Fs.Exists('/Куди/a') and Fs.Exists('/Куди/b'));

  { Режим «лише вручну»: бракує місця — відмова, смітник не чіпаємо. }
  C.TrashMode := Ord(tpKeep);
  Fs.Space := 10;
  C.GoTo_(0, '/Док');
  C.Active := 0;
  C.Panel[0].Cursor := 3;                { c.: його ще нема в «Куди» }
  C.ToggleMark(0);
  C.RequestCopy;
  C.Confirm;
  Check('лише вручну: місця нема — копіювання відхилено, смітник цілий',
    (C.LastDone = 0) and Fs.Exists('/Кошик/old2') and (C.LastPurged = 0));
  C.Free;
  Fs.Free;
end;

begin
  WriteLn('== Смітник ==');
  TestPlan;
  TestUnknownTreeSize;
  TestExistingFileMissingFromParentList;
  TestLongPath;
  TestTrashSequenceCache;
  TestTrashEmptyBeyondLimit;
  TestTrashEmptyNestedDirectoryBeyondLimit;
  TestTrashEmptyFailurePreservesCache;
  TestAutomaticPolicyRequiresCompleteList;
  TestCopyRejectsUnknownSourceSize;
  TestCopyIgnoresUnknownSizeOfSkippedSource;
  TestFsLevel;
  TestCommander;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures <> 0 then Halt(1);
end.
