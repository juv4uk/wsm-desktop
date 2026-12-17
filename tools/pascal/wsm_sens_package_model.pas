{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
unit wsm_sens_package_model;

{$mode objfpc}{$H+}

interface

type
  TModelText = UTF8String;
  TModelTextArray = array of TModelText;
  TModelIntegerArray = array of LongInt;

  TModelPackage = record
    Name: TModelText;
    Version: TModelIntegerArray;
    Dependencies: TModelTextArray;
  end;
  TModelPackageArray = array of TModelPackage;

  TInstalledPackageVersion = record
    Name: TModelText;
    Version: TModelIntegerArray;
  end;
  TInstalledPackageVersionArray = array of TInstalledPackageVersion;

function CreatePackage(const Name: TModelText;
  const Version: TModelIntegerArray;
  const Dependencies: TModelTextArray): TModelPackage;
function PackageName(const PackageValue: TModelPackage): TModelText;
function PackageDependencies(const PackageValue: TModelPackage): TModelTextArray;
function ContainsName(const Values: TModelTextArray;
  const Name: TModelText): Boolean;
function FindPackage(const Catalogue: TModelPackageArray;
  const Name: TModelText; out PackageValue: TModelPackage): Boolean;
function InstallOrder(const Catalogue: TModelPackageArray;
  const RootName: TModelText): TModelTextArray;
function DeepDependencies(const Catalogue: TModelPackageArray;
  const RootName: TModelText): TModelTextArray;
function HasDependencyCycle(const Catalogue: TModelPackageArray;
  const RootName: TModelText): Boolean;
function PlanSize(const Catalogue: TModelPackageArray;
  const RootName: TModelText): SizeInt;
function CompareVersions(const LeftVersion, RightVersion: TModelIntegerArray): LongInt;
function IsOlderVersion(const LeftVersion, RightVersion: TModelIntegerArray): Boolean;
function MakeInstallPlan(const Catalogue: TModelPackageArray;
  const InstalledNames: TModelTextArray;
  const RootName: TModelText): TModelTextArray;
function MakeUpgradePlan(const Catalogue: TModelPackageArray;
  const InstalledVersions: TInstalledPackageVersionArray;
  const RootName: TModelText): TModelTextArray;
function FindOrphans(const Catalogue: TModelPackageArray;
  const InstalledNames: TModelTextArray;
  const RequiredRoot: TModelText): TModelTextArray;

implementation

procedure AppendName(var Values: TModelTextArray; const Name: TModelText);
var
  NewIndex: SizeInt;
begin
  NewIndex := Length(Values);
  SetLength(Values, NewIndex + 1);
  Values[NewIndex] := Name;
end;

procedure RemoveLastName(var Values: TModelTextArray);
begin
  if Length(Values) > 0 then
    SetLength(Values, Length(Values) - 1);
end;

function CopyTextArray(const Values: TModelTextArray): TModelTextArray;
begin
  Result := Copy(Values, 0, Length(Values));
end;

function CopyIntegerArray(const Values: TModelIntegerArray): TModelIntegerArray;
begin
  Result := Copy(Values, 0, Length(Values));
end;

function CreatePackage(const Name: TModelText;
  const Version: TModelIntegerArray;
  const Dependencies: TModelTextArray): TModelPackage;
begin
  Result.Name := Name;
  Result.Version := CopyIntegerArray(Version);
  Result.Dependencies := CopyTextArray(Dependencies);
end;

function PackageName(const PackageValue: TModelPackage): TModelText;
begin
  Result := PackageValue.Name;
end;

function PackageDependencies(const PackageValue: TModelPackage): TModelTextArray;
begin
  Result := CopyTextArray(PackageValue.Dependencies);
end;

function ContainsName(const Values: TModelTextArray;
  const Name: TModelText): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Values) do
    if Values[I] = Name then
      Exit(True);
  Result := False;
end;

function FindPackage(const Catalogue: TModelPackageArray;
  const Name: TModelText; out PackageValue: TModelPackage): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Catalogue) do
    if Catalogue[I].Name = Name then
    begin
      PackageValue := Catalogue[I];
      Exit(True);
    end;

  PackageValue.Name := '';
  SetLength(PackageValue.Version, 0);
  SetLength(PackageValue.Dependencies, 0);
  Result := False;
end;

procedure VisitOrder(const Catalogue: TModelPackageArray;
  const Name: TModelText; var Visited, Output: TModelTextArray);
var
  PackageValue: TModelPackage;
  I: SizeInt;
begin
  if ContainsName(Visited, Name) then
    Exit;

  AppendName(Visited, Name);
  if FindPackage(Catalogue, Name, PackageValue) then
    for I := 0 to High(PackageValue.Dependencies) do
      VisitOrder(Catalogue, PackageValue.Dependencies[I], Visited, Output);

  { Post-order: dependencies enter the output before their dependants. }
  AppendName(Output, Name);
end;

function InstallOrder(const Catalogue: TModelPackageArray;
  const RootName: TModelText): TModelTextArray;
var
  Root: TModelPackage;
  Visited: TModelTextArray;
begin
  Result := nil;
  if not FindPackage(Catalogue, RootName, Root) then
    Exit;

  Visited := nil;
  VisitOrder(Catalogue, RootName, Visited, Result);
end;

function DeepDependencies(const Catalogue: TModelPackageArray;
  const RootName: TModelText): TModelTextArray;
var
  FullOrder: TModelTextArray;
  I: SizeInt;
begin
  Result := nil;
  FullOrder := InstallOrder(Catalogue, RootName);
  for I := 0 to High(FullOrder) do
    if FullOrder[I] <> RootName then
      AppendName(Result, FullOrder[I]);
end;

function VisitCycle(const Catalogue: TModelPackageArray;
  const Name: TModelText; var Visiting, Complete: TModelTextArray): Boolean;
var
  PackageValue: TModelPackage;
  I: SizeInt;
begin
  if ContainsName(Visiting, Name) then
    Exit(True);
  if ContainsName(Complete, Name) then
    Exit(False);
  if not FindPackage(Catalogue, Name, PackageValue) then
    Exit(False);

  AppendName(Visiting, Name);
  for I := 0 to High(PackageValue.Dependencies) do
    if VisitCycle(Catalogue, PackageValue.Dependencies[I], Visiting, Complete) then
    begin
      RemoveLastName(Visiting);
      Exit(True);
    end;

  RemoveLastName(Visiting);
  AppendName(Complete, Name);
  Result := False;
end;

function HasDependencyCycle(const Catalogue: TModelPackageArray;
  const RootName: TModelText): Boolean;
var
  Visiting, Complete: TModelTextArray;
begin
  Visiting := nil;
  Complete := nil;
  Result := VisitCycle(Catalogue, RootName, Visiting, Complete);
end;

function PlanSize(const Catalogue: TModelPackageArray;
  const RootName: TModelText): SizeInt;
begin
  Result := Length(InstallOrder(Catalogue, RootName));
end;

function CompareVersions(const LeftVersion, RightVersion: TModelIntegerArray): LongInt;
var
  I, CommonLength: SizeInt;
begin
  CommonLength := Length(LeftVersion);
  if Length(RightVersion) < CommonLength then
    CommonLength := Length(RightVersion);

  for I := 0 to CommonLength - 1 do
  begin
    if LeftVersion[I] < RightVersion[I] then
      Exit(-1);
    if LeftVersion[I] > RightVersion[I] then
      Exit(1);
  end;

  if Length(LeftVersion) < Length(RightVersion) then
    Exit(-1);
  if Length(LeftVersion) > Length(RightVersion) then
    Exit(1);
  Result := 0;
end;

function IsOlderVersion(const LeftVersion, RightVersion: TModelIntegerArray): Boolean;
begin
  Result := CompareVersions(LeftVersion, RightVersion) < 0;
end;

function MakeInstallPlan(const Catalogue: TModelPackageArray;
  const InstalledNames: TModelTextArray;
  const RootName: TModelText): TModelTextArray;
var
  Order: TModelTextArray;
  I: SizeInt;
begin
  Result := nil;
  Order := InstallOrder(Catalogue, RootName);
  for I := 0 to High(Order) do
    if not ContainsName(InstalledNames, Order[I]) then
      AppendName(Result, Order[I]);
end;

function FindInstalledVersion(const InstalledVersions: TInstalledPackageVersionArray;
  const Name: TModelText; out Version: TModelIntegerArray): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  Version := nil;
  for I := 0 to High(InstalledVersions) do
    if InstalledVersions[I].Name = Name then
    begin
      Version := InstalledVersions[I].Version;
      Result := True;
    end;
end;

function MakeUpgradePlan(const Catalogue: TModelPackageArray;
  const InstalledVersions: TInstalledPackageVersionArray;
  const RootName: TModelText): TModelTextArray;
var
  Order: TModelTextArray;
  CurrentPackage: TModelPackage;
  InstalledVersion: TModelIntegerArray;
  I: SizeInt;
begin
  Result := nil;
  Order := InstallOrder(Catalogue, RootName);
  for I := 0 to High(Order) do
    if FindInstalledVersion(InstalledVersions, Order[I], InstalledVersion) and
      FindPackage(Catalogue, Order[I], CurrentPackage) and
      IsOlderVersion(InstalledVersion, CurrentPackage.Version) then
      AppendName(Result, Order[I]);
end;

function FindOrphans(const Catalogue: TModelPackageArray;
  const InstalledNames: TModelTextArray;
  const RequiredRoot: TModelText): TModelTextArray;
var
  RequiredOrder: TModelTextArray;
  I: SizeInt;
begin
  Result := nil;
  RequiredOrder := InstallOrder(Catalogue, RequiredRoot);
  for I := 0 to High(InstalledNames) do
    if not ContainsName(RequiredOrder, InstalledNames[I]) then
      AppendName(Result, InstalledNames[I]);
end;

end.
