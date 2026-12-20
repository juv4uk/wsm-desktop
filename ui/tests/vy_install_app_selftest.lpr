{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_app: перетворення зн╕мка обладнання в докази.

  Це те, що ╕нсталятор показу╓ людин╕ перед записом. Якщо зв╕т названо
  св╕жим, коли в╕н застар╕лий, або проф╕ль названо перев╕реним, коли
  доказ╕в нема╓, - людина ухвалю╓ р╕шення на п╕дстав╕ неправди.

  Запуск: vy_install_app_selftest --selftest }

program vy_install_app_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_install, vy_install_hw, vy_install_app;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function FreshSnap: THwSnapshot;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Report := hrsMissing;
  Result.SelectedDiskIndex := -1;
end;

procedure TestReportStates;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Hw := FreshSnap;
  Hw.Report := hrsMissing;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('нема╓ зв╕ту - не показано', not Ev.ReportPresent);
  Check('нема╓ зв╕ту - не св╕жий', not Ev.ReportFresh);

  Hw.Report := hrsStale;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('застар╕лий зв╕т - показано', Ev.ReportPresent);
  Check('застар╕лий зв╕т - не св╕жий', not Ev.ReportFresh);

  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('св╕жий зв╕т - показано', Ev.ReportPresent);
  Check('св╕жий зв╕т - св╕жий', Ev.ReportFresh);
end;

procedure TestReportFields;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Hw := FreshSnap;
  Hw.Report := hrsFresh;
  Hw.ReportId := 'r-42';
  Hw.SchemaVersion := '1.0';
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('╕дентиф╕катор зв╕ту перенесено', Ev.ReportId = 'r-42', Ev.ReportId);
  Check('верс╕я схеми перенесена', Ev.ReportSchemaVersion = '1.0',
    Ev.ReportSchemaVersion);
end;

procedure TestProfileStates;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Проф╕ль не обрано - жодних ╕нших стан╕в. }
  Hw := FreshSnap;
  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('без проф╕лю не обрано', not Ev.ProfileSelected);
  Check('без проф╕лю стан ipsNoProfile', Ev.ProfileState = ipsNoProfile,
    IntToStr(Ord(Ev.ProfileState)));

  { Проф╕ль обрано, але доказ╕в нема╓. }
  Hw.ProfileSlug := 'h170';
  Hw.ProfileHasEvidence := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('проф╕ль обрано', Ev.ProfileSelected);
  Check('без доказ╕в стан ipsEvidenceMissing',
    Ev.ProfileState = ipsEvidenceMissing, IntToStr(Ord(Ev.ProfileState)));

  { Докази ╓, але не зб╕гаються з╕ зв╕том. }
  Hw.ProfileHasEvidence := True;
  Hw.ProfileMatchesReport := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('не зб╕га╓ться стан ipsUnmatched', Ev.ProfileState = ipsUnmatched,
    IntToStr(Ord(Ev.ProfileState)));

  { Докази ╓ й зб╕гаються. }
  Hw.ProfileMatchesReport := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('зб╕га╓ться стан ipsValidated', Ev.ProfileState = ipsValidated,
    IntToStr(Ord(Ev.ProfileState)));
  Check('прапорець зб╕гу перенесено', Ev.ProfileMatchesReport);
end;

procedure TestDiskAndPlan;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Диск не обрано - ╕дентичн╕сть не захоплено, план недоступний. }
  Hw := FreshSnap;
  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('без диска ╕ндекс -1', Ev.SelectedDiskIndex = -1,
    IntToStr(Ev.SelectedDiskIndex));
  Check('без диска ╕дентичност╕ нема╓', not Ev.TargetIdentityCaptured);
  Check('план не показано', not Ev.PlanPreviewAvailable);
end;

procedure TestEmptySnapIsSafe;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Порожн╕й зн╕мок не ма╓ вигадувати доказ╕в. }
  FillChar(Hw, SizeOf(Hw), 0);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('порожн╕й зн╕мок не да╓ св╕жого зв╕ту', not Ev.ReportFresh);
  Check('порожн╕й зн╕мок не да╓ проф╕лю', not Ev.ProfileSelected);
  Check('порожн╕й зн╕мок не да╓ плану', not Ev.PlanPreviewAvailable);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_app_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_app: самотест');
  TestReportStates;
  TestReportFields;
  TestProfileStates;
  TestDiskAndPlan;
  TestEmptySnapIsSafe;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
