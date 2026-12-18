{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест см╕тника: план спорожнення, меж╕, захист щойно видаленого, ручне
  спорожнення й м╕сце п╕д коп╕ю.

  Запуск: vy_trash_selftest --selftest }
program vy_trash_selftest;

{$mode objfpc}{$H+}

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
    Result.E[I].Path := '/'#$EB#$CF#$DB#$C9#$CB'/' + IntToStr(I);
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
  Check(#$D4#$C9#$D0#$CF#$D7#$C1' '#$D0#$CF#$CC#$A6#$D4#$C9#$CB#$C1': '#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4' '#$CD#$A6#$D3#$C3#$D1'', P.Mode = tpWhenFull);

  L := MakeList([10, 20, 30, 40]);
  Check(#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4': '#$CD#$A6#$D3#$C3#$D1' '#$C4#$CF#$D3#$C9#$D4#$D8' - '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$CD#$CF'',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 50, 100, 0) and
    (not L.E[0].Purge) and (not L.E[3].Purge));
  Check(#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D7#$A6#$CC#$D8#$CE#$C5' - '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$CD#$CF'',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 500, -1, 0) and (not L.E[0].Purge));

  L := MakeList([10, 20, 30, 40]);
  Check(#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4': '#$CD#$C5#$D4#$D5' '#$C4#$CF#$D3#$D1#$C7#$CE#$D5#$D4#$CF'',
    TrashPlan(Policy(tpWhenFull, 0, 0), L, 100, 70, 0));
  Check(#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4': '#$CE#$C1#$CA#$D3#$D4#$C1#$D2#$A6#$DB#$A6', '#$A6' '#$D2#$A6#$D7#$CE#$CF' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D4#$D2#$C5#$C2#$C1'',
    L.E[0].Purge and L.E[1].Purge and (not L.E[2].Purge) and (not L.E[3].Purge));

  L := MakeList([10, 20]);
  Check(#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4': '#$D5#$D3#$D8#$CF#$C7#$CF' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB#$C1' '#$CD#$C1#$CC#$CF' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 0));
  Check('...'#$C1#$CC#$C5' '#$D7#$D3#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF'', L.E[0].Purge and L.E[1].Purge);

  L := MakeList([10, 20, 30]);
  Check(#$DA#$C1#$C8#$C9#$DD#$C5#$CE#$C5' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$D4#$D8#$D3#$D1', '#$CE#$C1#$D7#$A6#$D4#$D8' '#$CB#$CF#$CC#$C9' '#$CD#$C5#$D4#$C9' '#$CE#$C5' '#$C4#$CF#$D3#$D1#$C7#$CE#$D5#$D4#$CF'',
    (not TrashPlan(Policy(tpWhenFull, 0, 0), L, 1000, 0, 2)) and
    L.E[0].Purge and (not L.E[1].Purge) and (not L.E[2].Purge));

  L := MakeList([10, 20, 30]);
  Check(#$D2#$C5#$D6#$C9#$CD' "'#$CE#$A6#$CB#$CF#$CC#$C9'": '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4'',
    (not TrashPlan(Policy(tpKeep, 0, 0), L, 100, 0, 0)) and (not L.E[0].Purge));
  Check(#$D2#$C5#$D6#$C9#$CD' "'#$CE#$A6#$CB#$CF#$CC#$C9'": '#$CD#$A6#$D3#$C3#$D1' '#$C4#$CF#$D3#$C9#$D4#$D8' - Ok',
    TrashPlan(Policy(tpKeep, 0, 0), L, 100, 100, 0));

  L := MakeList([10, 20, 30, 40]);
  Check(#$CD#$C5#$D6#$C1' '#$DA#$C1' '#$CF#$C2#$D3#$D1#$C7#$CF#$CD' 60: '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF' '#$D4#$D2#$C9' '#$CE#$C1#$CA#$D3#$D4#$C1#$D2#$A6#$DB#$A6' ('#$D3#$D4#$C1#$CC#$CF' 40)',
    TrashPlan(Policy(tpLimit, 60, 0), L, 0, -1, 0) and L.E[0].Purge and
    L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check(#$CD#$C5#$D6#$C1' '#$DA#$C1' '#$DE#$C9#$D3#$CC#$CF#$CD' 3: '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CF#$C4#$CE#$C5' '#$CE#$C1#$CA#$D3#$D4#$C1#$D2#$A6#$DB#$C5'',
    TrashPlan(Policy(tpLimit, 0, 3), L, 0, -1, 0) and L.E[0].Purge and
    (not L.E[1].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check(#$CD#$C5#$D6#$A6' '#$D7' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5': '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4'',
    TrashPlan(Policy(tpLimit, 1000, 10), L, 0, -1, 0) and (not L.E[0].Purge));
  L := MakeList([10, 20, 30, 40]);
  Check(#$CD#$C5#$D6#$C1' 5 '#$C2#$C1#$CA#$D4#$A6#$D7', '#$C1#$CC#$C5' '#$CE#$CF#$D7#$C5' '#$DA#$C1#$C8#$C9#$DD#$C5#$CE#$C5': '#$CD#$C5#$D6#$D5' '#$CE#$C5' '#$C4#$CF#$D3#$D1#$C7#$CE#$D5#$D4#$CF', '#$CE#$CF#$D7#$C5' '#$C3#$A6#$CC#$C5'',
    (not TrashPlan(Policy(tpLimit, 5, 0), L, 0, -1, 4)) and
    L.E[0].Purge and L.E[1].Purge and L.E[2].Purge and (not L.E[3].Purge));

  { Нев╕дом╕ Seq (0) - найстар╕ш╕. }
  L := MakeList([10, 20, 30]);
  L.E[2].Seq := 0;
  TrashPlan(Policy(tpLimit, 0, 2), L, 0, -1, 0);
  Check(#$D0#$D2#$C5#$C4#$CD#$C5#$D4' '#$C2#$C5#$DA' '#$CE#$CF#$CD#$C5#$D2#$C1' '#$D7#$D7#$C1#$D6#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$CA#$D3#$D4#$C1#$D2#$A6#$DB#$C9#$CD'', L.E[2].Purge and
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
  Fs.AddDir('/'#$EB#$CF#$DB#$C9#$CB'');
  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/a', 100);
  Fs.AddDir('/'#$EB#$CF#$DB#$C9#$CB'/d');
  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/d/x', 40);
  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/d/y', 60);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$C4#$C5#$D2#$C5#$D7#$C1': '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D7#$CD#$A6#$D3#$D4#$CF#$CD'',
    TreeBytes(Fs, '/'#$EB#$CF#$DB#$C9#$CB'/d') = 100);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$C6#$C1#$CA#$CC#$C1' '#$C2#$C5#$D2#$C5#$D4#$D8#$D3#$D1' '#$DA' '#$C2#$C1#$D4#$D8#$CB#$C1'', TreeBytes(Fs, '/'#$EB#$CF#$DB#$C9#$CB'/a') = 100);
  Check(#$D3#$CB#$C1#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB#$C1'', TrashScan(Fs, '/'#$EB#$CF#$DB#$C9#$CB'', L) and (L.N = 2) and
    (TrashBytes(L) = 200));
  Check(#$CE#$C5#$CD#$C1' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB#$C1' - False', not TrashScan(Fs, '/'#$CE#$C5#$CD#$C1'', L));

  TrashScan(Fs, '/'#$EB#$CF#$DB#$C9#$CB'', L);
  L.E[0].Purge := True;
  L.E[1].Purge := True;
  N := TrashPurge(Fs, L, Freed, Failed);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CE#$D1': '#$D5#$D3#$C5' '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF' '#$D2#$C1#$DA#$CF#$CD' '#$DA' '#$D7#$CD#$A6#$D3#$D4#$CF#$CD' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'',
    (N = 2) and (Freed = 200) and (Failed = 0) and
    (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/d/x')) and (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/a')));
  Check(#$D3#$C1#$CD' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'', Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB''));

  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/q', 5);
  Check(#$D2#$D5#$DE#$CE#$C5' '#$D3#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$CE#$CE#$D1'', (TrashEmpty(Fs, '/'#$EB#$CF#$DB#$C9#$CB'', Freed, Failed) = 1) and
    (Freed = 5) and (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/q')));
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
  Fs.AddDir('/'#$E4#$CF#$CB'');
  Fs.AddFile('/'#$E4#$CF#$CB'/a', 100);
  Fs.AddFile('/'#$E4#$CF#$CB'/b', 100);
  Fs.AddFile('/'#$E4#$CF#$CB'/c', 100);
  Fs.AddDir('/'#$EB#$D5#$C4#$C9'');
  C := TCommander.Create(Fs);
  C.GoTo_(0, '/'#$E4#$CF#$CB'');
  C.GoTo_(1, '/'#$EB#$D5#$C4#$C9'');
  C.Active := 0;

  { Межа за числом: у см╕тнику не б╕льше двох, найстар╕ше йде першим. }
  C.TrashMode := Ord(tpLimit);
  C.TrashMaxMB := 0;
  C.TrashMaxItems := 2;
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { a }
  C.GoTo_(0, '/'#$E4#$CF#$CB'');
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { b }
  C.GoTo_(0, '/'#$E4#$CF#$CB'');
  C.Panel[0].Cursor := 1;
  C.RequestDelete; C.Confirm;           { c: перевищу╓ межу }
  Check(#$CD#$C5#$D6#$C1' 2 '#$D0#$D2#$C5#$C4#$CD#$C5#$D4#$C9': '#$CE#$C1#$CA#$D3#$D4#$C1#$D2#$A6#$DB#$C5' '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF'',
    (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/a')) and Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/b') and
    Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/c'));
  Check(#$DD#$CF#$CA#$CE#$CF' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$C5' '#$CC#$C5#$D6#$C9#$D4#$D8' '#$D5' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB#$D5' ('#$CD#$CF#$D6#$CE#$C1' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9')',
    Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/c') and (C.LastPurged = 1));
  Check('"'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$DD#$CF#$CA#$CE#$CF' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$C5'', C.Undo and Fs.Exists('/'#$E4#$CF#$CB'/c'));

  { Ручне спорожнення. }
  Check(#$DA#$C1#$D0#$C9#$D4' '#$D3#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$CE#$CE#$D1' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$D0#$D2#$C5#$C4#$CD#$C5#$D4#$C9'', C.RequestEmptyTrash and
    (C.TrashCount = 1));
  Check(#$C4#$CF' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CE#$C9#$CB#$CC#$CF'', Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/b'));
  C.Cancel;
  Check(#$D3#$CB#$C1#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D4' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4'', Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/b') and
    (C.Pend.Kind = opNone));
  C.RequestEmptyTrash;
  C.Confirm;
  Check(#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C5' '#$D3#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$D7#$D3#$C5'', (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/b')) and
    (C.LastDone = 1));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB' '#$CE#$C5' '#$D0#$D2#$CF#$D0#$CF#$CE#$D5#$A4' '#$D3#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$CE#$CE#$D1'', not C.RequestEmptyTrash);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D3#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$CE#$CE#$D1' "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$D6#$C5' '#$CE#$C5' '#$D0#$CF#$D3#$C9#$CC#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$DA#$CE#$C9#$CB#$CC#$A6'',
    not C.Undo);

  { М╕сце п╕д коп╕ю: см╕тник зв╕льня╓, коли браку╓. }
  C.TrashMode := Ord(tpWhenFull);
  Fs.AddDir('/'#$EB#$CF#$DB#$C9#$CB'');
  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/old1', 300);
  Fs.AddFile('/'#$EB#$CF#$DB#$C9#$CB'/old2', 300);
  Fs.Space := 150;                        { потр╕бно 100 + 100, в╕льно 150 }
  Fs.AddFile('/'#$E4#$CF#$CB'/a', 100);
  Fs.AddFile('/'#$E4#$CF#$CB'/b', 100);
  C.GoTo_(0, '/'#$E4#$CF#$CB'');
  C.GoTo_(1, '/'#$EB#$D5#$C4#$C9'');
  C.Active := 0;
  MarkAll(C, 2);
  Check(#$DA#$C1#$D0#$C9#$D4' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$C4#$D7#$CF#$C8'', C.RequestCopy and (C.Pend.N = 2));
  C.Confirm;
  Check(#$CD#$A6#$D3#$C3#$D1' '#$CE#$C5' '#$D7#$C9#$D3#$D4#$C1#$DE#$C1#$CC#$CF': '#$D3#$CD#$A6#$D4#$CE#$C9#$CB' '#$DA#$D7#$A6#$CC#$D8#$CE#$C9#$D7' '#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C5', '#$CB#$CF#$D0#$A6#$C0' '#$DA#$D2#$CF#$C2#$CC#$C5#$CE#$CF'',
    (C.LastDone = 2) and (C.LastPurged = 1) and
    (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/old1')) and Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/old2'));
  Check(#$CB#$CF#$D0#$A6#$D1' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', Fs.Exists('/'#$EB#$D5#$C4#$C9'/a') and Fs.Exists('/'#$EB#$D5#$C4#$C9'/b'));

  { Режим "лише вручну": браку╓ м╕сця - в╕дмова, см╕тник не ч╕па╓мо. }
  C.TrashMode := Ord(tpKeep);
  Fs.Space := 10;
  C.GoTo_(0, '/'#$E4#$CF#$CB'');
  C.Active := 0;
  C.Panel[0].Cursor := 3;                { c.: його ще нема в "Куди" }
  C.ToggleMark(0);
  C.RequestCopy;
  C.Confirm;
  Check(#$CC#$C9#$DB#$C5' '#$D7#$D2#$D5#$DE#$CE#$D5': '#$CD#$A6#$D3#$C3#$D1' '#$CE#$C5#$CD#$C1' - '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF', '#$D3#$CD#$A6#$D4#$CE#$C9#$CB' '#$C3#$A6#$CC#$C9#$CA'',
    (C.LastDone = 0) and Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/old2') and (C.LastPurged = 0));
  C.Free;
  Fs.Free;
end;

begin
  WriteLn('== '#$F3#$CD#$A6#$D4#$CE#$C9#$CB' ==');
  TestPlan;
  TestFsLevel;
  TestCommander;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failures);
  if Failures <> 0 then Halt(1);
end.
