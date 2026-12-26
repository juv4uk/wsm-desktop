{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar-source: перевірка й розгортання пакетів з теки-джерела (носій або checkout гілки
  bazar-cache). Інструмент збірки й приймання, не інтерфейс користувача: людина встановлює з вікна.

    bazar-source verify  ТЕКА SCRATCH РІВЕНЬ [ID...]
    bazar-source deploy  ТЕКА SCRATCH РІВЕНЬ СХОВИЩЕ [ID...]

  Без ID беруться всі пакети покоління з ТЕКА/system.manifest (ADR 0036: його будує CI разом
  із кешем). З ID: лише ці пакети з index.txt, для вибіркового приймання.

  ТЕКА має index.txt, <nix32>.narinfo і nar/. SCRATCH це наявна тека для розпакованих NAR
  (поза ТЕКОЮ). РІВЕНЬ 1..4 це клас машини. Код виходу 0 лише якщо все перевірено.
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
program bazar_source_tool;

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_manifest, bazar_source, wsm_utf8_locale;

procedure Fail(const Msg: string; Code: LongInt);
begin
  WriteLn(StdErr, 'bazar-source: ', Msg);
  Halt(Code);
end;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  { У FPC mode немає try..finally (#3417): потік звільняється явно. }
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  SetLength(Result, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(Result[1], F.Size);
  F.Free;
end;

var
  Mode, Dir, Scratch, Root, Err: string;
  Level, I, FirstId, Installed: LongInt;
  Ids: array of string;
  Manifest: TBazarManifest;
  Source: TBazarSource;
begin
  if ParamCount < 4 then
    Fail('потрібно: verify|deploy ТЕКА SCRATCH РІВЕНЬ [СХОВИЩЕ] [ID...]', 2);
  Mode := ParamStr(1);
  Dir := ParamStr(2);
  Scratch := ParamStr(3);
  if (not TryStrToInt(ParamStr(4), Level)) or (Level < 1) or (Level > 4) then
    Fail('РІВЕНЬ має бути 1..4', 2);
  Root := '';
  FirstId := 5;
  if Mode = 'deploy' then
  begin
    if ParamCount < 5 then
      Fail('deploy потребує СХОВИЩЕ', 2);
    Root := ParamStr(5);
    FirstId := 6;
  end
  else if Mode <> 'verify' then
    Fail('режим має бути verify або deploy', 2);
  SetLength(Ids, ParamCount - FirstId + 1);
  for I := FirstId to ParamCount do
    Ids[I - FirstId] := ParamStr(I);
  if Length(Ids) = 0 then
  begin
    if not FileExists(IncludeTrailingPathDelimiter(Dir) + 'system.manifest') then
      Fail('у теці нема system.manifest: вкажіть ID пакетів', 1);
    if not BazarManifestParse(ReadAll(IncludeTrailingPathDelimiter(Dir) + 'system.manifest'),
      Manifest, Err) then
      Fail('system.manifest: ' + Err, 1);
    WriteLn('покоління ', Manifest.Generation, ', пакетів ', Manifest.PackageCount);
  end
  else if not BazarManifestFromIndex(ReadAll(IncludeTrailingPathDelimiter(Dir) + 'index.txt'), 1, 'none',
    Ids, Manifest, Err) then
    Fail('манифест: ' + Err, 1);
  if not BazarSourceVerify(Dir, Manifest, Level, Scratch, Source, Err) then
    Fail('перевірка: ' + Err, 1);
  for I := 0 to Source.Count - 1 do
    WriteLn('перевірено ', Source.Packages[I].Id, ' ', Source.Packages[I].NarSize, ' байт',
      ' sha256:', Source.Packages[I].NarSha256);
  if Mode = 'deploy' then
  begin
    if not BazarSourceDeploy(Source, Root, '', False, Level, Installed, Err) then
    begin
      BazarSourceCleanup(Source);
      Fail('розгортання: ' + Err, 1);
    end;
    WriteLn('розгорнуто пакетів: ', Installed);
  end;
  BazarSourceCleanup(Source);
end.
