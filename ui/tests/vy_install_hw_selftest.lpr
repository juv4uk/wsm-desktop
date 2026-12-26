{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка знімка обладнання і побудови діалогу.

  Кожна перевірка ловить конкретну регресію: без виправлення вона
  червона, з виправленням зелена.

  Запуск: vy_install_hw_selftest --selftest
  ADR 0017. }

program vy_install_hw_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_install_dlg;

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

function MakeEv(const Snapshot: THwSnapshot): TInstallerEvidence;
begin
  Result := Default(TInstallerEvidence);
  InstallerEvidenceClear(Result);
  { Backend evidence мусить належати тому самому звіту, схемі,
    профілю та абсолютному індексу диска, що й апаратний знімок. }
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_install_hw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Синтетичні машини ==');

  Hw := SyntheticVerified;
  Check('є звіт і профіль: звіт свіжий', Hw.Report = hrsFresh, '');
  Check('є звіт і профіль: профіль з доказами', Hw.ProfileHasEvidence, '');
  Check('є звіт і профіль: придатний диск є', HwUsableDiskCount(Hw) = 1, '');
  Check('є звіт і профіль: причина відсутня', HwBlockReason(Hw) = '', '');

  Hw := SyntheticNoProfile;
  Check('без профілю: профіль не обрано', Hw.ProfileSlug = '', '');
  Check('без профілю: звіт усе ще свіжий', Hw.Report = hrsFresh, '');

  Hw := SyntheticNoReport;
  Check('без звіту: стан "немає"', Hw.Report = hrsMissing, '');
  Check('без звіту: далі не можна', not HwAllowsProfile(Hw), '');
  Check('без звіту: причина названа', Pos('немає', HwBlockReason(Hw)) > 0, '');
  Check('без звіту: придатних дисків нуль', HwUsableDiskCount(Hw) = 0, '');
  Check('без звіту: процесор не оцінено', Hw.CpuModel = '', '');
  Check('без звіту: пам''ять не оцінено', Hw.MemoryMiB = 0, '');
  Check('без звіту: прошивка не оцінено', Hw.Firmware = '', '');
  Check('без звіту: список дисків порожній', Length(Hw.Disks) = 0, '');
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('без звіту: цільовий перегляд недоступний',
    not InstallerStepAvailable(State, isTargetPreview), '');
  Check('без звіту: причина видима',
    Pos('відсутній', InstallerStepDisabledReason(State, isTargetPreview)) > 0, '');

  Hw := SyntheticIdentityMismatch;
  Check('диск не збігається: придатних нуль', HwUsableDiskCount(Hw) = 0, '');
  Check('диск не збігається: обмеження названо',
    Length(Hw.KnownLimitations) > 0, '');
  Ev := MakeEv(Hw);
  Check('диск не збігається: ціль заблокована',
    not InstallerStepAllowsNext(isTarget, Hw, Ev), '');

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Ev.SelectedDiskIndex := 1;
  Check('доказ іншого індексу диска: ціль заблокована',
    not InstallerStepAllowsNext(isTarget, Hw, Ev), '');

  WriteLn('== Провайдер ==');

  Prov := TStaticHwProvider.Create(SyntheticVerified);
  Hw := Prov.Snapshot;
  Check('провайдер віддає знімок', Hw.ReportId <> '', '');
  Prov.Free;

  WriteLn('== Правило "без доказів - лише перегляд" ==');

  Hw := SyntheticNoProfile;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('без профілю: Згода недосяжна',
    not InstallerStepAvailable(State, isConsentPreview), '');
  Check('без профілю: причина названа',
    Pos('профіль не обрано',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0, '');
  Check('без профілю: звіт дозволяє перегляд обладнання',
    InstallerStepAllowsNext(isHardware, Hw, Ev), '');
  Check('без профілю: перехід до профілю заблоковано',
    not InstallerStepAllowsNext(isProfile, Hw, Ev), '');

  Hw := SyntheticVerified;
  Hw.ProfileHasEvidence := False;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('профіль без доказів: Згода недосяжна',
    not InstallerStepAvailable(State, isConsentPreview), '');
  Check('профіль без доказів: причина названа',
    Pos('evidence.json',
      InstallerStepDisabledReason(State, isConsentPreview)) > 0, '');

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  InstallerInit(State, Ev);
  Check('профіль із доказами: Згода досяжна',
    InstallerStepAvailable(State, isConsentPreview), '');
  Check('профіль із доказами: report/profile identity приймаються',
    InstallerStepAllowsNext(isProfile, Hw, Ev), '');

  { Чужий report ID або schema version не можна повторно використати. }
  Ev.ReportId := 'other-report';
  Check('чужий report ID: перехід до обладнання заблокований',
    not InstallerStepAllowsNext(isHardware, Hw, Ev), '');
  Ev := MakeEv(Hw);
  Ev.ReportSchemaVersion := 'other-schema';
  Check('чужа schema version: перехід до обладнання заблокований',
    not InstallerStepAllowsNext(isHardware, Hw, Ev), '');

  WriteLn('== Побудова діалогу ==');

  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);

  { Кожен крок мусить дати непорожній діалог і вкластися в ліміт. }
  AllOk := True;
  for Step := Low(TInstallerStep) to High(TInstallerStep) do
  begin
    N := InstallerBuildStep(Dlg, Step, Hw, Ev);
    if (N <= 0) or (Dlg.Count > 16) or (Dlg.Count < 1) then
      AllOk := False;
  end;
  Check('кожен крок: діалог непорожній і в межах 16', AllOk, '');

  { Безпечне значення за замовчуванням: Esc веде на "Скасувати". }
  N := InstallerBuildStep(Dlg, isHardware, Hw, Ev);
  Check('Esc веде на Скасувати', Dlg.CancelCmd = InstCmdCancel, '');

  { Крок "Обладнання" мусить показати стан звіту. }
  Check('крок обладнання: елементів достатньо', N >= 5, '');

  { Останній крок не має "Далі". }
  Hw := SyntheticVerified;
  Ev := MakeEv(Hw);
  Check('підсумок: далі недоступне',
    not InstallerStepAllowsNext(isSummary, Hw, Ev), '');
  Check('підсумок: причина названа',
    Pos('останній', InstallerNextBlockReason(isSummary, Hw, Ev)) > 0, '');

  WriteLn('== Сторінки дисків ==');

  Hw := SyntheticVerified;
  Check('один диск - одна сторінка', InstallerDiskPageCount(Hw) = 1, '');
  SetLength(Hw.Disks, 0);
  Check('без дисків - нуль сторінок', InstallerDiskPageCount(Hw) = 0, '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
