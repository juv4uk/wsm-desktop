{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Незалежна еталонна модель алгоритмів пакетного планування SENS.

  Цей модуль переносить алгоритмічні перевірки з Python у FPC 3.3.1.
  Він перевіряє структури пакетів, обходи графа, версії й плани.
  Він НЕ читає та НЕ виконує .lisp і НЕ доводить семантику SENS runtime. }

unit wsm_sens_package_model;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


interface

function RunSelfTest: LongInt;

implementation

type
  TStringArray = array of string;
  TIntArray = array of LongInt;

  TPackage = record
    Name: string;
    Version: TIntArray;
    Dependencies: TStringArray;
  end;

  TPackageArray = array of TPackage;

  TInstalledPackage = record
    Name: string;
    Version: TIntArray;
  end;

  TInstalledPackages = array of TInstalledPackage;

function MakePackage(const AName: string; const AVersion: array of LongInt;
  const ADependencies: array of string): TPackage;
var
  I: LongInt;
begin
  MakePackage.Name := AName;
  SetLength(MakePackage.Version, Length(AVersion));
  for I := 0 to High(AVersion) do
    MakePackage.Version[I] := AVersion[I];
  SetLength(MakePackage.Dependencies, Length(ADependencies));
  for I := 0 to High(ADependencies) do
    MakePackage.Dependencies[I] := ADependencies[I];
end;

function MakeInstalled(const AName: string;
  const AVersion: array of LongInt): TInstalledPackage;
var
  I: LongInt;
begin
  MakeInstalled.Name := AName;
  SetLength(MakeInstalled.Version, Length(AVersion));
  for I := 0 to High(AVersion) do
    MakeInstalled.Version[I] := AVersion[I];
end;

procedure AppendString(var Items: TStringArray; const Value: string);
var
  N: LongInt;
begin
  N := Length(Items);
  SetLength(Items, N + 1);
  Items[N] := Value;
end;

procedure RemoveLast(var Items: TStringArray);
begin
  if Length(Items) > 0 then
    SetLength(Items, Length(Items) - 1);
end;

function ContainsString(const Items: TStringArray;
  const Value: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to High(Items) do
    if Items[I] = Value then
      begin ContainsString := True; Exit; end;
  ContainsString := False;
end;

function PositionOf(const Items: TStringArray; const Value: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Items) do
    if Items[I] = Value then
      begin PositionOf := I; Exit; end;
  PositionOf := -1;
end;

function HasDuplicates(const Items: TStringArray): Boolean;
var
  I, J: LongInt;
begin
  for I := 0 to High(Items) do
    for J := I + 1 to High(Items) do
      if Items[I] = Items[J] then
        begin HasDuplicates := True; Exit; end;
  HasDuplicates := False;
end;

function FindPackage(const Catalog: TPackageArray;
  const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Catalog) do
    if Catalog[I].Name = Name then
      begin FindPackage := I; Exit; end;
  FindPackage := -1;
end;

procedure Visit(const Catalog: TPackageArray; const Name: string;
  var Visited, Output: TStringArray);
var
  PackageIndex, I: LongInt;
begin
  if ContainsString(Visited, Name) then
    Exit;

  AppendString(Visited, Name);
  PackageIndex := FindPackage(Catalog, Name);
  if PackageIndex >= 0 then
    for I := 0 to High(Catalog[PackageIndex].Dependencies) do
      Visit(Catalog, Catalog[PackageIndex].Dependencies[I], Visited, Output);

  AppendString(Output, Name);
end;

function InstallOrder(const Catalog: TPackageArray;
  const Name: string): TStringArray;
var
  Visited: TStringArray;
begin
  InstallOrder := nil;
  if FindPackage(Catalog, Name) < 0 then
    Exit;
  Visited := nil;
  Visit(Catalog, Name, Visited, InstallOrder);
end;

function TransitiveDependencies(const Catalog: TPackageArray;
  const Name: string): TStringArray;
var
  FullOrder: TStringArray;
  I: LongInt;
begin
  TransitiveDependencies := nil;
  FullOrder := InstallOrder(Catalog, Name);
  for I := 0 to High(FullOrder) do
    if FullOrder[I] <> Name then
      AppendString(TransitiveDependencies, FullOrder[I]);
end;

function HasCycleVisit(const Catalog: TPackageArray; const Name: string;
  var Stack, Done: TStringArray): Boolean;
var
  PackageIndex, I: LongInt;
begin
  if ContainsString(Stack, Name) then
    begin HasCycleVisit := True; Exit; end;
  if ContainsString(Done, Name) then
    begin HasCycleVisit := False; Exit; end;

  PackageIndex := FindPackage(Catalog, Name);
  if PackageIndex < 0 then
    begin HasCycleVisit := False; Exit; end;

  AppendString(Stack, Name);
  for I := 0 to High(Catalog[PackageIndex].Dependencies) do
    if HasCycleVisit(Catalog, Catalog[PackageIndex].Dependencies[I],
      Stack, Done) then
    begin
      RemoveLast(Stack);
      HasCycleVisit := True; Exit;
    end;

  RemoveLast(Stack);
  AppendString(Done, Name);
  HasCycleVisit := False;
end;

function HasCycle(const Catalog: TPackageArray; const Name: string): Boolean;
var
  Stack, Done: TStringArray;
begin
  Stack := nil;
  Done := nil;
  HasCycle := HasCycleVisit(Catalog, Name, Stack, Done);
end;

function CompareVersions(const A, B: array of LongInt): LongInt;
var
  I, CommonLength: LongInt;
begin
  if Length(A) < Length(B) then
    CommonLength := Length(A)
  else
    CommonLength := Length(B);

  for I := 0 to CommonLength - 1 do
  begin
    if A[I] < B[I] then
      begin CompareVersions := -1; Exit; end;
    if A[I] > B[I] then
      begin CompareVersions := 1; Exit; end;
  end;

  if Length(A) < Length(B) then
    begin CompareVersions := -1; Exit; end;
  if Length(A) > Length(B) then
    begin CompareVersions := 1; Exit; end;
  CompareVersions := 0;
end;

function VersionIsOlder(const A, B: array of LongInt): Boolean;
begin
  VersionIsOlder := CompareVersions(A, B) < 0;
end;

function PlanInstall(const Catalog: TPackageArray;
  const Installed: TStringArray; const Name: string): TStringArray;
var
  FullOrder: TStringArray;
  I: LongInt;
begin
  PlanInstall := nil;
  FullOrder := InstallOrder(Catalog, Name);
  for I := 0 to High(FullOrder) do
    if not ContainsString(Installed, FullOrder[I]) then
      AppendString(PlanInstall, FullOrder[I]);
end;

function FindInstalled(const Installed: TInstalledPackages;
  const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Installed) do
    if Installed[I].Name = Name then
      begin FindInstalled := I; Exit; end;
  FindInstalled := -1;
end;

function UpgradePlan(const Catalog: TPackageArray;
  const Installed: TInstalledPackages; const Name: string): TStringArray;
var
  FullOrder: TStringArray;
  PackageIndex, InstalledIndex, I: LongInt;
begin
  UpgradePlan := nil;
  FullOrder := InstallOrder(Catalog, Name);
  for I := 0 to High(FullOrder) do
  begin
    PackageIndex := FindPackage(Catalog, FullOrder[I]);
    InstalledIndex := FindInstalled(Installed, FullOrder[I]);
    if (PackageIndex >= 0) and (InstalledIndex >= 0) and
       VersionIsOlder(Installed[InstalledIndex].Version,
         Catalog[PackageIndex].Version) then
      AppendString(UpgradePlan, FullOrder[I]);
  end;
end;

function OrphanPackages(const Catalog: TPackageArray;
  const Installed: TStringArray; const Needed: string): TStringArray;
var
  RequiredOrder: TStringArray;
  I: LongInt;
begin
  OrphanPackages := nil;
  RequiredOrder := InstallOrder(Catalog, Needed);
  for I := 0 to High(Installed) do
    if not ContainsString(RequiredOrder, Installed[I]) then
      AppendString(OrphanPackages, Installed[I]);
end;

function RunSelfTest: LongInt;
var
  Checks, Failures: LongInt;
  Catalog, CyclicCatalog: TPackageArray;
  InstalledNames, FullOrder, Closure, Plan, Upgrades, Orphans: TStringArray;
  InstalledVersions: TInstalledPackages;

  procedure Check(const LabelText: string; Condition: Boolean);
  begin
    Inc(Checks);
    if Condition then
      WriteLn('  PASS  ', LabelText)
    else
    begin
      WriteLn('  FAIL  ', LabelText);
      Inc(Failures);
    end;
  end;

begin
  Checks := 0;
  Failures := 0;

  SetLength(Catalog, 4);
  Catalog[0] := MakePackage('app', [1, 0, 0], ['library', 'tools']);
  Catalog[1] := MakePackage('library', [2, 1, 0], ['core']);
  Catalog[2] := MakePackage('tools', [1, 3, 0], ['core']);
  Catalog[3] := MakePackage('core', [5, 0, 0], []);

  SetLength(CyclicCatalog, 3);
  CyclicCatalog[0] := MakePackage('a', [1, 0, 0], ['b']);
  CyclicCatalog[1] := MakePackage('b', [1, 0, 0], ['c']);
  CyclicCatalog[2] := MakePackage('c', [1, 0, 0], ['a']);

  Check('package name accessor', Catalog[3].Name = 'core');
  Check('dependency accessor', (Length(Catalog[1].Dependencies) = 1) and
    (Catalog[1].Dependencies[0] = 'core'));
  Check('find existing package', FindPackage(Catalog, 'core') = 3);
  Check('missing package is not found', FindPackage(Catalog, 'absent') = -1);

  Closure := TransitiveDependencies(Catalog, 'app');
  Check('transitive closure contains every dependency',
    (Length(Closure) = 3) and ContainsString(Closure, 'core') and
    ContainsString(Closure, 'library') and ContainsString(Closure, 'tools'));
  Closure := TransitiveDependencies(Catalog, 'core');
  Check('leaf has no dependencies', Length(Closure) = 0);

  FullOrder := InstallOrder(Catalog, 'app');
  Check('dependencies precede their dependants',
    (Length(FullOrder) = 4) and
    (PositionOf(FullOrder, 'core') < PositionOf(FullOrder, 'library')) and
    (PositionOf(FullOrder, 'core') < PositionOf(FullOrder, 'tools')) and
    (FullOrder[High(FullOrder)] = 'app'));
  Check('install order has no duplicates', not HasDuplicates(FullOrder));
  Check('install plan size', Length(FullOrder) = 4);

  Check('cycle is detected', HasCycle(CyclicCatalog, 'a'));
  Closure := TransitiveDependencies(CyclicCatalog, 'a');
  Check('cyclic traversal terminates with unique descendants',
    (Length(Closure) = 2) and ContainsString(Closure, 'b') and
    ContainsString(Closure, 'c'));
  Check('acyclic catalog is not reported as cyclic', not HasCycle(Catalog, 'app'));

  Check('equal versions compare as equal',
    CompareVersions([1, 2, 0], [1, 2, 0]) = 0);
  Check('newer major version compares greater',
    CompareVersions([2, 0, 0], [1, 9, 9]) = 1);
  Check('older minor version compares lower',
    CompareVersions([1, 2, 0], [1, 3, 0]) = -1);
  Check('shorter equal prefix compares lower',
    CompareVersions([1, 2], [1, 2, 0]) = -1);
  Check('older predicate is directional',
    VersionIsOlder([1, 0, 0], [2, 0, 0]) and
    not VersionIsOlder([2, 0, 0], [1, 0, 0]));

  SetLength(InstalledNames, 1);
  InstalledNames[0] := 'core';
  Plan := PlanInstall(Catalog, InstalledNames, 'app');
  Check('install plan skips already installed packages',
    (Length(Plan) = 3) and not ContainsString(Plan, 'core') and
    ContainsString(Plan, 'app') and ContainsString(Plan, 'library') and
    ContainsString(Plan, 'tools'));

  SetLength(InstalledNames, 4);
  InstalledNames[0] := 'core';
  InstalledNames[1] := 'library';
  InstalledNames[2] := 'tools';
  InstalledNames[3] := 'app';
  Plan := PlanInstall(Catalog, InstalledNames, 'app');
  Check('install plan is empty when all packages exist', Length(Plan) = 0);

  SetLength(InstalledVersions, 2);
  InstalledVersions[0] := MakeInstalled('core', [4, 0, 0]);
  InstalledVersions[1] := MakeInstalled('library', [2, 1, 0]);
  Upgrades := UpgradePlan(Catalog, InstalledVersions, 'app');
  Check('upgrade plan finds older installed version',
    (Length(Upgrades) = 1) and (Upgrades[0] = 'core'));

  SetLength(InstalledVersions, 1);
  InstalledVersions[0] := MakeInstalled('core', [5, 0, 0]);
  Upgrades := UpgradePlan(Catalog, InstalledVersions, 'app');
  Check('upgrade plan ignores current version', Length(Upgrades) = 0);

  SetLength(InstalledNames, 5);
  InstalledNames[0] := 'core';
  InstalledNames[1] := 'library';
  InstalledNames[2] := 'tools';
  InstalledNames[3] := 'app';
  InstalledNames[4] := 'orphan';
  Orphans := OrphanPackages(Catalog, InstalledNames, 'app');
  Check('orphan detection preserves only unrelated installed package',
    (Length(Orphans) = 1) and (Orphans[0] = 'orphan'));

  WriteLn('SENS package-model reference: checks=', Checks,
    ', failures=', Failures);
  RunSelfTest := Failures;
end;

end.
