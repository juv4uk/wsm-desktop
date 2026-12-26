{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє саме зареєстровані WideString callbacks після wsm.rtlboot initialization. }

program wsm_rtlboot_wide_callbacks_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$J-}{$CODEPAGE UTF8}

uses
  wsm.rtlboot;

var
  Manager: TUnicodeStringManager;
  Sample, UpperResult, LowerResult: WideString;

begin
  GetWideStringManager(Manager);
  if not Assigned(Manager.UpperWideStringProc) then
  begin
    WriteLn('FAIL: UpperWideStringProc is not registered');
    Halt(1);
  end;
  if not Assigned(Manager.LowerWideStringProc) then
  begin
    WriteLn('FAIL: LowerWideStringProc is not registered');
    Halt(1);
  end;

  Sample := 'aZbY';
  UpperResult := Manager.UpperWideStringProc(Sample);
  if UpperResult <> 'AZBY' then
  begin
    WriteLn('FAIL: wide uppercase callback changed its behavior');
    Halt(1);
  end;

  LowerResult := Manager.LowerWideStringProc(Sample);
  if LowerResult <> 'azby' then
  begin
    WriteLn('FAIL: wide lowercase callback changed its behavior');
    Halt(1);
  end;

  WriteLn('PASS: registered WideString upper/lower callbacks');
end.
