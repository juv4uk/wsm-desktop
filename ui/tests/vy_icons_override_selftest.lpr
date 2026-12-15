{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє фактичне підключення двох user override-матриць у vy_icons. }
program vy_icons_override_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_icons;

procedure Check(const Condition: Boolean; const LabelText: string);
begin
  if not Condition then
  begin
    WriteLn(StdErr, 'FAIL: ', LabelText);
    Halt(1);
  end;
  WriteLn('PASS: ', LabelText);
end;

begin
  Check(IconStyleApply(0), 'плаский стиль доступний');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'плаский override малює всі 1024 пікселі');

  Check(IconStyleApply(1), 'змішаний стиль доступний');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'змішаний override малює всі 1024 пікселі');

  WriteLn('vy_icons override selftest: OK');
end.
