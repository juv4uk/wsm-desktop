{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Регрес╕йний тест ╕нвентаря: лише каталоги з канон╕чним ID ╓ пакетами. }
program bazar_manager_list_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, bazar_manager;

var
  Root, ValidDir, InvalidDir, HiddenDir, ErrorText: string;
  Items: TBazarInstalledPackages;
  Truncated: Boolean;
  Passed: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
    raise Exception.Create('FAIL: ' + Name);
  Inc(Passed);
  WriteLn('PASS: ', Name);
end;

function MakeTempRoot: string;
var
  I: LongInt;
  Candidate: string;
begin
  for I := 0 to 99 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'bazar-manager-list-' + IntToStr(GetTickCount64) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create('cannot create Bazar inventory selftest directory');
end;

begin
  Passed := 0;
  Root := MakeTempRoot;
  ValidDir := IncludeTrailingPathDelimiter(Root) + 'demo-1.0-0123456';
  InvalidDir := IncludeTrailingPathDelimiter(Root) + 'notes';
  HiddenDir := IncludeTrailingPathDelimiter(Root) + '.staging-demo';
  try
    Check(CreateDir(ValidDir), 'create a canonical package directory');
    Check(CreateDir(InvalidDir), 'create an unrelated directory');
    Check(CreateDir(HiddenDir), 'create a hidden staging directory');
    Check(ValidInstallId('demo-1.0-0123456'),
      'fixture uses the canonical package ID grammar');
    Check(not ValidInstallId('notes'),
      'an arbitrary directory name is not a package ID');
    Check(BazarManagerList(Root, Items, Truncated, ErrorText),
      'inventory scan succeeds: ' + ErrorText);
    Check(not Truncated, 'small inventory is not truncated');
    Check(Length(Items) = 1,
      'arbitrary and hidden directories are excluded from installed packages');
    Check((Length(Items) = 1) and (Items[0].Id = 'demo-1.0-0123456'),
      'only the canonical package ID is returned');
  finally
    RemoveDir(ValidDir);
    RemoveDir(InvalidDir);
    RemoveDir(HiddenDir);
    RemoveDir(Root);
  end;
  WriteLn('OK: ', Passed, ' Bazar inventory checks');
end.
