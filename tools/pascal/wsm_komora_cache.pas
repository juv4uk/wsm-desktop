{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Пакети з кешу `bazar/` у розд╕л /bazar "Комори" (ADR 0044, P2; #1328, #1653).

  Програми лежать у /bazar, а не лише в кеш╕: цей модуль бере теку кешу (index.txt, system.manifest,
  <nix32>.narinfo, nar/*.nar.xz), нашим bazar_source перев╕ря╓ кожен пакет (FileHash, NarHash, NarSize,
  картка, залежност╕, клас машини), розгорта╓ у тимчасове сховище поза кешем ╕ кладе кожен пакет у
  "Комору" п╕д ключем SHA-256 його NAR. Тимчасове сховище завжди зн╕ма╓ться. Кеш лише чита╓ться.

  П╕дпис не вимага╓ться (так само, як в `bazar-source deploy`): дов╕ру до п╕дписанта цей модуль не
  встановлю╓ (NOT_VERIFIED).
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_komora_cache;

interface

uses
  wsm_komora_write, wsm_komora_image;

type
  TCacheIds = array of string;

{ Ids порожн╕й: ус╕ пакети покол╕ння з CacheDir/system.manifest. ╤накше лише ц╕ точн╕ ID з index.txt.
  CpuLevel 1..4 (x86-64-v1..v4). Packages поверта╓ те, що записано (ключ ╕ ID) для зв╕ту. }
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
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(Text, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

{ Видаля╓ дерево, не йдучи за символьними посиланнями; права доповню╓, щоб вдалося зняти. }
procedure RemoveTree(const Dir: string; Depth: Integer);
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
  Have: Boolean;
begin
  Result := False;
  FillChar(Place, SizeOf(Place), 0);
  SetLength(Names, 0);
  Err := '';
  Have := False;
  Cache := IncludeTrailingPathDelimiter(CacheDir);
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    Err := 'клас машини ма╓ бути 1..4';
    Exit;
  end;
  if Length(Ids) = 0 then
  begin
    if not ReadAll(Cache + 'system.manifest', Text) then
    begin
      Err := 'у тец╕ кешу нема system.manifest: вкаж╕ть ID пакет╕в';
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
      Err := 'у тец╕ кешу нема index.txt';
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
  try
    if not BazarSourceVerify(CacheDir, Manifest, CpuLevel, Scratch, Source, Err) then
    begin
      Err := 'перев╕рка кешу: ' + Err;
      Exit;
    end;
    Have := True;
    if not BazarSourceDeploy(Source, Store, '', False, CpuLevel, Installed, Err) then
    begin
      Err := 'розгортання пакет╕в: ' + Err;
      Exit;
    end;
    SetLength(Pkgs, Source.Count);
    SetLength(Names, Source.Count);
    for I := 0 to Source.Count - 1 do
    begin
      if not KomoraKeyFromHex(Source.Packages[I].NarSha256, Pkgs[I].Key) then
      begin
        Err := 'NarHash пакета ' + Source.Packages[I].Id + ' не ╓ 64 hex-л╕терами';
        Exit;
      end;
      Pkgs[I].Dir := Store + PathDelim + Source.Packages[I].Id;
      Names[I] := Source.Packages[I].Id;
    end;
    if not KomoraPopulate(ImagePath, Seed, Pkgs, Place, Err) then
      Exit;
    Result := True;
  finally
    if Have then
      BazarSourceCleanup(Source);
    RemoveTree(Work, 0);
  end;
end;

end.
