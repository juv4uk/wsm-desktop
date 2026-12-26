{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Пакети з кешу `bazar/` у розділ /bazar "Комори" (ADR 0044, P2; #1328, #1653).

  Програми лежать у /bazar, а не лише в кеші: цей модуль бере теку кешу (index.txt, system.manifest,
  <nix32>.narinfo, nar/*.nar.xz), нашим bazar_source перевіряє кожен пакет (FileHash, NarHash, NarSize,
  картка, залежності, клас машини), розгортає у тимчасове сховище поза кешем і кладе кожен пакет у
  "Комору" під ключем SHA-256 його NAR. Тимчасове сховище завжди знімається. Кеш лише читається.

  Підпис не вимагається (так само, як в `bazar-source deploy`): довіру до підписанта цей модуль не
  встановлює (NOT_VERIFIED).
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
unit wsm_komora_cache;

interface

uses
  wsm_komora_write, wsm_komora_image;

type
  TCacheIds = array of string;

{ Ids порожній: усі пакети покоління з CacheDir/system.manifest. Інакше лише ці точні ID з index.txt.
  CpuLevel 1..4 (x86-64-v1..v4). Packages повертає те, що записано (ключ і ID) для звіту. }
function KomoraPopulateFromCache(const ImagePath, Seed, CacheDir: string; CpuLevel: Byte;
  const Ids: TCacheIds; out Place: TKomoraPlace; out Names: TCacheIds;
  out Err: string): Boolean;

implementation

uses
  SysUtils, Classes, BaseUnix, bazar_manifest, bazar_source;

function ReadAll(const Path: string; out Text: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Text := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  SetLength(Text, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(Text[1], F.Size);
  F.Free;
  Result := True;
end;

{ Видаляє дерево, не йдучи за символьними посиланнями; права доповнює, щоб вдалося зняти. }
procedure RemoveTree(const Dir: string; Depth: LongInt);
var
  Sr: TSearchRec;
  P: string;
  St: Stat;
begin
  if Depth > 64 then
    Exit;
  fpChmod(Dir, &700);
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile or faSymLink, Sr) = 0 then
  begin
    repeat
      if (Sr.Name = '.') or (Sr.Name = '..') then
        Continue;
      P := IncludeTrailingPathDelimiter(Dir) + Sr.Name;
      if (fpLstat(PChar(P), St) = 0) and fpS_ISDIR(St.st_mode) then
        RemoveTree(P, Depth + 1)
      else
        fpUnlink(P);
    until FindNext(Sr) <> 0;
    FindClose(Sr);
  end;
  fpRmdir(Dir);
end;

function KomoraPopulateFromCache(const ImagePath, Seed, CacheDir: string; CpuLevel: Byte;
  const Ids: TCacheIds; out Place: TKomoraPlace; out Names: TCacheIds;
  out Err: string): Boolean;
var
  Manifest: TBazarManifest;
  Source: TBazarSource;
  Text, Cache, Work, Scratch, Store: string;
  Pkgs: TKwPackages;
  I, Installed: LongInt;
  Sel: array of string;
begin
  Result := False;
  FillChar(Place, SizeOf(Place), 0);
  SetLength(Names, 0);
  Err := '';
  Cache := IncludeTrailingPathDelimiter(CacheDir);
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    Err := 'клас машини має бути 1..4';
    Exit;
  end;
  if Length(Ids) = 0 then
  begin
    if not ReadAll(Cache + 'system.manifest', Text) then
    begin
      Err := 'у теці кешу нема system.manifest: вкажіть ID пакетів';
      Exit;
    end;
    if not BazarManifestParse(Text, Manifest, Err) then
    begin
      Err := 'system.manifest: ' + Err;
      Exit;
    end;
  end
  else
  begin
    if not ReadAll(Cache + 'index.txt', Text) then
    begin
      Err := 'у теці кешу нема index.txt';
      Exit;
    end;
    SetLength(Sel, Length(Ids));
    for I := 0 to High(Ids) do
      Sel[I] := Ids[I];
    if not BazarManifestFromIndex(Text, 1, 'none', Sel, Manifest, Err) then
    begin
      Err := 'манифест: ' + Err;
      Exit;
    end;
  end;

  Work := IncludeTrailingPathDelimiter(GetTempDir) + 'komora-cache-' + IntToStr(GetProcessID) +
    '-' + IntToStr(GetTickCount64 mod 1000000);
  Scratch := Work + PathDelim + 'scratch';
  Store := Work + PathDelim + 'store';
  if DirectoryExists(Work) or (not ForceDirectories(Scratch)) then
  begin
    Err := 'не вдалося створити тимчасову теку ' + Work;
    Exit;
  end;
  if not BazarSourceVerify(CacheDir, Manifest, CpuLevel, Scratch, Source, Err) then
  begin
    Err := 'перевірка кешу: ' + Err;
    RemoveTree(Work, 0);
    Exit;
  end;
  if not BazarSourceDeploy(Source, Store, '', False, CpuLevel, Installed, Err) then
  begin
    Err := 'розгортання пакетів: ' + Err;
    BazarSourceCleanup(Source);
    RemoveTree(Work, 0);
    Exit;
  end;
  SetLength(Pkgs, Source.Count);
  SetLength(Names, Source.Count);
  for I := 0 to Source.Count - 1 do
  begin
    if not KomoraKeyFromHex(Source.Packages[I].NarSha256, Pkgs[I].Key) then
    begin
      Err := 'NarHash пакета ' + Source.Packages[I].Id + ' не є 64 hex-літерами';
      BazarSourceCleanup(Source);
      RemoveTree(Work, 0);
      Exit;
    end;
    Pkgs[I].Dir := Store + PathDelim + Source.Packages[I].Id;
    Names[I] := Source.Packages[I].Id;
  end;
  if not KomoraPopulate(ImagePath, Seed, Pkgs, Place, Err) then
  begin
    BazarSourceCleanup(Source);
    RemoveTree(Work, 0);
    Exit;
  end;
  BazarSourceCleanup(Source);
  RemoveTree(Work, 0);
  Result := True;
end;

end.
