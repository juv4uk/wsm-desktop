{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Встановлення системи на диск-образ (#1653): GPT, на ESP наш завантажувач і
  ядро, у другому розділі «Комора» зі станом системи. Ядро з такого диска
  завантажується саме і пам'ятає налаштування.

  Ціль лише новий звичайний файл: пристрої відхиляє wsm_gpt_image, наявний
  файл не перезаписується. Кожен записаний шар читається назад і звіряється
  тими модулями, що його писали.
}
unit wsm_install_system;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

const
  InstallDiskMib = 256;    { типовий розмір диска }
  InstallEspMib = 64;      { FAT32 потребує щонайменше ~33 МіБ }

{ Loader і Kernel: готові BOOTX64.EFI та kernel-x86_64. Progress отримує назву
  кроку перед його виконанням (може бути nil). Після відмови образу нема. }
type
  TInstallProgress = procedure(const Step: string);

function InstallSystemImage(const Target, Loader, Kernel: string; DiskMib: LongInt;
  Progress: TInstallProgress; out Err: string): Boolean;

implementation

uses
  SysUtils, Classes, wsm_sha256, wsm_gpt_image, wsm_fat32, wsm_esp_image,
  wsm_komora_write, wsm_komora_image;

procedure Say(Progress: TInstallProgress; const Step: string);
begin
  if Assigned(Progress) then
    Progress(Step);
end;

{ Порожній стан: пакет wsm.state з файлом boots=0, як у make-state. }
function WriteState(const Target, Seed: string; out Err: string): Boolean;
var
  Pkgs: TKwPackages;
  Place: TKomoraPlace;
  Name, Dir: string;
  F: TFileStream;
  Zero: AnsiChar;
begin
  Result := False;
  Name := 'wsm.state';
  Pkgs := nil;
  SetLength(Pkgs, 1);
  Sha256Buf(@Name[1], Length(Name), Pkgs[0].Key);
  Dir := Target + '.state';
  if not ForceDirectories(Dir) then
  begin
    Err := 'не створити тимчасову теку ' + Dir;
    Exit;
  end;
  try
    F := TFileStream.Create(Dir + '/boots', fmCreate);
    try
      Zero := '0';
      F.WriteBuffer(Zero, 1);
    finally
      F.Free;
    end;
    Pkgs[0].Dir := Dir;
    Result := KomoraPopulate(Target, Seed, Pkgs, Place, Err);
  finally
    DeleteFile(Dir + '/boots');
    RemoveDir(Dir);
  end;
end;

function InstallSystemImage(const Target, Loader, Kernel: string; DiskMib: LongInt;
  Progress: TInstallProgress; out Err: string): Boolean;
var
  Entries: TGptEntries;
  Sources: TFatSources;
  Seed: string;
  Size: Int64;
begin
  Result := False;
  Err := '';
  if (Target = '') or FileExists(Target) or DirectoryExists(Target) then
  begin
    Err := 'ціль уже існує, нічого не перезаписую: ' + Target;
    Exit;
  end;
  if not FileExists(Loader) then
  begin
    Err := 'нема завантажувача: ' + Loader;
    Exit;
  end;
  if not FileExists(Kernel) then
  begin
    Err := 'нема ядра: ' + Kernel;
    Exit;
  end;
  Size := Int64(DiskMib) * 1024 * 1024;
  Seed := 'wsm-installed';
  try
    Say(Progress, 'розділи диска');
    if not GptDefaultLayout(Size, InstallEspMib, Seed, Entries, Err) then
      Exit;
    if not GptWriteImage(Target, Size, Seed, Entries, Err) then
      Exit;
    Say(Progress, 'завантажувач і ядро');
    Sources := nil;
    SetLength(Sources, 2);
    Sources[0].Path := 'EFI/BOOT/BOOTX64.EFI';
    Sources[0].SourceFile := Loader;
    Sources[1].Path := 'kernel-x86_64';
    Sources[1].SourceFile := Kernel;
    if EspPopulate(Target, Seed, Sources, Err) then
    begin
      Say(Progress, 'Комора зі станом системи');
      Result := WriteState(Target, Seed, Err);
    end;
  except
    on E: Exception do
      Err := E.Message;
  end;
  if (not Result) and FileExists(Target) then
    DeleteFile(Target);
end;

end.
