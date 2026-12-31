{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Активація покоління Bazar: профіль із симлінками на пакети покоління
  (як guix system switch робить /run/current-system).

  ПРОФІЛЬ - симлінк на теку ПРОФІЛЬ-<N>, а в тій теці по симлінку на кожен
  пакет активного покоління: ПРОФІЛЬ-<N>/<ім'я-версія-7hex> -> СХОВИЩЕ/<id>,
  і файл generation з номером. Нічого не копіюється: пакет лишається там, де
  його поставив Bazar.

  Перемикання атомарне: тимчасовий симлінк ПРОФІЛЬ.tmp -> ПРОФІЛЬ-<N>, потім
  перейменування на ПРОФІЛЬ. Покоління незмінне: тека ПРОФІЛЬ-<N> уже є -
  її вміст звіряється з маніфестом і не переписується. Профіль, що існує й не
  є симлінком, не чіпається: відмова з причиною.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_profile;

interface

{ Активує активне покоління КАТАЛОГ (current + generations/<N>): створює
  ПРОФІЛЬ-<N> із симлінками на пакети в СХОВИЩІ й переводить ПРОФІЛЬ на неї.
  Generation - номер активованого покоління. Відмова - False + ErrorText. }
function BazarSystemProfileActivate(const SystemDir, Root, ProfilePath: string;
  var Generation: QWord; var ErrorText: string): Boolean;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  SysUtils, Classes, bazar_system_generation, bazar_system_manifest;

function IsLink(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsLink := (fpLStat(Path, St) = 0) and (fpS_ISLNK(St.st_mode));
end;
{$ELSE}
begin
  IsLink := False;
end;
{$ENDIF}

function TargetDirOf(const ProfilePath: string; Generation: QWord): string;
begin
  TargetDirOf := ProfilePath + '-' + IntToStr(Int64(Generation));
end;

{ Симлінк Link -> Target через тимчасовий і перейменування: ПРОФІЛЬ ніколи
  не лишається ні посеред запису, ні зі старим і новим значенням одразу. }
function SwitchLink(const LinkPath, Target: string; var ErrorText: string): Boolean;
var
  TempPath: string;
begin
  SwitchLink := False;
  TempPath := LinkPath + '.tmp';
  if IsLink(TempPath) or FileExists(TempPath) then
    DeleteFile(TempPath);
  {$IFDEF UNIX}
  if fpSymlink(PChar(Target), PChar(TempPath)) <> 0 then
  begin
    ErrorText := 'не вдалося створити симлінк ' + TempPath;
    Exit;
  end;
  {$ELSE}
  ErrorText := 'симлінки не підтримуються на цій платформі';
  Exit;
  {$ENDIF}
  if not RenameFile(TempPath, LinkPath) then
  begin
    DeleteFile(TempPath);
    ErrorText := 'не вдалося перемкнути ' + LinkPath;
    Exit;
  end;
  SwitchLink := True;
end;

{ Тека профілю ПРОФІЛЬ-<N> для покоління: симлінк на кожен пакет у сховищі
  і файл generation. Уже наявна тека не переписується - лише звіряється. }
function BuildProfileDir(const Dir, Root: string; Generation: QWord;
  const Ids: TSystemPackageIds; var ErrorText: string): Boolean;
var
  I: LongInt;
  Target, LinkPath, Existing: string;
  F: TFileStream;
  WasThere: Boolean;
begin
  BuildProfileDir := False;
  WasThere := DirectoryExists(Dir);
  if WasThere and IsLink(Dir) then
  begin
    ErrorText := 'тека профілю є симлінком: ' + Dir;
    Exit;
  end;
  if not WasThere then
    if not ForceDirectories(Dir) then
    begin
      ErrorText := 'не вдалося створити теку профілю: ' + Dir;
      Exit;
    end;

  for I := 0 to Length(Ids) - 1 do
  begin
    Target := IncludeTrailingPathDelimiter(Root) + Ids[I];
    if not DirectoryExists(Target) or IsLink(Target) then
    begin
      ErrorText := 'немає пакета в сховищі: ' + Target;
      Exit;
    end;
    LinkPath := IncludeTrailingPathDelimiter(Dir) + Ids[I];
    if IsLink(LinkPath) then
    begin
      {$IFDEF UNIX}
      Existing := fpReadLink(LinkPath);
      {$ELSE}
      Existing := '';
      {$ENDIF}
      if Existing <> Target then
      begin
        ErrorText := 'симлінк профілю вказує не туди: ' + LinkPath;
        Exit;
      end;
      Continue;
    end;
    if WasThere and FileExists(LinkPath) then
    begin
      ErrorText := 'у теці профілю вже є файл з ім''ям пакета: ' + LinkPath;
      Exit;
    end;
    {$IFDEF UNIX}
    if fpSymlink(PChar(Target), PChar(LinkPath)) <> 0 then
    begin
      ErrorText := 'не вдалося створити симлінк ' + LinkPath;
      Exit;
    end;
    {$ELSE}
    ErrorText := 'симлінки не підтримуються на цій платформі';
    Exit;
    {$ENDIF}
  end;

  { Файл generation: номер, з якого зроблено профіль. }
  if not FileExists(IncludeTrailingPathDelimiter(Dir) + 'generation') then
  begin
    F := TFileStream.Create(IncludeTrailingPathDelimiter(Dir) + 'generation',
      fmCreate);
    Existing := IntToStr(Int64(Generation)) + #10;
    F.WriteBuffer(Existing[1], Length(Existing));
    F.Free;
  end;
  BuildProfileDir := True;
end;

function BazarSystemProfileActivate(const SystemDir, Root, ProfilePath: string;
  var Generation: QWord; var ErrorText: string): Boolean;
var
  ManifestText, Err, Dir, Target: string;
  Manifest: TSystemManifest;
begin
  BazarSystemProfileActivate := False;
  ErrorText := '';
  Generation := 0;
  if ProfilePath = '' then
  begin
    ErrorText := 'не задано шлях профілю';
    Exit;
  end;
  if Root = '' then
  begin
    ErrorText := 'не задано корінь сховища';
    Exit;
  end;
  if not BazarSystemGenerationCurrent(SystemDir, Generation, ManifestText,
    Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  if not BazarSystemManifestRead(ManifestText, Manifest, Err) then
  begin
    ErrorText := 'маніфест активного покоління: ' + Err;
    Exit;
  end;
  if IsLink(ProfilePath) or FileExists(ProfilePath) or DirectoryExists(ProfilePath) then
    if not IsLink(ProfilePath) then
    begin
      ErrorText := 'профіль уже є й не є симлінком: ' + ProfilePath;
      Exit;
    end;
  Dir := TargetDirOf(ProfilePath, Generation);
  if not BuildProfileDir(Dir, Root, Generation, Manifest.PackageIds, Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  Target := ExtractFileName(Dir);
  if not SwitchLink(ProfilePath, Target, Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  BazarSystemProfileActivate := True;
end;

end.
