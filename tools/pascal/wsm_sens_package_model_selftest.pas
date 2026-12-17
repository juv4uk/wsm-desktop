{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  FPC reference model for wsm/sens/paketnyi-menedzher.lisp.

  This is an independent algorithm/reference-model test. It checks the
  documented list, dependency, ordering, cycle, plan and version algorithms.
  It does NOT parse, compile, execute, or prove the semantics of SENS Lisp.
  In particular, version ordering is intentionally not implemented by the
  current SENS model until its ordering primitive is ratified.
}
program wsm_sens_package_model_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils;

type
  TStringArray = array of string;
  TIntArray = array of LongInt;

  TPackage = record
    Name: string;
    Version: TIntArray;
    Dependencies: TStringArray;
  end;
  TPackageArray = array of TPackage;

  TInstalledVersion = record
    Name: string;
    Version: TIntArray;
  end;
  TInstalledVersions = array of TInstalledVersion;

var
  Failures: LongInt;
  Catalog, CyclicCatalog: TPackageArray;
  PackageValue: TPackage;
  Order, Values, InstalledNames, Plan: TStringArray;
  InstalledVersions: TInstalledVersions;

procedure Check(const Condition: Boolean; const Description: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Description);
  end;
end;

function StringList(const Values: array of string): TStringArray;
var
  I: SizeInt;
begin
  SetLength(Result, Length(Values));
  for I := 0 to High(Values) do
    Result[I] := Values[I];
end;

function IntegerList(const Values: array of LongInt): TIntArray;
var
  I: SizeInt;
begin
  SetLength(Result, Length(Values));
  for I := 0 to High(Values) do
    Result[I] := Values[I];
end;

function MakePackage(const AName: string; const AVersion: TIntArray;
  const ADependencies: TStringArray): TPackage;
begin
  Result.Name := AName;
  Result.Version := Copy(AVersion, 0, Length(AVersion));
  Result.Dependencies := Copy(ADependencies, 0, Length(ADependencies));
end;

procedure AppendString(var Values: TStringArray; const Value: string);
var
  N: SizeInt;
begin
  N := Length(Values);
  SetLength(Values, N + 1);
  Values[N] := Value;
end;

function ContainsName(const Values: TStringArray; const Name: string): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Values) do
    if Values[I] = Name then
      Exit(True);
  Result := False;
end;

function IndexOfName(const Values: TStringArray; const Name: string): LongInt;
var
  I: SizeInt;
begin
  for I := 0 to High(Values) do
    if Values[I] = Name then
      Exit(I);
  Result := -1;
end;

function SameStringList(const A, B: TStringArray): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Length(A) <> Length(B) then
    Exit;
  for I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit;
  Result := True;
end;

function FindPackage(const Catalog: TPackageArray; const Name: string): LongInt;
var
  I: SizeInt;
begin
  for I := 0 to High(Catalog) do
    if Catalog[I].Name = Name then
      Exit(I);
  Result := -1;
end;

procedure VisitPackage(const Catalog: TPackageArray; const Name: string;
  var Visited, Output: TStringArray);
var
  Index, I: SizeInt;
begin
  if ContainsName(Visited, Name) then
    Exit;

  AppendString(Visited, Name);
  Index := FindPackage(Catalog, Name);
  if Index >= 0 then
    for I := 0 to High(Catalog[Index].Dependencies) do
      VisitPackage(Catalog, Catalog[Index].Dependencies[I], Visited, Output);

  { Post-order: dependencies enter Output before the package itself. }
  AppendString(Output, Name);
end;

function InstallationOrder(const Catalog: TPackageArray;
  const Name: string): TStringArray;
var
  Visited: TStringArray;
begin
  Result := nil;
  if FindPackage(Catalog, Name) < 0 then
    Exit;
  Visited := nil;
  VisitPackage(Catalog, Name, Visited, Result);
end;

function DeepDependencies(const Catalog: TPackageArray;
  const Name: string): TStringArray;
var
  Order: TStringArray;
  I: SizeInt;
begin
  Result := nil;
  Order := InstallationOrder(Catalog, Name);
  for I := 0 to High(Order) do
    if Order[I] <> Name then
      AppendString(Result, Order[I]);
end;

procedure VisitCycle(const Catalog: TPackageArray; const Name: string;
  var Stack, Ready: TStringArray; var HasCycle: Boolean);
var
  Index, I: SizeInt;
begin
  if HasCycle then
    Exit;
  if ContainsName(Stack, Name) then
  begin
    HasCycle := True;
    Exit;
  end;
  if ContainsName(Ready, Name) then
    Exit;

  Index := FindPackage(Catalog, Name);
  if Index < 0 then
    Exit;

  AppendString(Stack, Name);
  for I := 0 to High(Catalog[Index].Dependencies) do
  begin
    VisitCycle(Catalog, Catalog[Index].Dependencies[I], Stack, Ready, HasCycle);
    if HasCycle then
      Break;
  end;
  SetLength(Stack, Length(Stack) - 1);

  if not HasCycle then
    AppendString(Ready, Name);
end;

function HasDependencyCycle(const Catalog: TPackageArray;
  const Name: string): Boolean;
var
  Stack, Ready: TStringArray;
begin
  Stack := nil;
  Ready := nil;
  Result := False;
  VisitCycle(Catalog, Name, Stack, Ready, Result);
end;

function PlanInstallation(const Catalog: TPackageArray;
  const Installed: TStringArray; const Name: string): TStringArray;
var
  Order: TStringArray;
  I: SizeInt;
begin
  Result := nil;
  Order := InstallationOrder(Catalog, Name);
  for I := 0 to High(Order) do
    if not ContainsName(Installed, Order[I]) then
      AppendString(Result, Order[I]);
end;

function CompareVersions(const A, B: TIntArray): LongInt;
var
  I, CommonLength: SizeInt;
begin
  CommonLength := Length(A);
  if Length(B) < CommonLength then
    CommonLength := Length(B);

  for I := 0 to CommonLength - 1 do
  begin
    if A[I] < B[I] then
      Exit(-1);
    if A[I] > B[I] then
      Exit(1);
  end;

  if Length(A) < Length(B) then
    Exit(-1);
  if Length(A) > Length(B) then
    Exit(1);
  Result := 0;
end;

function IsOlderVersion(const A, B: TIntArray): Boolean;
begin
  Result := CompareVersions(A, B) < 0;
end;

function FindInstalledVersion(const Installed: TInstalledVersions;
  const Name: string; out Version: TIntArray): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  Version := nil;
  for I := 0 to High(Installed) do
    if Installed[I].Name = Name then
    begin
      Version := Copy(Installed[I].Version, 0, Length(Installed[I].Version));
      Result := True;
    end;
end;

function PlanUpgrades(const Catalog: TPackageArray;
  const Installed: TInstalledVersions; const Name: string): TStringArray;
var
  Order: TStringArray;
  InstalledVersion: TIntArray;
  Index, I: SizeInt;
begin
  Result := nil;
  Order := InstallationOrder(Catalog, Name);
  for I := 0 to High(Order) do
  begin
    if not FindInstalledVersion(Installed, Order[I], InstalledVersion) then
      Continue;
    Index := FindPackage(Catalog, Order[I]);
    if Index < 0 then
      Continue;
    if IsOlderVersion(InstalledVersion, Catalog[Index].Version) then
      AppendString(Result, Order[I]);
  end;
end;

function FindOrphans(const Catalog: TPackageArray;
  const Installed: TStringArray; const Needed: string): TStringArray;
var
  Order: TStringArray;
  I: SizeInt;
begin
  Result := nil;
  Order := InstallationOrder(Catalog, Needed);
  for I := 0 to High(Installed) do
    if not ContainsName(Order, Installed[I]) then
      AppendString(Result, Installed[I]);
end;

begin
  Failures := 0;

  SetLength(Catalog, 4);
  Catalog[0] := MakePackage('застосунок', IntegerList([1, 0, 0]),
    StringList(['бібліотека', 'утиліти']));
  Catalog[1] := MakePackage('бібліотека', IntegerList([2, 1, 0]),
    StringList(['ядро']));
  Catalog[2] := MakePackage('утиліти', IntegerList([1, 3, 0]),
    StringList(['ядро']));
  Catalog[3] := MakePackage('ядро', IntegerList([5, 0, 0]), nil);

  SetLength(CyclicCatalog, 3);
  CyclicCatalog[0] := MakePackage('а', IntegerList([1, 0, 0]), StringList(['б']));
  CyclicCatalog[1] := MakePackage('б', IntegerList([1, 0, 0]), StringList(['в']));
  CyclicCatalog[2] := MakePackage('в', IntegerList([1, 0, 0]), StringList(['а']));

  { Accessors and lookup. }
  PackageValue := MakePackage('ядро', IntegerList([5, 0, 0]), nil);
  Check(PackageValue.Name = 'ядро', 'package name accessor');
  Check((Length(PackageValue.Version) = 3) and
    (PackageValue.Version[0] = 5), 'package version accessor');
  Check(Length(PackageValue.Dependencies) = 0, 'package dependencies accessor');
  Check(FindPackage(Catalog, 'ядро') = 3, 'find existing package');
  Check(FindPackage(Catalog, 'немає-такого') = -1, 'missing package lookup');

  { Dependency closure and deterministic post-order. }
  Values := DeepDependencies(Catalog, 'застосунок');
  Check((Length(Values) = 3) and ContainsName(Values, 'бібліотека') and
    ContainsName(Values, 'утиліти') and ContainsName(Values, 'ядро'),
    'transitive dependency closure');
  Values := DeepDependencies(Catalog, 'ядро');
  Check(Length(Values) = 0, 'leaf package has no dependencies');

  Order := InstallationOrder(Catalog, 'застосунок');
  Values := InstallationOrder(Catalog, 'застосунок');
  Check((Length(Order) = 4) and (Order[High(Order)] = 'застосунок') and
    (IndexOfName(Order, 'ядро') < IndexOfName(Order, 'бібліотека')) and
    (IndexOfName(Order, 'ядро') < IndexOfName(Order, 'утиліти')),
    'dependencies precede dependent package');
  Check(SameStringList(Order, Values), 'installation order is repeatable');
  Check((Order[0] = 'ядро') and (Order[1] = 'бібліотека') and
    (Order[2] = 'утиліти') and (Order[3] = 'застосунок'),
    'installation order is deterministic');
  Check(Length(Order) = 4, 'plan size includes root and dependencies');

  { Cycles are detected by a back-edge in the active recursion stack. }
  Check(HasDependencyCycle(CyclicCatalog, 'а'), 'cycle is detected');
  Values := DeepDependencies(CyclicCatalog, 'а');
  Check((Length(Values) = 2) and ContainsName(Values, 'б') and
    ContainsName(Values, 'в'), 'cycle traversal terminates without duplicates');
  Check(not HasDependencyCycle(Catalog, 'застосунок'),
    'acyclic catalog has no cycle');

  { Lexicographic version reference model; this is not SENS execution. }
  Check(CompareVersions(IntegerList([1, 2, 0]), IntegerList([1, 2, 0])) = 0,
    'equal versions');
  Check(CompareVersions(IntegerList([2, 0, 0]), IntegerList([1, 9, 9])) = 1,
    'newer major version');
  Check(CompareVersions(IntegerList([1, 2, 0]), IntegerList([1, 3, 0])) = -1,
    'older minor version');
  Check(CompareVersions(IntegerList([1, 2]), IntegerList([1, 2, 0])) = -1,
    'shorter equal prefix is older');
  Check(IsOlderVersion(IntegerList([1, 0, 0]), IntegerList([2, 0, 0])) and
    not IsOlderVersion(IntegerList([2, 0, 0]), IntegerList([1, 0, 0])),
    'older-version predicate');

  { Install and upgrade plans. }
  InstalledNames := StringList(['ядро']);
  Plan := PlanInstallation(Catalog, InstalledNames, 'застосунок');
  Check((Length(Plan) = 3) and ContainsName(Plan, 'бібліотека') and
    ContainsName(Plan, 'утиліти') and ContainsName(Plan, 'застосунок'),
    'install plan skips already installed package');

  InstalledNames := StringList(['ядро', 'бібліотека', 'утиліти', 'застосунок']);
  Plan := PlanInstallation(Catalog, InstalledNames, 'застосунок');
  Check(Length(Plan) = 0, 'install plan is empty when everything is installed');

  SetLength(InstalledVersions, 2);
  InstalledVersions[0].Name := 'ядро';
  InstalledVersions[0].Version := IntegerList([4, 0, 0]);
  InstalledVersions[1].Name := 'бібліотека';
  InstalledVersions[1].Version := IntegerList([2, 1, 0]);
  Plan := PlanUpgrades(Catalog, InstalledVersions, 'застосунок');
  Check((Length(Plan) = 1) and (Plan[0] = 'ядро'),
    'upgrade plan finds older installed version');

  InstalledVersions[0].Version := IntegerList([5, 0, 0]);
  Plan := PlanUpgrades(Catalog, InstalledVersions, 'застосунок');
  Check(Length(Plan) = 0, 'upgrade plan is empty for current versions');

  InstalledNames := StringList(['ядро', 'бібліотека', 'утиліти',
    'застосунок', 'зайвий']);
  Plan := FindOrphans(Catalog, InstalledNames, 'застосунок');
  Check((Length(Plan) = 1) and (Plan[0] = 'зайвий'),
    'orphan detection preserves unrelated installed package');

  if Failures = 0 then
  begin
    WriteLn('SENS package reference model: PASS');
    Halt(0);
  end;

  WriteLn('SENS package reference model: ', Failures, ' failure(s)');
  Halt(1);
end.
