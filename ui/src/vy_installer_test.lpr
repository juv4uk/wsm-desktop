{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Тест інсталятора: ловить регресію доступності дій. }
program vy_installer_test;

{$MODE OBJFPC}{$H+}

uses
  SysUtils, vy_installer;

begin
  if ParamCount > 0 then
    if ParamStr(1) = '--selftest' then
    begin
      Halt(SelfTest);
    end;
  WriteLn('usage: vy_installer_test --selftest');
  Halt(2);
end.
