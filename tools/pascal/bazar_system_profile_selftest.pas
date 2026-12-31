{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест активації покоління: профіль із симлінками на пакети покоління. }
program bazar_system_profile_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, BaseUnix, bazar_system_profile, bazar_system_generation;

var
  Work: string;
  Total, Failed: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  if Length(Text) > 0 then
    F.WriteBuffer(Text[1], Length(Text));
  F.Free;
end;

function ManifestText(Generation, Previous: QWord;
  const Ids: array of string): string;
var
  I: LongInt;
  PrevText: string;
begin
  if Previous = 0 then
    PrevText := 'none'
  else
    PrevText := IntToStr(Int64(Previous));
  ManifestText := 'manifest=1' + #10 + 'source=bazar-cache' + #10 +
    'generation=' + IntToStr(Int64(Generation)) + #10 + 'previous=' + PrevText +
    #10 + 'package.count=' + IntToStr(Length(Ids)) + #10;
  for I := 0 to Length(Ids) - 1 do
    ManifestText := ManifestText + 'package.' + IntToStr(I + 1) + '=' +
      Ids[I] + #10;
end;

function ReadLink(const Path: string): string;
begin
  ReadLink := fpReadLink(Path);
end;

function IsLinkPath(const Path: string): Boolean;
var
  St: Stat;
begin
  IsLinkPath := (fpLStat(Path, St) = 0) and (fpS_ISLNK(St.st_mode));
end;

procedure SaveGeneration(const SystemDir: string; Generation, Previous: QWord;
  const Ids: array of string);
var
  Err: string;
begin
  Err := '';
  if not BazarSystemGenerationSave(SystemDir,
    ManifestText(Generation, Previous, Ids), Generation, Err) then
    WriteLn(StdErr, 'покоління не збереглося: ', Err);
end;

procedure TestActivate;
var
  SystemDir, Root, Profile, Err, Id1, Id2: string;
  Gen: QWord;
  Ok: Boolean;
begin
  SystemDir := Work + '/system';
  Root := Work + '/store';
  Profile := Work + '/profile';
  Id1 := 'smoke-1.0-69ca6d8';
  Id2 := 'beta-1.0-abcdef0';
  ForceDirectories(SystemDir);
  ForceDirectories(Root + '/' + Id1);
  ForceDirectories(Root + '/' + Id2);
  SaveGeneration(SystemDir, 1, 0, [Id1]);
  Ok := BazarSystemGenerationSwitch(SystemDir, 1, Err);
  Check('покоління 1 активне', Ok);

  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('активація покоління 1: успіх', Ok);
  if not Ok then
    WriteLn(StdErr, 'активація: ', Err);
  Check('профіль - симлінк на profile-1',
    IsLinkPath(Profile) and (ReadLink(Profile) = 'profile-1'));
  Check('у профілі симлінк на пакет',
    IsLinkPath(Profile + '-1/' + Id1) and
    (ReadLink(Profile + '-1/' + Id1) = Root + '/' + Id1));
  Check('номер активованого покоління', Gen = 1);

  { Повторна активація того самого покоління - не відмова. }
  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('повторна активація покоління 1: успіх', Ok);

  { Покоління 2 із двома пакетами перемикає профіль. }
  SaveGeneration(SystemDir, 2, 1, [Id1, Id2]);
  Ok := BazarSystemGenerationSwitch(SystemDir, 2, Err);
  Check('покоління 2 активне', Ok);
  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('активація покоління 2: успіх', Ok);
  Check('профіль - симлінк на profile-2',
    IsLinkPath(Profile) and (ReadLink(Profile) = 'profile-2'));
  Check('у профілі два симлінки',
    IsLinkPath(Profile + '-2/' + Id1) and IsLinkPath(Profile + '-2/' + Id2));
  Check('номер активованого покоління 2', Gen = 2);

  { Відкат на 1 повертає профіль на profile-1. }
  Ok := BazarSystemGenerationRollback(SystemDir, Gen, Err);
  Check('відкат на покоління 1', Ok and (Gen = 1));
  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('активація після відкату: успіх', Ok);
  Check('профіль знову на profile-1',
    IsLinkPath(Profile) and (ReadLink(Profile) = 'profile-1'));
end;

procedure TestRefusals;
var
  SystemDir, Root, Profile, Err, Id1: string;
  Gen: QWord;
  Ok: Boolean;
begin
  SystemDir := Work + '/system2';
  Root := Work + '/store2';
  Profile := Work + '/profile2';
  Id1 := 'smoke-1.0-69ca6d8';
  ForceDirectories(SystemDir);
  ForceDirectories(Root);
  SaveGeneration(SystemDir, 1, 0, [Id1]);
  Ok := BazarSystemGenerationSwitch(SystemDir, 1, Err);
  Check('покоління 1 активне (друга тека)', Ok);

  { Пакета немає в сховищі - відмова, профіль не з'являється. }
  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('немає пакета в сховищі: відмова',
    (not Ok) and (Pos('сховищ', Err) > 0));
  Check('немає пакета в сховищі: профіль не створено',
    not IsLinkPath(Profile));

  ForceDirectories(Root + '/' + Id1);
  ForceDirectories(Profile);
  Ok := BazarSystemProfileActivate(SystemDir, Root, Profile, Gen, Err);
  Check('профіль - справжня тека: відмова',
    (not Ok) and (Pos('симлінк', Err) > 0));

  { Немає активного покоління - відмова. }
  Ok := BazarSystemProfileActivate(Work + '/nema-system', Root,
    Work + '/profile3', Gen, Err);
  Check('немає активного покоління: відмова', not Ok);
end;

begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'bazar-system-profile-selftest-' + IntToStr(GetTickCount64);
  ForceDirectories(Work);

  TestActivate;
  TestRefusals;

  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SYSTEM_PROFILE_SELFTEST_OK');
end.
