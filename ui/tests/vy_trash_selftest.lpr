{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест смітника: план спорожнення, межі, захист щойно видаленого, ручне
  спорожнення й місце під копію.

  Запуск: vy_trash_selftest --selftest }
program vy_trash_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fm, vy_fm_fs, vy_trash;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

{ Кероване вільне місце: колишній підклас TSizedFs став звичайним TMemFs, а
  FreeBytes і Remove - двома явними процедурами. Стан (скільки вільно) тримає
  ця змінна, нею керує тест. }
var
  SizedSpace: Int64 = -1;

function SizedFreeBytes(Ctx: TFsContext): Int64;
begin
  SizedFreeBytes := SizedSpace;
end;

function SizedRemove(Ctx: TFsContext; const P: string): Boolean;
var
  Size: Int64;
begin
  Size := TreeBytes(MemFsAsFs(PMemFs(Ctx)^), P);   { вільне місце росте на розмір прибраного }
  SizedRemove := FsRemove(MemFsAsFs(PMemFs(Ctx)^), P);
  if SizedRemove and (SizedSpace >= 0) then
    SizedSpace := SizedSpace + Size;
end;

{ Система в пам'яті M і її таблиця F: усе як у TMemFs, лише вільного місця
  вона знає більше. }
procedure SizedFsInit(var M: TMemFs; var F: TFs);
begin
  MemFsInit(M);
  F := MemFsAsFs(M);
  F.FreeBytes := @SizedFreeBytes;
  F.Remove := @SizedRemove;
  SizedSpace := -1;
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
  MakeList.N := Length(Sizes);
  MakeList.More := False;
  for I := 0 to High(Sizes) do
  begin
    MakeList.E[I].Path := '/Кошик/' + IntToStr(I);
    MakeList.E[I].Bytes := Sizes[I];
    MakeList.E[I].Seq := I + 1;      { 0 найстаріший }
    MakeList.E[I].Purge := False;
  end;
end;

function Policy(M: TTrashMode; MaxBytes: Int64; MaxItems: LongInt): TTrashPolicy;
begin
  Policy.Mode := M;
  Policy.MaxBytes := MaxBytes;
  Policy.MaxItems := MaxItems;
end;

procedure TestPlan;
var
  L: TTrashList;
  P: TTrashPolicy;
begin
  TrashPolicyDefault(P);
  Check('типова політика: коли бракує місця', P.Mode = tpWhenFull);

  L := MakeList([10, 20, 30, 40]);
  Check('коли бракує: місця досить - нічого не чіпаємо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 50, 100, 0) and
    (not L.E[0].Purge) and (not L.E[3].Purge));
  Check('коли бракує: невідоме вільне - нічого не чіпаємо',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 500, -1, 0) and (not L.E[0].Purge));

  L := MakeList([10, 20, 30, 40]);
  Check('коли бракує: мету досягнуто',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 100, 70, 0));
  Check('коли бракує: найстаріші, і рівно стільки, скільки треба',
    L.E[0].Purge and L.E[1].Purge and (not L.E[2].Purge) and (not L.E[3].Purge));

  L := MakeList([10, 20]);
  Check('коли бракує: усього смітника мало - відмова',
    not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 0));
  Check('...але все дозволене позначено', L.E[0].Purge and L.E[1].Purge);

  L := MakeList([10, 20, 30]);
  Check('захищене не чіпається, навіть коли мети не досягнуто',
    (not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 2)) and
    L.E[0].Purge and (not L.E[1].Purge) and (not L.E[2].Purge));

  L := MakeList([10, 20, 30]);
  Check('режим "ніколи": нічого не позначає',
    (not TrashPlan(Policy(tpKeep, 0, 0), L, 100, 0, 0)) and (not L.E[0].Purge));
  Check('режим "ніколи": місця досить - Ok',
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

  { Невідомі Seq (0) - найстаріші. }
  L := MakeList([10, 20, 30]);
  L.E[2].Seq := 0;
  TrashPlan(Policy(tpLimit, 0, 2), L, 0, -1, 0);
  Check('предмет без номера вважається найстарішим', L.E[2].Purge and
    (not L.E[0].Purge));
end;

procedure TestFsLevel;
var
  Fs: TMemFs;
  FF: TFs;
  L: TTrashList;
  Freed: Int64;
  Failed, N: LongInt;
begin
  SizedFsInit(Fs, FF);
  SizedSpace := -1;
  MemFsAddDir(Fs, '/Кошик');
  MemFsAddFile(Fs, '/Кошик/a', 100);
  MemFsAddDir(Fs, '/Кошик/d');
  MemFsAddFile(Fs, '/Кошик/d/x', 40);
  MemFsAddFile(Fs, '/Кошик/d/y', 60);
  Check('розмір дерева: каталог рахується з вмістом',
    TreeBytes(FF, '/Кошик/d') = 100);
  Check('розмір файла береться з батька', TreeBytes(FF, '/Кошик/a') = 100);
  Check('сканування смітника', TrashScan(FF, '/Кошик', L) and (L.N = 2) and
    (TrashBytes(L) = 200));
  Check('нема смітника - False', not TrashScan(FF, '/нема', L));

  TrashScan(FF, '/Кошик', L);
  L.E[0].Purge := True;
  L.E[1].Purge := True;
  N := TrashPurge(FF, L, Freed, Failed);
  Check('виконання: усе прибрано разом з вмістом каталогу',
    (N = 2) and (Freed = 200) and (Failed = 0) and
    (not FsExists(FF, '/Кошик/d/x')) and (not FsExists(FF, '/Кошик/a')));
  Check('сам смітник лишається', FsExists(FF, '/Кошик'));

  MemFsAddFile(Fs, '/Кошик/q', 5);
  Check('ручне спорожнення', (TrashEmpty(FF, '/Кошик', Freed, Failed) = 1) and
    (Freed = 5) and (not FsExists(FF, '/Кошик/q')));
  SizedSpace := -1;
end;

procedure MarkAll(var C: TCommander; Count: LongInt);
var
  I: LongInt;
begin
  for I := 1 to Count do
  begin
    C.Panel[0].Cursor := I;
    CommanderToggleMark(C, 0);
  end;
end;

procedure TestCommander;
var
  Fs: TMemFs;
  FF: TFs;
  C: TCommander;
begin
  SizedFsInit(Fs, FF);
  SizedSpace := -1;
  MemFsAddDir(Fs, '/Док');
  MemFsAddFile(Fs, '/Док/a', 100);
  MemFsAddFile(Fs, '/Док/b', 100);
  MemFsAddFile(Fs, '/Док/c', 100);
  MemFsAddDir(Fs, '/Куди');
  CommanderInit(C, FF);
  CommanderGoTo(C, 0, '/Док');
  CommanderGoTo(C, 1, '/Куди');
  C.Active := 0;

  { Межа за числом: у смітнику не більше двох, найстаріше йде першим. }
  C.TrashMode := Ord(tpLimit);
  C.TrashMaxMB := 0;
  C.TrashMaxItems := 2;
  C.Panel[0].Cursor := 1;
  CommanderRequestDelete(C); CommanderConfirm(C);           { a }
  CommanderGoTo(C, 0, '/Док');
  C.Panel[0].Cursor := 1;
  CommanderRequestDelete(C); CommanderConfirm(C);           { b }
  CommanderGoTo(C, 0, '/Док');
  C.Panel[0].Cursor := 1;
  CommanderRequestDelete(C); CommanderConfirm(C);           { c: перевищує межу }
  Check('межа 2 предмети: найстаріше прибрано',
    (not FsExists(FF, '/Кошик/a')) and FsExists(FF, '/Кошик/b') and
    FsExists(FF, '/Кошик/c'));
  Check('щойно видалене лежить у смітнику (можна скасувати)',
    FsExists(FF, '/Кошик/c') and (C.LastPurged = 1));
  Check('"Скасувати" повертає щойно видалене', CommanderUndo(C) and FsExists(FF, '/Док/c'));

  { Ручне спорожнення. }
  Check('запит спорожнення бачить предмети', CommanderRequestEmptyTrash(C) and
    (C.TrashCount = 1));
  Check('до підтвердження нічого не зникло', FsExists(FF, '/Кошик/b'));
  CommanderCancel(C);
  Check('скасований запит нічого не лишає', FsExists(FF, '/Кошик/b') and
    (C.Pend.Kind = opNone));
  CommanderRequestEmptyTrash(C);
  CommanderConfirm(C);
  Check('підтверджене спорожнення прибирає все', (not FsExists(FF, '/Кошик/b')) and
    (C.LastDone = 1));
  Check('порожній смітник не пропонує спорожнення', not CommanderRequestEmptyTrash(C));
  Check('після спорожнення "Скасувати" вже не посилається на зниклі',
    not CommanderUndo(C));

  { Місце під копію: смітник звільняє, коли бракує. }
  C.TrashMode := Ord(tpWhenFull);
  MemFsAddDir(Fs, '/Кошик');
  MemFsAddFile(Fs, '/Кошик/old1', 300);
  MemFsAddFile(Fs, '/Кошик/old2', 300);
  SizedSpace := 150;                        { потрібно 100 + 100, вільно 150 }
  MemFsAddFile(Fs, '/Док/a', 100);
  MemFsAddFile(Fs, '/Док/b', 100);
  CommanderGoTo(C, 0, '/Док');
  CommanderGoTo(C, 1, '/Куди');
  C.Active := 0;
  MarkAll(C, 2);
  Check('запит копіювання двох', CommanderRequestCopy(C) and (C.Pend.N = 2));
  CommanderConfirm(C);
  Check('місця не вистачало: смітник звільнив рівно потрібне, копію зроблено',
    (C.LastDone = 2) and (C.LastPurged = 1) and
    (not FsExists(FF, '/Кошик/old1')) and FsExists(FF, '/Кошик/old2'));
  Check('копія на місці', FsExists(FF, '/Куди/a') and FsExists(FF, '/Куди/b'));

  { Режим "лише вручну": бракує місця - відмова, смітник не чіпаємо. }
  C.TrashMode := Ord(tpKeep);
  SizedSpace := 10;
  CommanderGoTo(C, 0, '/Док');
  C.Active := 0;
  C.Panel[0].Cursor := 3;                { c.: його ще нема в "Куди" }
  CommanderToggleMark(C, 0);
  CommanderRequestCopy(C);
  CommanderConfirm(C);
  Check('лише вручну: місця нема - копіювання відхилено, смітник цілий',
    (C.LastDone = 0) and FsExists(FF, '/Кошик/old2') and (C.LastPurged = 0));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('== Смітник ==');
  TestPlan;
  TestFsLevel;
  TestCommander;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures <> 0 then Halt(1);
end.
