{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ òÅÇÒÅÓ¦ÊÎÉÊ ÔÅÓÔ ¦Î×ÅÎÔÁÒÑ: ÌÉÛÅ ËÁÔÁÌÏÇÉ Ú ËÁÎÏÎ¦ÞÎÉÍ ID ¤ ÐÁËÅÔÁÍÉ. }
program bazar_manager_list_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_manager, cpkoi8_u, fpwidestring;

var
  Root, ValidDir, InvalidDir, HiddenDir, ErrorText: string;
  CardPath, IconPath: string;
  CardTitleUnicode, ExpectedUnicode, NonRepresentableUnicode: UnicodeString;
  CardTitleUtf8, DisplayTitle, DisplaySummary: UTF8String;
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

function MakeCard(const Title: UTF8String): UTF8String;
begin
  Result := 'card=1' + #10 +
    'id=demo' + #10 +
    'version=1.0' + #10 +
    'title=' + Title + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=1' + #10 +
    'icon=icon.txt' + #10;
end;

procedure WriteTextFile(const Path: string; const Value: UTF8String);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Value) > 0 then
      F.WriteBuffer(Value[1], Length(Value));
  finally
    F.Free;
  end;
end;

procedure WriteIcon(const Path: string);
var
  I: LongInt;
  S: UTF8String;
begin
  S := '';
  for I := 1 to 32 do
    S := S + StringOfChar('.', 32) + #10;
  WriteTextFile(Path, S);
end;

procedure BuildCardTitle;
begin
  SetLength(CardTitleUnicode, 17);
  CardTitleUnicode[1] := WideChar($041F);
  CardTitleUnicode[2] := WideChar($0440);
  CardTitleUnicode[3] := WideChar($0438);
  CardTitleUnicode[4] := WideChar($0432);
  CardTitleUnicode[5] := WideChar($0456);
  CardTitleUnicode[6] := WideChar($0442);
  CardTitleUnicode[7] := ' ';
  CardTitleUnicode[8] := WideChar($0490);
  CardTitleUnicode[9] := WideChar($0430);
  CardTitleUnicode[10] := WideChar($043D);
  CardTitleUnicode[11] := WideChar($043E);
  CardTitleUnicode[12] := WideChar($043A);
  CardTitleUnicode[13] := ' ';
  CardTitleUnicode[14] := WideChar($0407);
  CardTitleUnicode[15] := WideChar($0436);
  CardTitleUnicode[16] := WideChar($0430);
  CardTitleUnicode[17] := WideChar($043A);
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
    BuildCardTitle;
    CardTitleUtf8 := UTF8Encode(CardTitleUnicode);
    ExpectedUnicode := CardTitleUnicode + ' 1.0';
    WriteTextFile(CardPath, MakeCard(CardTitleUtf8));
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
    Check((Length(Items) = 1) and
      (StringCodePage(Items[0].Title) = 21866),
      'internal title is tagged with the official KOI8-U code page');
    Check((Length(Items) = 1) and
      (Length(Items[0].Title) = Length(ExpectedUnicode)),
      'each representable title character occupies one KOI8-U byte');
    Check((Length(Items) = 1) and
      (UnicodeString(Items[0].Title) = ExpectedUnicode),
      'KOI8-U title decodes to the expected Unicode text');
    DisplayTitle := BazarKoi8UToUtf8(Items[0].Title);
    DisplaySummary := BazarKoi8UToUtf8(Items[0].Summary);
    Check((StringCodePage(DisplayTitle) = 65001) and
      (UnicodeString(DisplayTitle) = ExpectedUnicode),
      'host boundary returns the expected UTF-8 title');
    Check((StringCodePage(Items[0].Summary) = 21866) and
      (Pos('Package card valid:', DisplaySummary) > 0),
      'summary stays KOI8-U internally and decodes through the FPC RTL');

    SetLength(NonRepresentableUnicode, 6);
    NonRepresentableUnicode[1] := WideChar($0426);
    NonRepresentableUnicode[2] := WideChar($0456);
    NonRepresentableUnicode[3] := WideChar($043D);
    NonRepresentableUnicode[4] := WideChar($0430);
    NonRepresentableUnicode[5] := ' ';
    NonRepresentableUnicode[6] := WideChar($20AC);
    CardTitleUtf8 := UTF8Encode(NonRepresentableUnicode);
    WriteTextFile(CardPath, MakeCard(CardTitleUtf8));
    Check(BazarManagerList(Root, Items, Truncated, ErrorText),
      'inventory scan completes for an unrepresentable title');
    DisplaySummary := BazarKoi8UToUtf8(Items[0].Summary);
    Check((Items[0].Title = '') and
      (Pos('not representable in KOI8-U', DisplaySummary) > 0),
      'unrepresentable Unicode is rejected explicitly');
    Check(Pos('?', DisplaySummary) = 0,
      'unrepresentable text is never silently replaced by question marks');
  finally
    RemoveDir(ValidDir);  finally
    if FileExists(CardPath) then DeleteFile(CardPath);
    if FileExists(IconPath) then DeleteFile(IconPath);

    RemoveDir(InvalidDir);
    RemoveDir(HiddenDir);
    RemoveDir(Root);
  end;
  WriteLn('OK: ', Passed, ' Bazar inventory checks');
end.
