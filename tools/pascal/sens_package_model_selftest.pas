{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Reference self-test for the SENS package-model algorithms.

  This program checks the graph/planning algorithm independently in FPC.
  It does NOT parse or execute paketnyi-menedzher.lisp and therefore does
  NOT prove that the SENS source is syntactically valid or executable.

  Version comparison is intentionally excluded: the SENS source marks it
  NOT_VERIFIED until a confirmed ordering primitive exists. }

program sens_package_model_selftest;

{$mode objfpc}{$H+}{$codepage utf8}

type
  TStringArray = array of string;
  TIntegerArray = array of LongInt;
  TByteArray = array of Byte;

  TPackage = record
    Name: string;
    Version: TIntegerArray;
    Dependencies: TStringArray;
  end;

  TCatalog = array of TPackage;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function MakePackage(const Name: string; const Version: array of LongInt;
  const Dependencies: array of string): TPackage;
var
  I: LongInt;
begin
  Result.Name := Name;
  SetLength(Result.Version, Length(Version));
  for I := 0 to High(Version) do
    Result.Version[I] := Version[I];
  SetLength(Result.Dependencies, Length(Dependencies));
  for I := 0 to High(Dependencies) do
    Result.Dependencies[I] := Dependencies[I];
end;

procedure AddPackage(var Catalog: TCatalog; const Name: string;
  const Version: array of LongInt; const Dependencies: array of string);
var
  I: LongInt;
begin
  I := Length(Catalog);
  SetLength(Catalog, I + 1);
  Catalog[I] := MakePackage(Name, Version, Dependencies);
end;

function BuildCatalog: TCatalog;
begin
  Result := nil;
  AddPackage(Result, 'застосунок', [1, 0, 0], ['бібліотека', 'утиліти']);
  AddPackage(Result, 'бібліотека', [2, 1, 0], ['ядро']);
  AddPackage(Result, 'утиліти', [1, 3, 0], ['ядро']);
  AddPackage(Result, 'ядро', [5, 0, 0], []);
end;

function BuildCycleCatalog: TCatalog;
begin
  Result := nil;
  AddPackage(Result, 'а', [1, 0, 0], ['б']);
  AddPackage(Result, 'б', [1, 0, 0], ['в']);
  AddPackage(Result, 'в', [1, 0, 0], ['а']);
end;

function FindPackage(const Catalog: TCatalog; const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Catalog) do
    if Catalog[I].Name = Name then
      Exit(I);
  Result := -1;
end;

function ContainsName(const Names: TStringArray; const Name: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to High(Names) do
    if Names[I] = Name then
      Exit(True);
  Result := False;
end;

procedure AppendName(var Names: TStringArray; const Name: string);
var
  I: LongInt;
begin
  I := Length(Names);
  SetLength(Names, I + 1);
  Names[I] := Name;
end;

procedure VisitOrder(const Catalog: TCatalog; const Name: string;
  var Visited, Output: TStringArray);
var
  PackageIndex, I: LongInt;
begin
  if ContainsName(Visited, Name) then
    Exit;

  AppendName(Visited, Name);
  PackageIndex := FindPackage(Catalog, Name);
  if PackageIndex >= 0 then
    for I := 0 to High(Catalog[PackageIndex].Dependencies) do
      VisitOrder(Catalog, Catalog[PackageIndex].Dependencies[I], Visited, Output);

  { Post-order: dependencies are appended before the dependent package. }
  AppendName(Output, Name);
end;

function InstallOrder(const Catalog: TCatalog; const Root: string): TStringArray;
var
  Visited, Output: TStringArray;
begin
  Result := nil;
  if FindPackage(Catalog, Root) < 0 then
    Exit;
  Visited := nil;
  Output := nil;
  VisitOrder(Catalog, Root, Visited, Output);
  Result := Output;
end;

function DependencyClosure(const Catalog: TCatalog; const Root: string): TStringArray;
var
  Order: TStringArray;
  I: LongInt;
begin
  Result := nil;
  Order := InstallOrder(Catalog, Root);
  for I := 0 to High(Order) do
    if Order[I] <> Root then
      AppendName(Result, Order[I]);
end;

function VisitCycle(const Catalog: TCatalog; PackageIndex: LongInt;
  var State: TByteArray): Boolean;
var
  I, DependencyIndex: LongInt;
begin
  { 0 = unseen, 1 = active recursion stack, 2 = fully visited. }
  if State[PackageIndex] = 1 then
    Exit(True);
  if State[PackageIndex] = 2 then
    Exit(False);

  State[PackageIndex] := 1;
  for I := 0 to High(Catalog[PackageIndex].Dependencies) do
  begin
    DependencyIndex := FindPackage(Catalog, Catalog[PackageIndex].Dependencies[I]);
    if (DependencyIndex >= 0) and VisitCycle(Catalog, DependencyIndex, State) then
      Exit(True);
  end;
  State[PackageIndex] := 2;
  Result := False;
end;

function HasCycle(const Catalog: TCatalog; const Root: string): Boolean;
var
  State: TByteArray;
  RootIndex: LongInt;
begin
  RootIndex := FindPackage(Catalog, Root);
  if RootIndex < 0 then
    Exit(False);
  SetLength(State, Length(Catalog));
  Result := VisitCycle(Catalog, RootIndex, State);
end;

function InstallPlan(const Catalog: TCatalog; const Installed: TStringArray;
  const Root: string): TStringArray;
var
  Order: TStringArray;
  I: LongInt;
begin
  Result := nil;
  Order := InstallOrder(Catalog, Root);
  for I := 0 to High(Order) do
    if not ContainsName(Installed, Order[I]) then
      AppendName(Result, Order[I]);
end;

function OrphanCandidates(const Catalog: TCatalog; const Installed: TStringArray;
  const NeededRoot: string): TStringArray;
var
  Needed: TStringArray;
  I: LongInt;
begin
  Result := nil;
  Needed := InstallOrder(Catalog, NeededRoot);
  for I := 0 to High(Installed) do
    if not ContainsName(Needed, Installed[I]) then
      AppendName(Result, Installed[I]);
end;

function SameNames(const Actual: TStringArray; const Expected: array of string): Boolean;
var
  I: LongInt;
begin
  if Length(Actual) <> Length(Expected) then
    Exit(False);
  for I := 0 to High(Expected) do
    if Actual[I] <> Expected[I] then
      Exit(False);
  Result := True;
end;

function HasDuplicates(const Names: TStringArray): Boolean;
var
  I, J: LongInt;
begin
  for I := 0 to High(Names) do
    for J := I + 1 to High(Names) do
      if Names[I] = Names[J] then
        Exit(True);
  Result := False;
end;

procedure RunSelfTest;
var
  Catalog, CycleCatalog: TCatalog;
  Order, Closure, Plan, Orphans, AllInstalled: TStringArray;
  AppIndex, CoreIndex: LongInt;
begin
  Catalog := BuildCatalog;
  CycleCatalog := BuildCycleCatalog;

  AppIndex := FindPackage(Catalog, 'застосунок');
  CoreIndex := FindPackage(Catalog, 'ядро');
  Check('package constructor and accessors',
    (AppIndex >= 0) and
    (Catalog[AppIndex].Name = 'застосунок') and
    (Length(Catalog[AppIndex].Version) = 3) and
    (Catalog[AppIndex].Version[0] = 1) and
    (Length(Catalog[AppIndex].Dependencies) = 2) and
    (Catalog[AppIndex].Dependencies[0] = 'бібліотека'));

  Check('find existing package', CoreIndex >= 0);
  Check('missing package is reported as absent',
    FindPackage(Catalog, 'немає-такого') = -1);

  Closure := DependencyClosure(Catalog, 'застосунок');
  Check('transitive closure contains each dependency once',
    (Length(Closure) = 3) and
    ContainsName(Closure, 'ядро') and
    ContainsName(Closure, 'бібліотека') and
    ContainsName(Closure, 'утиліти') and
    not ContainsName(Closure, 'застосунок'));

  Check('leaf package has no dependencies',
    Length(DependencyClosure(Catalog, 'ядро')) = 0);

  Order := InstallOrder(Catalog, 'застосунок');
  Check('post-order install sequence is dependency-first',
    SameNames(Order, ['ядро', 'бібліотека', 'утиліти', 'застосунок']));
  Check('shared dependency is not duplicated', not HasDuplicates(Order));
  Check('root package is last', (Length(Order) = 4) and (Order[3] = 'застосунок'));
  Check('plan size counts root and dependencies', Length(Order) = 4);
  Check('unknown root produces an empty order',
    Length(InstallOrder(Catalog, 'немає-такого')) = 0);

  Check('acyclic catalog has no cycle', not HasCycle(Catalog, 'застосунок'));
  Check('back-edge is detected as a cycle', HasCycle(CycleCatalog, 'а'));
  Check('cyclic traversal terminates and visits each package once',
    SameNames(InstallOrder(CycleCatalog, 'а'), ['в', 'б', 'а']));

  Closure := DependencyClosure(CycleCatalog, 'а');
  Check('cyclic closure excludes its root', SameNames(Closure, ['в', 'б']));

  Plan := InstallPlan(Catalog, ['ядро'], 'застосунок');
  Check('install plan skips already installed packages',
    SameNames(Plan, ['бібліотека', 'утиліти', 'застосунок']));

  AllInstalled := nil;
  AppendName(AllInstalled, 'ядро');
  AppendName(AllInstalled, 'бібліотека');
  AppendName(AllInstalled, 'утиліти');
  AppendName(AllInstalled, 'застосунок');
  Plan := InstallPlan(Catalog, AllInstalled, 'застосунок');
  Check('install plan is empty when all packages are present',
    Length(Plan) = 0);

  AppendName(AllInstalled, 'зайвий');
  Orphans := OrphanCandidates(Catalog, AllInstalled, 'застосунок');
  Check('orphan scan finds packages outside the needed closure',
    SameNames(Orphans, ['зайвий']));
end;

begin
  WriteLn('SENS package model reference self-test (not a SENS runtime test)');
  RunSelfTest;
  WriteLn;
  WriteLn('Checks: ', Checks, ', failures: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('SENS_PACKAGE_MODEL_REFERENCE=PASS');
  Halt(0);
end.
