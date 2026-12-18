{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка зн╕мка обладнання ╕ побудови д╕алогу.

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_install_hw_selftest --selftest
  ADR 0017. }

program vy_install_hw_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_install_dlg;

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

function MakeEv(const Snapshot: THwSnapshot): TInstallerEvidence;
begin
  InstallerEvidenceClear(Result);
  { Backend evidence мусить належати тому самому зв╕ту, схем╕,
    проф╕лю та абсолютному ╕ндексу диска, що й апаратний зн╕мок. }
  Result.ReportPresent := Snapshot.Report <> hrsMissing;
  Result.ReportFresh := Snapshot.Report = hrsFresh;
  Result.ReportId := Snapshot.ReportId;
  Result.ReportSchemaVersion := Snapshot.SchemaVersion;
  Result.ProfileSelected := Trim(Snapshot.ProfileSlug) <> '';
  Result.ProfileSlug := Snapshot.ProfileSlug;
  Result.ProfileMatchesReport := Snapshot.ProfileMatchesReport;
  if not Result.ProfileSelected then
    Result.ProfileState := ipsNoProfile
  else if not Snapshot.ProfileHasEvidence then
    Result.ProfileState := ipsEvidenceMissing
  else if not Snapshot.ProfileMatchesReport then
    Result.ProfileState := ipsUnmatched
  else
    Result.ProfileState := ipsValidated;
  Result.SelectedDiskIndex := Snapshot.SelectedDiskIndex;
  Result.TargetIdentityCaptured := HwSelectedDiskAvailable(Snapshot);
  Result.PlanPreviewAvailable := Snapshot.ProfileHasEvidence
    and Snapshot.ProfileMatchesReport and Result.TargetIdentityCaptured;
  Result.PlanDigest := 'synthetic-plan-digest';
  Result.ConsentStepIndex := 1;
  Result.ConsentStepPurpose := 'synthetic consent preview';
  Result.ConsentStepDigest := 'synthetic-consent-digest';
  Result.JournalAvailable := True;
end;

var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
  State: TInstallerState;
  Dlg: TDialog;
  Prov: THwProvider;
  N: LongInt;
  Step: TInstallerStep;
  AllOk: Boolean;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_install_hw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$CD#$C1#$DB#$C9#$CE#$C9' ==');

  Hw := SyntheticVerified;
  Check(#$A4' '#$DA#$D7#$A6#$D4' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$DA#$D7#$A6#$D4' '#$D3#$D7#$A6#$D6#$C9#$CA'', Hw.Report = hrsFresh);
  Check(#$A4' '#$DA#$D7#$A6#$D4' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9'', Hw.ProfileHasEvidence);
  Check(#$A4' '#$DA#$D7#$A6#$D4' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$A4'', HwUsableDiskCount(Hw) = 1);
  Check(#$A4' '#$DA#$D7#$A6#$D4' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D1'', HwBlockReason(Hw) = '');

  Hw := SyntheticNoProfile;
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'', Hw.ProfileSlug = '');
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$DA#$D7#$A6#$D4' '#$D5#$D3#$C5' '#$DD#$C5' '#$D3#$D7#$A6#$D6#$C9#$CA'', Hw.Report = hrsFresh);

  Hw := SyntheticNoReport;
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D3#$D4#$C1#$CE' "'#$CE#$C5#$CD#$C1#$A4'"', Hw.Report = hrsMissing);
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$C4#$C1#$CC#$A6' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1'', not HwAllowsProfile(Hw));
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'', Pos(#$CE#$C5#$CD#$C1#$A4'', HwBlockReason(Hw)) > 0);
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$C8' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$D5#$CC#$D8'', HwUsableDiskCount(Hw) = 0);
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'', Hw.CpuModel = '');
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'', Hw.MemoryMiB = 0);
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'', Hw.Firmware = '');
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', Length(Hw.Disks) = 0);
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$C3#$A6#$CC#$D8#$CF#$D7#$C9#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'',
    not InstallerStepAvailable(State, isTargetPreview));
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7#$C9#$C4#$C9#$CD#$C1'',
    Pos(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'', InstallerStepDisabledReason(State, isTargetPreview)) > 0);

  Hw := SyntheticIdentityMismatch;
  Check(#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1': '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$C8' '#$CE#$D5#$CC#$D8'', HwUsableDiskCount(Hw) = 0);
  Check(#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1': '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1#$CE#$CF'',
    Length(Hw.KnownLimitations) > 0);
  Ev := MakeEv(Hw);
  Check(#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1': '#$C3#$A6#$CC#$D8' '#$DA#$C1#$C2#$CC#$CF#$CB#$CF#$D7#$C1#$CE#$C1'',
    not InstallerStepAllowsNext(isTarget, Hw, Ev));

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Ev.SelectedDiskIndex := 1;
  Check(#$C4#$CF#$CB#$C1#$DA' '#$A6#$CE#$DB#$CF#$C7#$CF' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5' '#$C4#$C9#$D3#$CB#$C1': '#$C3#$A6#$CC#$D8' '#$DA#$C1#$C2#$CC#$CF#$CB#$CF#$D7#$C1#$CE#$C1'',
    not InstallerStepAllowsNext(isTarget, Hw, Ev));

  WriteLn('== '#$F0#$D2#$CF#$D7#$C1#$CA#$C4#$C5#$D2' ==');

  Prov := TStaticHwProvider.Create(SyntheticVerified);
  Hw := Prov.Snapshot;
  Check(#$D0#$D2#$CF#$D7#$C1#$CA#$C4#$C5#$D2' '#$D7#$A6#$C4#$C4#$C1#$A4' '#$DA#$CE#$A6#$CD#$CF#$CB'', Hw.ReportId <> '');
  Prov.Free;

  WriteLn('== '#$F0#$D2#$C1#$D7#$C9#$CC#$CF' "'#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' - '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'" ==');

  Hw := SyntheticNoProfile;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$FA#$C7#$CF#$C4#$C1' '#$CE#$C5#$C4#$CF#$D3#$D1#$D6#$CE#$C1'',
    not InstallerStepAvailable(State, isConsentPreview));
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'',
    Pos(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$DA#$D7#$A6#$D4' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'',
    InstallerStepAllowsNext(isHardware, Hw, Ev));
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$C4#$CF' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$DA#$C1#$C2#$CC#$CF#$CB#$CF#$D7#$C1#$CE#$CF'',
    not InstallerStepAllowsNext(isProfile, Hw, Ev));

  Hw := SyntheticVerified;
  Hw.ProfileHasEvidence := False;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7': '#$FA#$C7#$CF#$C4#$C1' '#$CE#$C5#$C4#$CF#$D3#$D1#$D6#$CE#$C1'',
    not InstallerStepAvailable(State, isConsentPreview));
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'',
    Pos('evidence.json',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0);

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$A6#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9': '#$FA#$C7#$CF#$C4#$C1' '#$C4#$CF#$D3#$D1#$D6#$CE#$C1'',
    InstallerStepAvailable(State, isConsentPreview));
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$A6#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9': report/profile identity '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'',
    InstallerStepAllowsNext(isProfile, Hw, Ev));

  { Чужий report ID або schema version не можна повторно використати. }
  Ev.ReportId := 'other-report';
  Check(#$DE#$D5#$D6#$C9#$CA' report ID: '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$C4#$CF' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$DA#$C1#$C2#$CC#$CF#$CB#$CF#$D7#$C1#$CE#$C9#$CA'',
    not InstallerStepAllowsNext(isHardware, Hw, Ev));
  Ev := MakeEv(Hw);
  Ev.ReportSchemaVersion := 'other-schema';
  Check(#$DE#$D5#$D6#$C1' schema version: '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$C4#$CF' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$DA#$C1#$C2#$CC#$CF#$CB#$CF#$D7#$C1#$CE#$C9#$CA'',
    not InstallerStepAllowsNext(isHardware, Hw, Ev));

  WriteLn('== '#$F0#$CF#$C2#$D5#$C4#$CF#$D7#$C1' '#$C4#$A6#$C1#$CC#$CF#$C7#$D5' ==');

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);

  { Кожен крок мусить дати непорожн╕й д╕алог ╕ вкластися в л╕м╕т. }
  AllOk := True;
  for Step := Low(TInstallerStep) to High(TInstallerStep) do
  begin
    N := InstallerBuildStep(Dlg, Step, Hw, Ev);
    if (N <= 0) or (Dlg.Count > 16) or (Dlg.Count < 1) then
      AllOk := False;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$CB#$D2#$CF#$CB': '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$A6' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 16', AllOk);

  { Безпечне значення за замовчуванням: Esc веде на "Скасувати". }
  N := InstallerBuildStep(Dlg, isHardware, Hw, Ev);
  Check('Esc '#$D7#$C5#$C4#$C5' '#$CE#$C1' '#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', Dlg.CancelCmd = InstCmdCancel);

  { Крок "Обладнання" мусить показати стан зв╕ту. }
  Check(#$CB#$D2#$CF#$CB' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7' '#$C4#$CF#$D3#$D4#$C1#$D4#$CE#$D8#$CF'', N >= 5);

  { Останн╕й крок не ма╓ "Дал╕". }
  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$C4#$C1#$CC#$A6' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5'',
    not InstallerStepAllowsNext(isSummary, Hw, Ev));
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'',
    Pos(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA'', InstallerNextBlockReason(isSummary, Hw, Ev)) > 0);

  WriteLn('== '#$F3#$D4#$CF#$D2#$A6#$CE#$CB#$C9' '#$C4#$C9#$D3#$CB#$A6#$D7' ==');

  Hw := SyntheticVerified;
  Check(#$CF#$C4#$C9#$CE' '#$C4#$C9#$D3#$CB' - '#$CF#$C4#$CE#$C1' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1'', InstallerDiskPageCount(Hw) = 1);
  SetLength(Hw.Disks, 0);
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7' - '#$CE#$D5#$CC#$D8' '#$D3#$D4#$CF#$D2#$A6#$CE#$CF#$CB'', InstallerDiskPageCount(Hw) = 0);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
