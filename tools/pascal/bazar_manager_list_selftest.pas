{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Регресійний тест інвентаря: лише каталоги з канонічним ID є пакетами. }
program bazar_manager_list_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, bazar_manager, cpkoi8_u, fpwidestring;

var
  Root, ValidDir, InvalidDir, HiddenDir, ErrorText: string;
  CardPath, IconPath: string;
  ExpectedUnicode: UnicodeString;
  DisplayTitle, DisplaySummary: UTF8String;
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

function MakeCard(const Title: string): string;
begin
  Result := 'card=1' + #10 +
    'id=demo' + #10 +
    'version=1.0' + #10 +
    'title=' + Title + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=1' + #10 +
    'icon=icon.txt' + #10;
end;

procedure WriteTextFile(const Path, Value: string);
var
  F: TFileStream;
  Utf8Value: UTF8String;
begin
  Utf8Value := UTF8String(Value);
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Utf8Value) > 0 then
      F.WriteBuffer(Utf8Value[1], Length(Utf8Value));
  finally
    F.Free;
  end;
end;

procedure WriteIcon(const Path: string);
var
  I: LongInt;
  S: string;
begin
  S := '';
  for I := 1 to 32 do
    S := S + StringOfChar('.', 32) + #10;
  WriteTextFile(Path, S);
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
    CardPath := IncludeTrailingPathDelimiter(ValidDir) + 'package.card';
    IconPath := IncludeTrailingPathDelimiter(ValidDir) + 'icon.txt';
    WriteTextFile(CardPath, MakeCard('Привіт Ґанок Їжак'));
    WriteIcon(IconPath);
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
    ExpectedUnicode := UnicodeString(UTF8String('Привіт Ґанок Їжак 1.0'));
    Check((Length(Items) = 1) and
      (StringCodePage(Items[0].Title) = 21866),
      'package title is returned with the official KOI8-U code page tag');
    Check((Length(Items) = 1) and
      (Length(Items[0].Title) = Length(ExpectedUnicode)),
      'KOI8-U internal title uses one byte for each represented character');
    Check((Length(Items) = 1) and
      (UnicodeString(Items[0].Title) = ExpectedUnicode),
      'KOI8-U title decodes to the expected Ukrainian Unicode text');
    DisplayTitle := BazarKoi8UToUtf8(Items[0].Title);
    DisplaySummary := BazarKoi8UToUtf8(Items[0].Summary);
    Check((StringCodePage(DisplayTitle) = 65001) and
      (UnicodeString(DisplayTitle) = ExpectedUnicode),
      'explicit host-boundary conversion restores the expected UTF-8 title');
    Check((StringCodePage(Items[0].Summary) = 21866) and
      (Pos('Привіт', DisplaySummary) > 0),
      'summary is KOI8-U internally and decodes as UTF-8 for the UI');

    { Euro is not in KOI8-U; never publish a replacement question mark. }
    WriteTextFile(CardPath, MakeCard('Ціна €'));
    Check(BazarManagerList(Root, Items, Truncated, ErrorText),
      'inventory still returns a result for a malformed/unrepresentable card');
    DisplaySummary := UTF8String(Items[0].Summary);
    Check((Items[0].Title = '') and
      (Pos('не представна в KOI8-U', DisplaySummary) > 0),
      'an unrepresentable title is rejected explicitly');
    Check(Pos('?', DisplaySummary) = 0,
      'unrepresentable text is not silently replaced with question marks');
  finally
    if FileExists(CardPath) then DeleteFile(CardPath);
    if FileExists(IconPath) then DeleteFile(IconPath);
    RemoveDir(ValidDir);
    RemoveDir(InvalidDir);
    RemoveDir(HiddenDir);
    RemoveDir(Root);
  end;
  WriteLn('OK: ', Passed, ' Bazar inventory checks');
end.
