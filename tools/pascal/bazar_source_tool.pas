{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  bazar-source: перев╕рка й розгортання пакет╕в з теки-джерела (нос╕й або checkout г╕лки
  bazar-cache). ╤нструмент зб╕рки й приймання, не ╕нтерфейс користувача: людина встановлю╓ з в╕кна.

    bazar-source verify  ТЕКА SCRATCH Р╤ВЕНЬ [ID...]
    bazar-source deploy  ТЕКА SCRATCH Р╤ВЕНЬ СХОВИЩЕ [ID...]

  Без ID беруться вс╕ пакети покол╕ння з ТЕКА/system.manifest (ADR 0036: його буду╓ CI разом
  ╕з кешем). З ID: лише ц╕ пакети з index.txt, для виб╕ркового приймання.

  ТЕКА ма╓ index.txt, <nix32>.narinfo ╕ nar/. SCRATCH це наявна тека для розпакованих NAR
  (поза ТЕКОЮ). Р╤ВЕНЬ 1..4 це клас машини. Код виходу 0 лише якщо все перев╕рено.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program bazar_source_tool;

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_manifest, bazar_source;

procedure Fail(const Msg: string; Code: Integer);
begin
  WriteLn(StdErr, 'bazar-source: ', Msg);
  Halt(Code);
end;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

var
  Mode, Dir, Scratch, Root, Err: string;
  Level, I, FirstId, Installed: LongInt;
  Ids: array of string;
  Manifest: TBazarManifest;
  Source: TBazarSource;
begin
  if ParamCount < 4 then
    Fail('потр╕бно: verify|deploy ТЕКА SCRATCH Р╤ВЕНЬ [СХОВИЩЕ] [ID...]', 2);
  Mode := ParamStr(1);
  Dir := ParamStr(2);
  Scratch := ParamStr(3);
  if (not TryStrToInt(ParamStr(4), Level)) or (Level < 1) or (Level > 4) then
    Fail('Р╤ВЕНЬ ма╓ бути 1..4', 2);
  Root := '';
  FirstId := 5;
  if Mode = 'deploy' then
  begin
    if ParamCount < 5 then
      Fail('deploy потребу╓ СХОВИЩЕ', 2);
    Root := ParamStr(5);
    FirstId := 6;
  end
  else if Mode <> 'verify' then
    Fail('режим ма╓ бути verify або deploy', 2);
  SetLength(Ids, ParamCount - FirstId + 1);
  for I := FirstId to ParamCount do
    Ids[I - FirstId] := ParamStr(I);
  if Length(Ids) = 0 then
  begin
    if not FileExists(IncludeTrailingPathDelimiter(Dir) + 'system.manifest') then
      Fail('у тец╕ нема system.manifest: вкаж╕ть ID пакет╕в', 1);
    if not BazarManifestParse(ReadAll(IncludeTrailingPathDelimiter(Dir) + 'system.manifest'),
      Manifest, Err) then
      Fail('system.manifest: ' + Err, 1);
    WriteLn('покол╕ння ', Manifest.Generation, ', пакет╕в ', Manifest.PackageCount);
  end
  else if not BazarManifestFromIndex(ReadAll(IncludeTrailingPathDelimiter(Dir) + 'index.txt'), 1, 'none',
    Ids, Manifest, Err) then
    Fail('манифест: ' + Err, 1);
  if not BazarSourceVerify(Dir, Manifest, Level, Scratch, Source, Err) then
    Fail('перев╕рка: ' + Err, 1);
  for I := 0 to Source.Count - 1 do
    WriteLn('перев╕рено ', Source.Packages[I].Id, ' ', Source.Packages[I].NarSize, ' байт',
      ' sha256:', Source.Packages[I].NarSha256);
  if Mode = 'deploy' then
  begin
    if not BazarSourceDeploy(Source, Root, '', False, Level, Installed, Err) then
    begin
      BazarSourceCleanup(Source);
      Fail('розгортання: ' + Err, 1);
    end;
    WriteLn('розгорнуто пакет╕в: ', Installed);
  end;
  BazarSourceCleanup(Source);
end.
