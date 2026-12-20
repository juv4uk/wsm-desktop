{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка зн╕мка обладнання ╕ побудови д╕алогу.

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_install_hw_selftest --selftest
  ADR 0017. }

program vy_install_hw_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_install_hw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Синтетичн╕ машини ==');

  Hw := SyntheticVerified;
  Check('╓ зв╕т ╕ проф╕ль: зв╕т св╕жий', Hw.Report = hrsFresh);
  Check('╓ зв╕т ╕ проф╕ль: проф╕ль з доказами', Hw.ProfileHasEvidence);
  Check('╓ зв╕т ╕ проф╕ль: придатний диск ╓', HwUsableDiskCount(Hw) = 1);
  Check('╓ зв╕т ╕ проф╕ль: причина в╕дсутня', HwBlockReason(Hw) = '');

  Hw := SyntheticNoProfile;
  Check('без проф╕лю: проф╕ль не обрано', Hw.ProfileSlug = '');
  Check('без проф╕лю: зв╕т усе ще св╕жий', Hw.Report = hrsFresh);

  Hw := SyntheticNoReport;
  Check('без зв╕ту: стан "нема╓"', Hw.Report = hrsMissing);
  Check('без зв╕ту: дал╕ не можна', not HwAllowsProfile(Hw));
  Check('без зв╕ту: причина названа', Pos('нема╓', HwBlockReason(Hw)) > 0);
  Check('без зв╕ту: придатних диск╕в нуль', HwUsableDiskCount(Hw) = 0);
  Check('без зв╕ту: процесор не оц╕нено', Hw.CpuModel = '');
  Check('без зв╕ту: пам''ять не оц╕нено', Hw.MemoryMiB = 0);
  Check('без зв╕ту: прошивка не оц╕нено', Hw.Firmware = '');
  Check('без зв╕ту: список диск╕в порожн╕й', Length(Hw.Disks) = 0);
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('без зв╕ту: ц╕льовий перегляд недоступний',
    not InstallerStepAvailable(State, isTargetPreview));
  Check('без зв╕ту: причина видима',
    Pos('в╕дсутн╕й', InstallerStepDisabledReason(State, isTargetPreview)) > 0);

  Hw := SyntheticIdentityMismatch;
  Check('диск не зб╕га╓ться: придатних нуль', HwUsableDiskCount(Hw) = 0);
  Check('диск не зб╕га╓ться: обмеження названо',
    Length(Hw.KnownLimitations) > 0);
  Ev := MakeEv(Hw);
  Check('диск не зб╕га╓ться: ц╕ль заблокована',
    not InstallerStepAllowsNext(isTarget, Hw, Ev));

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Ev.SelectedDiskIndex := 1;
  Check('доказ ╕ншого ╕ндексу диска: ц╕ль заблокована',
    not InstallerStepAllowsNext(isTarget, Hw, Ev));

  WriteLn('== Провайдер ==');

  Prov := TStaticHwProvider.Create(SyntheticVerified);
  Hw := Prov.Snapshot;
  Check('провайдер в╕дда╓ зн╕мок', Hw.ReportId <> '');
  Prov.Free;

  WriteLn('== Правило "без доказ╕в - лише перегляд" ==');

  Hw := SyntheticNoProfile;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('без проф╕лю: Згода недосяжна',
    not InstallerStepAvailable(State, isConsentPreview));
  Check('без проф╕лю: причина названа',
    Pos('проф╕ль не обрано',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0);
  Check('без проф╕лю: зв╕т дозволя╓ перегляд обладнання',
    InstallerStepAllowsNext(isHardware, Hw, Ev));
  Check('без проф╕лю: перех╕д до проф╕лю заблоковано',
    not InstallerStepAllowsNext(isProfile, Hw, Ev));

  Hw := SyntheticVerified;
  Hw.ProfileHasEvidence := False;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('проф╕ль без доказ╕в: Згода недосяжна',
    not InstallerStepAvailable(State, isConsentPreview));
  Check('проф╕ль без доказ╕в: причина названа',
    Pos('evidence.json',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0);

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('проф╕ль ╕з доказами: Згода досяжна',
    InstallerStepAvailable(State, isConsentPreview));
  Check('проф╕ль ╕з доказами: report/profile identity приймаються',
    InstallerStepAllowsNext(isProfile, Hw, Ev));

  { Чужий report ID або schema version не можна повторно використати. }
  Ev.ReportId := 'other-report';
  Check('чужий report ID: перех╕д до обладнання заблокований',
    not InstallerStepAllowsNext(isHardware, Hw, Ev));
  Ev := MakeEv(Hw);
  Ev.ReportSchemaVersion := 'other-schema';
  Check('чужа schema version: перех╕д до обладнання заблокований',
    not InstallerStepAllowsNext(isHardware, Hw, Ev));

  WriteLn('== Побудова д╕алогу ==');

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
  Check('кожен крок: д╕алог непорожн╕й ╕ в межах 16', AllOk);

  { Безпечне значення за замовчуванням: Esc веде на "Скасувати". }
  N := InstallerBuildStep(Dlg, isHardware, Hw, Ev);
  Check('Esc веде на Скасувати', Dlg.CancelCmd = InstCmdCancel);

  { Крок "Обладнання" мусить показати стан зв╕ту. }
  Check('крок обладнання: елемент╕в достатньо', N >= 5);

  { Останн╕й крок не ма╓ "Дал╕". }
  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Check('п╕дсумок: дал╕ недоступне',
    not InstallerStepAllowsNext(isSummary, Hw, Ev));
  Check('п╕дсумок: причина названа',
    Pos('останн╕й', InstallerNextBlockReason(isSummary, Hw, Ev)) > 0);

  WriteLn('== Стор╕нки диск╕в ==');

  Hw := SyntheticVerified;
  Check('один диск - одна стор╕нка', InstallerDiskPageCount(Hw) = 1);
  SetLength(Hw.Disks, 0);
  Check('без диск╕в - нуль стор╕нок', InstallerDiskPageCount(Hw) = 0);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
