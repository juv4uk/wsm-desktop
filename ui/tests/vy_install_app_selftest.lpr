{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_app: перетворення зн╕мка обладнання в докази.

  Це те, що ╕нсталятор показу╓ людин╕ перед записом. Якщо зв╕т названо
  св╕жим, коли в╕н застар╕лий, або проф╕ль названо перев╕реним, коли
  доказ╕в нема╓, - людина ухвалю╓ р╕шення на п╕дстав╕ неправди.

  Запуск: vy_install_app_selftest --selftest }

program vy_install_app_selftest;

{$mode objfpc}{$H+}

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
  Check(#$CE#$C5#$CD#$C1#$A4' '#$DA#$D7#$A6#$D4#$D5' - '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'', not Ev.ReportPresent);
  Check(#$CE#$C5#$CD#$C1#$A4' '#$DA#$D7#$A6#$D4#$D5' - '#$CE#$C5' '#$D3#$D7#$A6#$D6#$C9#$CA'', not Ev.ReportFresh);

  Hw.Report := hrsStale;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DA#$D7#$A6#$D4' - '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'', Ev.ReportPresent);
  Check(#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DA#$D7#$A6#$D4' - '#$CE#$C5' '#$D3#$D7#$A6#$D6#$C9#$CA'', not Ev.ReportFresh);

  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$D3#$D7#$A6#$D6#$C9#$CA' '#$DA#$D7#$A6#$D4' - '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'', Ev.ReportPresent);
  Check(#$D3#$D7#$A6#$D6#$C9#$CA' '#$DA#$D7#$A6#$D4' - '#$D3#$D7#$A6#$D6#$C9#$CA'', Ev.ReportFresh);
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
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$D7#$A6#$D4#$D5' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CF'', Ev.ReportId = 'r-42', Ev.ReportId);
  Check(#$D7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$C1'', Ev.ReportSchemaVersion = '1.0',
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
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'', not Ev.ProfileSelected);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$D3#$D4#$C1#$CE' ipsNoProfile', Ev.ProfileState = ipsNoProfile,
    IntToStr(Ord(Ev.ProfileState)));

  { Проф╕ль обрано, але доказ╕в нема╓. }
  Hw.ProfileSlug := 'h170';
  Hw.ProfileHasEvidence := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CF#$C2#$D2#$C1#$CE#$CF'', Ev.ProfileSelected);
  Check(#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$D3#$D4#$C1#$CE' ipsEvidenceMissing',
    Ev.ProfileState = ipsEvidenceMissing, IntToStr(Ord(Ev.ProfileState)));

  { Докази ╓, але не зб╕гаються з╕ зв╕том. }
  Hw.ProfileHasEvidence := True;
  Hw.ProfileMatchesReport := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D3#$D4#$C1#$CE' ipsUnmatched', Ev.ProfileState = ipsUnmatched,
    IntToStr(Ord(Ev.ProfileState)));

  { Докази ╓ й зб╕гаються. }
  Hw.ProfileMatchesReport := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D3#$D4#$C1#$CE' ipsValidated', Ev.ProfileState = ipsValidated,
    IntToStr(Ord(Ev.ProfileState)));
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$DA#$C2#$A6#$C7#$D5' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CF'', Ev.ProfileMatchesReport);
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
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3' -1', Ev.SelectedDiskIndex = -1,
    IntToStr(Ev.SelectedDiskIndex));
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$C1' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$CF#$D3#$D4#$A6' '#$CE#$C5#$CD#$C1#$A4'', not Ev.TargetIdentityCaptured);
  Check(#$D0#$CC#$C1#$CE' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'', not Ev.PlanPreviewAvailable);
end;

procedure TestEmptySnapIsSafe;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Порожн╕й зн╕мок не ма╓ вигадувати доказ╕в. }
  FillChar(Hw, SizeOf(Hw), 0);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$CE#$C5' '#$C4#$C1#$A4' '#$D3#$D7#$A6#$D6#$CF#$C7#$CF' '#$DA#$D7#$A6#$D4#$D5'', not Ev.ReportFresh);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$CE#$C5' '#$C4#$C1#$A4' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'', not Ev.ProfileSelected);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$CE#$C5' '#$C4#$C1#$A4' '#$D0#$CC#$C1#$CE#$D5'', not Ev.PlanPreviewAvailable);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_app_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_app: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestReportStates;
  TestReportFields;
  TestProfileStates;
  TestDiskAndPlan;
  TestEmptySnapIsSafe;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
