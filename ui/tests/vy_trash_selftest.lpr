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
    Result.E[I].Path := '/Кошик/' + IntToStr(I);
    Result.E[I].Bytes := Sizes[I];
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

procedure TestPathBounds;
var
  Utf8_255, Utf8_256, Ascii_255, Ascii_256: string;
  Root, Prefix, Name, SourcePath, TrashPath: string;
  I, NameLength: LongInt;
  Fs: TMemFs;
  C: TCommander;
  L: TTrashList;
begin
  Ascii_255 := StringOfChar('x', TRASH_PATH_MAX_BYTES);
  Ascii_256 := StringOfChar('x', TRASH_PATH_MAX_BYTES + 1);
  Check('trash path accepts exactly 255 ASCII bytes',
    TrashPathFits(PAnsiChar(Ascii_255), Length(Ascii_255)));
  Check('trash path refuses 256 ASCII bytes',
    not TrashPathFits(PAnsiChar(Ascii_256), Length(Ascii_256)));

  Utf8_255 := '';
  Utf8_256 := '';
  for I := 1 to 127 do
  begin
    Utf8_255 := Utf8_255 + #$D1#$8F;
    Utf8_256 := Utf8_256 + #$D1#$8F;
  end;
  Utf8_255 := Utf8_255 + 'x';
  Utf8_256 := Utf8_256 + #$D1#$8F;
  Check('trash path counts UTF-8 bytes, not characters (255 fits)',
    (Length(Utf8_255) = 255) and
    TrashPathFits(PAnsiChar(Utf8_255), Length(Utf8_255)));
  Check('trash path counts UTF-8 bytes, not characters (256 refuses)',
    (Length(Utf8_256) = 256) and
    (not TrashPathFits(PAnsiChar(Utf8_256), Length(Utf8_256))));

  Root := '/Кошик';
  Prefix := Root + '/';
  Fs := TMemFs.Create;
  try
    Fs.AddDir(Root);
    NameLength := TRASH_PATH_MAX_BYTES - Length(Prefix);
    Fs.AddFile(Prefix + StringOfChar('a', NameLength), 1);
    Check('TrashScan accepts an exact 255-byte full path',
      TrashScan(Fs, Root, L) and (L.N = 1) and
      (Length(L.E[0].Path) = TRASH_PATH_MAX_BYTES));

    NameLength := TRASH_PATH_MAX_BYTES + 1 - Length(Prefix);
    Fs.AddFile(Prefix + StringOfChar('b', NameLength), 2);
    Check('TrashScan refuses an overlong entry and clears partial results',
      (not TrashScan(Fs, Root, L)) and (L.N = 0));
  finally
    Fs.Free;
  end;

  { A fitting path must move to the trash, be indexed byte-for-byte,
    and restore through Undo without shortening either name. }
  Fs := TMemFs.Create;
  try
    Fs.AddDir('/Док');
    NameLength := TRASH_PATH_MAX_BYTES - Length(Prefix);
    Name := StringOfChar('c', NameLength);
    SourcePath := JoinPath('/Док', Name);
    TrashPath := JoinPath(Root, Name);
    Fs.AddFile(SourcePath, 7);
    C := TCommander.Create(Fs);
    try
      C.TrashMode := Ord(tpLimit);
      C.GoTo_(0, '/Док');
      C.Panel[0].Cursor := 1;
      Check('exact-boundary delete request is accepted', C.RequestDelete);
      C.Confirm;
      Check('255-byte trash destination moves without truncation',
        (not Fs.Exists(SourcePath)) and Fs.Exists(TrashPath) and
        (C.LastDone = 1) and (C.LastSkipped = 0));
      Check('bounded trash entry preserves the full destination',
        TrashScan(Fs, Root, L) and (L.N = 1) and
        (L.E[0].Path = TrashPath));
      if C.TrashLogN > 0 then
      begin
        TrashSetSeq(L, PAnsiChar(C.TrashLogPath[0]),
          Length(C.TrashLogPath[0]), C.TrashLogSeq[0]);
        Check('byte-span sequence lookup matches the complete path',
          L.E[0].Seq = C.TrashLogSeq[0]);
      end
      else
        Check('byte-span sequence lookup has a log entry', False);
      Check('Undo restores the complete 255-byte source path',
        C.Undo and Fs.Exists(SourcePath) and (not Fs.Exists(TrashPath)));
    finally
      C.Free;
    end;
  finally
    Fs.Free;
  end;

  { Overlong destination is refused before Fs.Move. }
  Fs := TMemFs.Create;
  try
    Fs.AddDir('/Док');
    NameLength := TRASH_PATH_MAX_BYTES + 1 - Length(Prefix);
    Name := StringOfChar('d', NameLength);
    SourcePath := JoinPath('/Док', Name);
    TrashPath := JoinPath(Root, Name);
    Fs.AddFile(SourcePath, 9);
    C := TCommander.Create(Fs);
    try
      C.GoTo_(0, '/Док');
      C.Panel[0].Cursor := 1;
      Check('overlong delete request remains previewable', C.RequestDelete);
      C.Confirm;
      Check('overlong delete is refused before the file move',
        Fs.Exists(SourcePath) and (not Fs.Exists(TrashPath)) and
        (C.LastDone = 0) and (C.LastSkipped = 1));
      Check('refusal is explained in the Commander status',
        C.LastFailText = 'шлях до Кошика задовгий');
      Check('refused delete publishes no trash log or undo batch',
        (C.TrashLogN = 0) and (not C.Undo));
    finally
      C.Free;
    end;
  finally
    Fs.Free;
  end;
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
  TestFsLevel;
  TestPathBounds;
  TestCommander;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures <> 0 then Halt(1);
end.
