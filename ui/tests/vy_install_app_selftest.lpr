{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_install_app: перетворення знімка обладнання в докази.

  Це те, що інсталятор показує людині перед записом. Якщо звіт названо
  свіжим, коли він застарілий, або профіль названо перевіреним, коли
  доказів немає, - людина ухвалює рішення на підставі неправди.

  Запуск: vy_install_app_selftest --selftest }

program vy_install_app_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_install, vy_install_hw, vy_install_app;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  Check('немає звіту - не показано', not Ev.ReportPresent, '');
  Check('немає звіту - не свіжий', not Ev.ReportFresh, '');

  Hw.Report := hrsStale;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('застарілий звіт - показано', Ev.ReportPresent, '');
  Check('застарілий звіт - не свіжий', not Ev.ReportFresh, '');

  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('свіжий звіт - показано', Ev.ReportPresent, '');
  Check('свіжий звіт - свіжий', Ev.ReportFresh, '');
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
  Check('ідентифікатор звіту перенесено', Ev.ReportId = 'r-42', Ev.ReportId);
  Check('версія схеми перенесена', Ev.ReportSchemaVersion = '1.0',
    Ev.ReportSchemaVersion);
end;

procedure TestProfileStates;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Профіль не обрано - жодних інших станів. }
  Hw := FreshSnap;
  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('без профілю не обрано', not Ev.ProfileSelected, '');
  Check('без профілю стан ipsNoProfile', Ev.ProfileState = ipsNoProfile,
    IntToStr(Ord(Ev.ProfileState)));

  { Профіль обрано, але доказів немає. }
  Hw.ProfileSlug := 'h170';
  Hw.ProfileHasEvidence := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('профіль обрано', Ev.ProfileSelected, '');
  Check('без доказів стан ipsEvidenceMissing',
    Ev.ProfileState = ipsEvidenceMissing, IntToStr(Ord(Ev.ProfileState)));

  { Докази є, але не збігаються зі звітом. }
  Hw.ProfileHasEvidence := True;
  Hw.ProfileMatchesReport := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('не збігається стан ipsUnmatched', Ev.ProfileState = ipsUnmatched,
    IntToStr(Ord(Ev.ProfileState)));

  { Докази є й збігаються. }
  Hw.ProfileMatchesReport := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('збігається стан ipsValidated', Ev.ProfileState = ipsValidated,
    IntToStr(Ord(Ev.ProfileState)));
  Check('прапорець збігу перенесено', Ev.ProfileMatchesReport, '');
end;

procedure TestDiskAndPlan;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Диск не обрано - ідентичність не захоплено, план недоступний. }
  Hw := FreshSnap;
  Hw.Report := hrsFresh;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('без диска індекс -1', Ev.SelectedDiskIndex = -1,
    IntToStr(Ev.SelectedDiskIndex));
  Check('без диска ідентичності немає', not Ev.TargetIdentityCaptured, '');
  Check('план не показано', not Ev.PlanPreviewAvailable, '');
end;

procedure TestEmptySnapIsSafe;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  { Порожній знімок не має вигадувати доказів. }
  FillChar(Hw, SizeOf(Hw), 0);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('порожній знімок не дає свіжого звіту', not Ev.ReportFresh, '');
  Check('порожній знімок не дає профілю', not Ev.ProfileSelected, '');
  Check('порожній знімок не дає плану', not Ev.PlanPreviewAvailable, '');
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
