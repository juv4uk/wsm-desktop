{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Інсталятор як програма столу Вишні (ADR 0017): іконка «Інсталятор» відкриває вікно з кроками.

  Лише показ: знімок обладнання береться з /sys (vy_install_host), звіту й профілю немає, тож
  інсталятор чесно зупиняється на кроці «Обладнання». Нічого не пишеться на диск.
  Сесія одна й статична: адреса її діалогу має лишатися стабільною, доки вікно існує.
}
unit vy_install_app;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm;

const
  AppInstaller = 6;   { номер програми в TWm.Apps }

{ Відкриває вікно інсталятора (або виносить наперед, якщо воно вже є). }
procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
{ Команда меню програми, узята з WmTakeAppCmd; False, якщо вона не для інсталятора. }
function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
{ Кнопки діалогу; викликається після кожної події. }
procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_install, vy_install_hw, vy_install_host, vy_install_shell;

var
  Sess: TInstallerShellSession;
  Ready: Boolean = False;

procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
var
  Evidence: TInstallerEvidence;
  Provider: THostHwProvider;
begin
  if Ready and Sess.Attached and (WmFindApp(Wm, AppInstaller) >= 0) then
  begin
    WmRaiseApp(Wm, AppInstaller, Damage);
    Exit;
  end;
  InstallerEvidenceClear(Evidence);
  InstallerShellInit(Sess, Evidence);
  Provider := THostHwProvider.Create;
  try
    InstallerShellSetHardwareFromProvider(Sess, Provider);
  finally
    Provider.Free;
  end;
  Ready := InstallerShellAttach(Wm, Sess, AppInstaller, Damage);
end;

function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
begin
  Result := Ready and (App = AppInstaller) and
    InstallerShellDispatchAppCommand(Wm, Sess, App, Cmd, Damage);
end;

procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);
begin
  if not Ready then
    Exit;
  if WmFindApp(Wm, AppInstaller) < 0 then
  begin
    Sess.Attached := False;
    Ready := False;
    Exit;
  end;
  InstallerShellConsumeDialogResult(Wm, Sess, Damage);
end;

end.
