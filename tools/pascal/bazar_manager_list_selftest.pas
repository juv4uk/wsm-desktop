{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Регресійний тест інвентаря: лише каталоги з канонічним ID є пакетами. }
program bazar_manager_list_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_manager, cwstring, wsm_utf8_locale;

var
  Root, ValidDir, InvalidDir, HiddenDir, ErrorText: string;
  Items: TBazarInstalledPackages;
  Truncated: Boolean;
  Passed: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  { У FPC mode немає raise (#3417): відмова це той самий FAIL і код 1. }
  if not Condition then
  begin
    WriteLn('FAIL: ', Name);
    Halt(1);
  end;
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
    begin
      MakeTempRoot := Candidate;
      Exit;
    end;
  end;
  WriteLn(StdErr, 'FAIL: cannot create Bazar inventory selftest directory');
  Halt(2);
  MakeTempRoot := '';
end;

begin
  Passed := 0;
  Root := MakeTempRoot;
  ValidDir := IncludeTrailingPathDelimiter(Root) + 'demo-1.0-0123456';
  InvalidDir := IncludeTrailingPathDelimiter(Root) + 'notes';
  HiddenDir := IncludeTrailingPathDelimiter(Root) + '.staging-demo';
  { У FPC mode немає try..finally (#3417): прибирання в кінці тіла. }
  begin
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
  end;
  RemoveDir(ValidDir);
  RemoveDir(InvalidDir);
  RemoveDir(HiddenDir);
  RemoveDir(Root);
  WriteLn('OK: ', Passed, ' Bazar inventory checks');
end.
