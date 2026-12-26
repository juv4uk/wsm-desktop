{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Host-запис образу системи для вікна інсталятора (#1653, #1654).

  Лежить поза графом залежностей ядра, як vy_install_host. Бере готові
  BOOTX64.EFI і kernel-x86_64 з теки WSM_SYSTEM_DIR (або з kernel/ поруч зі
  збіркою) і пише новий файл wsm-system.img у домашній теці. Пристроїв не
  відкриває, наявних файлів не перезаписує.
}
unit vy_install_image_host;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

interface

{ Дає вікну інсталятора кнопку запису, якщо знайшлися файли системи. }
procedure InstallerHostBindImage;

implementation

uses
  SysUtils, wsm_install_system, vy_install_app;

var
  LoaderPath: string = '';
  KernelPath: string = '';

function WriteImage: string;
var
  Home, Target, Err: string;
  I: LongInt;
begin
  Home := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME'));
  Target := Home + 'wsm-system.img';
  I := 1;
  while FileExists(Target) and (I < 99) do
  begin
    Inc(I);
    Target := Home + 'wsm-system-' + IntToStr(I) + '.img';
  end;
  if InstallSystemImage(Target, LoaderPath, KernelPath, InstallDiskMib, nil, Err) then
    Result := 'Образ записано: ' + Target
  else
    Result := 'Образ не записано: ' + Err;
end;

function Found(const Loader, Kernel: string): Boolean;
begin
  Result := FileExists(Loader) and FileExists(Kernel);
  if Result then
  begin
    LoaderPath := Loader;
    KernelPath := Kernel;
  end;
end;

procedure InstallerHostBindImage;
var
  Dir: string;
begin
  Dir := GetEnvironmentVariable('WSM_SYSTEM_DIR');
  if Dir <> '' then
  begin
    Dir := IncludeTrailingPathDelimiter(Dir);
    if Found(Dir + 'BOOTX64.EFI', Dir + 'kernel-x86_64') then
      InstallerAppSetImageWriter(@WriteImage);
    Exit;
  end;
  Dir := ExtractFilePath(ParamStr(0)) + '../../kernel/';
  if Found(Dir + 'boot/BOOTX64.EFI', Dir + 'out/kernel-x86_64') then
    InstallerAppSetImageWriter(@WriteImage);
end;

end.
