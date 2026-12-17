{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_sens_package_model_selftest;

{$mode objfpc}{$H+}

uses
  wsm_sens_package_model;

var
  TestsRun: LongInt = 0;
  Failures: LongInt = 0;

function Texts(const Values: array of TModelText): TModelTextArray;
var
  I: SizeInt;
begin
  SetLength(Result, Length(Values));
  for I := 0 to High(Values) do
    Result[I] := Values[I];
end;

function Integers(const Values: array of LongInt): TModelIntegerArray;
var
  I: SizeInt;
begin
  SetLength(Result, Length(Values));
  for I := 0 to High(Values) do
    Result[I] := Values[I];
end;

procedure Check(Condition: Boolean; const TestName: TModelText);
begin
  Inc(TestsRun);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', TestName);
  end;
end;

function IndexOf(const Values: TModelTextArray; const Name: TModelText): SizeInt;
var
  I: SizeInt;
begin
  for I := 0 to High(Values) do
    if Values[I] = Name then
      Exit(I);
  Result := -1;
end;

function HasNoDuplicates(const Values: TModelTextArray): Boolean;
var
  I, J: SizeInt;
begin
  for I := 0 to High(Values) do
    for J := I + 1 to High(Values) do
      if Values[I] = Values[J] then
        Exit(False);
  Result := True;
end;

function EndsWith(const Values: TModelTextArray; const Name: TModelText): Boolean;
begin
  if Length(Values) = 0 then
    Exit(False);
  Result := Values[High(Values)] = Name;
end;

function ComesBefore(const Values: TModelTextArray;
  const EarlierName, LaterName: TModelText): Boolean;
var
  EarlierIndex, LaterIndex: SizeInt;
begin
  EarlierIndex := IndexOf(Values, EarlierName);
  LaterIndex := IndexOf(Values, LaterName);
  Result := (EarlierIndex >= 0) and (LaterIndex >= 0) and
    (EarlierIndex < LaterIndex);
end;

procedure BuildFixtures(out Catalogue, Cyclic: TModelPackageArray);
begin
  SetLength(Catalogue, 4);
  Catalogue[0] := CreatePackage('застосунок', Integers([1, 0, 0]),
    Texts(['бібліотека', 'утиліти']));
  Catalogue[1] := CreatePackage('бібліотека', Integers([2, 1, 0]),
    Texts(['ядро']));
  Catalogue[2] := CreatePackage('утиліти', Integers([1, 3, 0]),
    Texts(['ядро']));
  Catalogue[3] := CreatePackage('ядро', Integers([5, 0, 0]), Texts([]));

  SetLength(Cyclic, 3);
  Cyclic[0] := CreatePackage('а', Integers([1, 0, 0]), Texts(['б']));
  Cyclic[1] := CreatePackage('б', Integers([1, 0, 0]), Texts(['в']));
  Cyclic[2] := CreatePackage('в', Integers([1, 0, 0]), Texts(['а']));
end;

procedure RunSelfTest;
var
  Catalogue, Cyclic: TModelPackageArray;
  PackageValue: TModelPackage;
  Dependencies, Order, Plan, OrphanList: TModelTextArray;
  InstalledNames: TModelTextArray;
  InstalledVersions: TInstalledPackageVersionArray;
begin
  BuildFixtures(Catalogue, Cyclic);

  PackageValue := CreatePackage('ядро', Integers([5, 0, 0]), Texts([]));
  Check((PackageName(PackageValue) = 'ядро') and
    (Length(PackageDependencies(PackageValue)) = 0),
    'package accessors');

  Check(FindPackage(Catalogue, 'ядро', PackageValue) and
    (PackageName(PackageValue) = 'ядро'),
    'find existing package');

  Check(not FindPackage(Catalogue, 'немає-такого', PackageValue),
    'missing package returns false');

  Dependencies := DeepDependencies(Catalogue, 'застосунок');
  Check((Length(Dependencies) = 3) and
    ContainsName(Dependencies, 'бібліотека') and
    ContainsName(Dependencies, 'утиліти') and
    ContainsName(Dependencies, 'ядро'),
    'transitive dependency closure');

  Dependencies := DeepDependencies(Catalogue, 'ядро');
  Check(Length(Dependencies) = 0, 'leaf has no dependencies');

  Order := InstallOrder(Catalogue, 'застосунок');
  Check(EndsWith(Order, 'застосунок') and
    ComesBefore(Order, 'ядро', 'бібліотека') and
    ComesBefore(Order, 'ядро', 'утиліти'),
    'dependencies precede dependants');

  Check((Length(Order) = 4) and HasNoDuplicates(Order),
    'install order has no duplicates');

  Check(PlanSize(Catalogue, 'застосунок') = 4, 'plan size');

  Check(HasDependencyCycle(Cyclic, 'а'), 'cycle is detected');

  Dependencies := DeepDependencies(Cyclic, 'а');
  Check((Length(Dependencies) = 2) and ContainsName(Dependencies, 'б') and
    ContainsName(Dependencies, 'в'),
    'cyclic traversal terminates without duplicating the root');

  Check(not HasDependencyCycle(Catalogue, 'застосунок'),
    'acyclic catalogue has no cycle');

  Check(CompareVersions(Integers([1, 2, 0]), Integers([1, 2, 0])) = 0,
    'equal versions');

  Check(CompareVersions(Integers([2, 0, 0]), Integers([1, 9, 9])) = 1,
    'newer major version');

  Check(CompareVersions(Integers([1, 2, 0]), Integers([1, 3, 0])) = -1,
    'older minor version');

  Check(CompareVersions(Integers([1, 2]), Integers([1, 2, 0])) = -1,
    'shorter equal-prefix version is older');

  Check(IsOlderVersion(Integers([1, 0, 0]), Integers([2, 0, 0])) and
    not IsOlderVersion(Integers([2, 0, 0]), Integers([1, 0, 0])),
    'older-version predicate');

  Plan := MakeInstallPlan(Catalogue, Texts(['ядро']), 'застосунок');
  Check((Length(Plan) = 3) and ContainsName(Plan, 'бібліотека') and
    ContainsName(Plan, 'утиліти') and ContainsName(Plan, 'застосунок'),
    'install plan skips installed packages');

  InstalledNames := Texts(['ядро', 'бібліотека', 'утиліти', 'застосунок']);
  Plan := MakeInstallPlan(Catalogue, InstalledNames, 'застосунок');
  Check(Length(Plan) = 0, 'install plan is empty when all packages exist');

  SetLength(InstalledVersions, 2);
  InstalledVersions[0].Name := 'ядро';
  InstalledVersions[0].Version := Integers([4, 0, 0]);
  InstalledVersions[1].Name := 'бібліотека';
  InstalledVersions[1].Version := Integers([2, 1, 0]);
  Plan := MakeUpgradePlan(Catalogue, InstalledVersions, 'застосунок');
  Check((Length(Plan) = 1) and ContainsName(Plan, 'ядро'),
    'upgrade plan contains only older installed version');

  SetLength(InstalledVersions, 1);
  InstalledVersions[0].Name := 'ядро';
  InstalledVersions[0].Version := Integers([5, 0, 0]);
  Plan := MakeUpgradePlan(Catalogue, InstalledVersions, 'застосунок');
  Check(Length(Plan) = 0, 'current version does not need upgrade');

  InstalledNames := Texts(['ядро', 'бібліотека', 'утиліти', 'застосунок', 'зайвий']);
  OrphanList := FindOrphans(Catalogue, InstalledNames, 'застосунок');
  Check((Length(OrphanList) = 1) and ContainsName(OrphanList, 'зайвий'),
    'orphan packages are identified');

  WriteLn('FPC package-model reference: ', TestsRun, ' checks, ',
    Failures, ' failures');
  if Failures <> 0 then
    Halt(1);
end;

begin
  if ParamCount <> 1 then
  begin
    WriteLn('usage: wsm_sens_package_model_selftest --selftest');
    Halt(2);
  end;
  if ParamStr(1) <> '--selftest' then
  begin
    WriteLn('usage: wsm_sens_package_model_selftest --selftest');
    Halt(2);
  end;
  RunSelfTest;
end.
