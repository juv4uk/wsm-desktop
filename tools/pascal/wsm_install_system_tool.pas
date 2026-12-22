{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Службовий вхід для перевірок і CI; людині встановлення показує вікно інсталятора. }
program wsm_install_system_tool;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, wsm_install_system;

procedure Step(const Name: string);
begin
  WriteLn('install.step=', Name);
end;

var
  Err: string;
begin
  if ParamCount <> 3 then
  begin
    WriteLn(StdErr, 'використання: wsm_install_system_tool ОБРАЗ BOOTX64.EFI kernel-x86_64');
    Halt(2);
  end;
  if not InstallSystemImage(ParamStr(1), ParamStr(2), ParamStr(3), InstallDiskMib, @Step, Err) then
  begin
    WriteLn(StdErr, 'install: ', Err);
    Halt(1);
  end;
  WriteLn('install=PASS');
end.
