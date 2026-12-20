{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест см╕тника: план спорожнення, меж╕, захист щойно видаленого, ручне
  спорожнення й м╕сце п╕д коп╕ю.

  Запуск: vy_trash_selftest --selftest }
program vy_trash_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_fm, vy_trash;

type
  { Система з керованим в╕льним м╕сцем. }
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
  Size := TreeBytes(Self, P);          { в╕льне м╕сце росте на розм╕р прибраного }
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
    Result.E[I].Seq := I + 1;      { 0 найстар╕ший }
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
  Check('типова пол╕тика: коли браку╓ м╕сця', P.Mode = tpWhenFull);

  L := MakeList([10, 20, 30, 40]);
  Check('коли браку╓: м╕сця досить - н╕чого не ч╕па╓мо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 50, 100, 0) and
    (not L.E[0].Purge) and (not L.E[3].Purge));
  Check('коли браку╓: нев╕доме в╕льне - н╕чого не ч╕па╓мо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 500, -1, 0) and (not L.E[0].Purge));

  L := MakeList([10, 20, 30, 40]);
  Check('коли браку╓: мету досягнуто',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 100, 70, 0));
  Check('коли браку╓: найстар╕ш╕, ╕ р╕вно ст╕льки, ск╕льки треба',
    L.E[0].Purge and L.E[1].Purge and (not L.E[2].Purge) and (not L.E[3].Purge));

  L := MakeList([10, 20]);
  Check('коли браку╓: усього см╕тника мало - в╕дмова',
    not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 0));
  Check('...але все дозволене позначено', L.E[0].Purge and L.E[1].Purge);

  L := MakeList([10, 20, 30]);
  Check('захищене не ч╕па╓ться, нав╕ть коли мети не досягнуто',
    (not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 2)) and
    L.E[0].Purge and (not L.E[1].Purge) and (not L.E[2].Purge));

  L := MakeList([10, 20, 30]);
  Check('режим "н╕коли": н╕чого не познача╓',
    (not TrashPlan(Policy(tpKeep, 0, 0), L, 100, 0, 0)) and (not L.E[0].Purge));
  Check('режим "н╕коли": м╕сця досить - Ok',
    TrashPlan(Policy(tpKeep, 0, 0), L, 100, 100, 0));

  L := MakeList([10, 20, 30, 40]);
  Check('межа за обсягом 60: прибрано три найстар╕ш╕ (стало 40)',
    TrashPlan(Policy(tpLimit, 60, 0), L, 0, -1, 0) and L.E[0].Purge and
    L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('межа за числом 3: прибира╓ одне найстар╕ше',
    TrashPlan(Policy(tpLimit, 0, 3), L, 0, -1, 0) and L.E[0].Purge and
    (not L.E[1].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('меж╕ в порядку: н╕чого не прибира╓',
    TrashPlan(Policy(tpLimit, 1000, 10), L, 0, -1, 0) and (not L.E[0].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check('межа 5 байт╕в, але нове захищене: межу не досягнуто, нове ц╕ле',
    (not TrashPlan(Policy(tpLimit, 5, 0), L, 0, -1, 4)) and
    L.E[0].Purge and L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));

  { Нев╕дом╕ Seq (0) - найстар╕ш╕. }
  L := MakeList([10, 20, 30]);
  L.E[2].Seq := 0;
  TrashPlan(Policy(tpLimit, 0, 2), L, 0, -1, 0);
  Check('предмет без номера вважа╓ться найстар╕шим', L.E[2].Purge and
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
  Check('розм╕р дерева: каталог раху╓ться з вм╕стом',
    TreeBytes(Fs, '/Кошик/d') = 100);
  Check('розм╕р файла береться з батька', TreeBytes(Fs, '/Кошик/a') = 100);
  Check('сканування см╕тника', TrashScan(Fs, '/Кошик', L) and (L.N = 2) and
    (TrashBytes(L) = 200));
  Check('нема см╕тника - False', not TrashScan(Fs, '/нема', L));

  TrashScan(Fs, '/Кошик', L);
  L.E[0].Purge := True;
  L.E[1].Purge := True;
  N := TrashPurge(Fs, L, Freed, Failed);
  Check('виконання: усе прибрано разом з вм╕стом каталогу',
    (N = 2) and (Freed = 200) and (Failed = 0) and
    (not Fs.Exists('/Кошик/d/x')) and (not Fs.Exists('/Кошик/a')));
  Check('сам см╕тник лиша╓ться', Fs.Exists('/Кошик'));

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

  { Межа за числом: у см╕тнику не б╕льше двох, найстар╕ше йде першим. }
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
  C.RequestDelete; C.Confirm;           { c: перевищу╓ межу }
  Check('межа 2 предмети: найстар╕ше прибрано',
    (not Fs.Exists('/Кошик/a')) and Fs.Exists('/Кошик/b') and
    Fs.Exists('/Кошик/c'));
  Check('щойно видалене лежить у см╕тнику (можна скасувати)',
    Fs.Exists('/Кошик/c') and (C.LastPurged = 1));
  Check('"Скасувати" поверта╓ щойно видалене', C.Undo and Fs.Exists('/Док/c'));

  { Ручне спорожнення. }
  Check('запит спорожнення бачить предмети', C.RequestEmptyTrash and
    (C.TrashCount = 1));
  Check('до п╕дтвердження н╕чого не зникло', Fs.Exists('/Кошик/b'));
  C.Cancel;
  Check('скасований запит н╕чого не лиша╓', Fs.Exists('/Кошик/b') and
    (C.Pend.Kind = opNone));
  C.RequestEmptyTrash;
  C.Confirm;
  Check('п╕дтверджене спорожнення прибира╓ все', (not Fs.Exists('/Кошик/b')) and
    (C.LastDone = 1));
  Check('порожн╕й см╕тник не пропону╓ спорожнення', not C.RequestEmptyTrash);
  Check('п╕сля спорожнення "Скасувати" вже не посила╓ться на зникл╕',
    not C.Undo);

  { М╕сце п╕д коп╕ю: см╕тник зв╕льня╓, коли браку╓. }
  C.TrashMode := Ord(tpWhenFull);
  Fs.AddDir('/Кошик');
  Fs.AddFile('/Кошик/old1', 300);
  Fs.AddFile('/Кошик/old2', 300);
  Fs.Space := 150;                        { потр╕бно 100 + 100, в╕льно 150 }
  Fs.AddFile('/Док/a', 100);
  Fs.AddFile('/Док/b', 100);
  C.GoTo_(0, '/Док');
  C.GoTo_(1, '/Куди');
  C.Active := 0;
  MarkAll(C, 2);
  Check('запит коп╕ювання двох', C.RequestCopy and (C.Pend.N = 2));
  C.Confirm;
  Check('м╕сця не вистачало: см╕тник зв╕льнив р╕вно потр╕бне, коп╕ю зроблено',
    (C.LastDone = 2) and (C.LastPurged = 1) and
    (not Fs.Exists('/Кошик/old1')) and Fs.Exists('/Кошик/old2'));
  Check('коп╕я на м╕сц╕', Fs.Exists('/Куди/a') and Fs.Exists('/Куди/b'));

  { Режим "лише вручну": браку╓ м╕сця - в╕дмова, см╕тник не ч╕па╓мо. }
  C.TrashMode := Ord(tpKeep);
  Fs.Space := 10;
  C.GoTo_(0, '/Док');
  C.Active := 0;
  C.Panel[0].Cursor := 3;                { c.: його ще нема в "Куди" }
  C.ToggleMark(0);
  C.RequestCopy;
  C.Confirm;
  Check('лише вручну: м╕сця нема - коп╕ювання в╕дхилено, см╕тник ц╕лий',
    (C.LastDone = 0) and Fs.Exists('/Кошик/old2') and (C.LastPurged = 0));
  C.Free;
  Fs.Free;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('== См╕тник ==');
  TestPlan;
  TestFsLevel;
  TestCommander;
  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failures);
  if Failures <> 0 then Halt(1);
end.
