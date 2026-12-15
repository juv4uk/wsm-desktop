{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка реального builder-а шести кроків інсталятора.

  Перевіряється саме TDialog/THwSnapshot/TInstallerEvidence, а не
  застаріла модель команд, яка не належить до поточного контракту.
}
program wsm_install_steps_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  vy_install_dlg;

var
  Failures: string;

begin
  if not InstallerDialogSelfTest(Failures) then
  begin
    WriteLn('FAIL: перевірка діалогу інсталятора');
    WriteLn(Failures);
    Halt(1);
  end;

  WriteLn('усі перевірки пройдено');
  WriteLn('WSM_INSTALL_STEPS_SELFTEST_OK');
end.
