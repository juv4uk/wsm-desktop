{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Самоперевірка знімка обладнання і побудови діалогу.

  Кожна перевірка ловить конкретну регресію: без виправлення вона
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

function MakeEv(const Slug: string; Verified: Boolean): TInstallerEvidence;
begin
  Result.ReportPresent := True;
  Result.ReportFresh := True;
  Result.ProfileSelected := Slug <> '';
  if Verified then
    Result.ProfileState := ipsValidated
  else if Slug = '' then
    Result.ProfileState := ipsNoProfile
  else
    Result.ProfileState := ipsEvidenceMissing;
  Result.ProfileMatchesReport := Verified;
  Result.PlanPreviewAvailable := True;
  Result.JournalAvailable := True;
  Result.ProfileSlug := Slug;
end;

var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
  Dlg: TDialog;
  Prov: THwProvider;
  N, i: LongInt;
  Step: TInstallerStep;
  AllOk: Boolean;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_install_hw_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Синтетичні машини ==');

  Hw := SyntheticVerified;
  Check('є звіт і профіль: звіт свіжий', Hw.Report = hrsFresh);
  Check('є звіт і профіль: профіль з доказами', Hw.ProfileHasEvidence);
  Check('є звіт і профіль: придатний диск є', HwUsableDiskCount(Hw) = 1);
  Check('є звіт і профіль: причина відсутня', HwBlockReason(Hw) = '');

  Hw := SyntheticNoProfile;
  Check('без профілю: профіль не обрано', Hw.ProfileSlug = '');
  Check('без профілю: звіт усе ще свіжий', Hw.Report = hrsFresh);

  Hw := SyntheticNoReport;
  Check('без звіту: стан «немає»', Hw.Report = hrsMissing);
  Check('без звіту: далі не можна', not HwAllowsProfile(Hw));
  Check('без звіту: причина названа', Pos('немає', HwBlockReason(Hw)) > 0);
  Check('без звіту: придатних дисків нуль', HwUsableDiskCount(Hw) = 0);

  Hw := SyntheticIdentityMismatch;
  Check('диск не збігається: придатних нуль', HwUsableDiskCount(Hw) = 0);
  Check('диск не збігається: обмеження названо',
    Length(Hw.KnownLimitations) > 0);

  WriteLn('== Провайдер ==');

  Prov := TStaticHwProvider.Create(SyntheticVerified);
  Check('провайдер віддає знімок', Prov.Snapshot.ReportId <> '');
  Prov.Free;

  WriteLn('== Правило «без доказів — лише перегляд» ==');

  Hw := SyntheticVerified;

  Ev := MakeEv('', False);
  Check('без профілю: Згода недосяжна',
    not InstallerStepAllowsNext(isConsentPreview, Hw, Ev));
  Check('без профілю: причина названа',
    Pos('не обрано', InstallerNextBlockReason(isConsentPreview, Hw, Ev)) > 0);

  Ev := MakeEv('synthetic/verified', False);
  Check('профіль без доказів: Згода недосяжна',
    not InstallerStepAllowsNext(isConsentPreview, Hw, Ev));
  Check('профіль без доказів: причина названа',
    Pos('без доказів', InstallerNextBlockReason(isConsentPreview, Hw, Ev)) > 0);

  Ev := MakeEv('synthetic/verified', True);
  Check('профіль із доказами: Згода досяжна',
    InstallerStepAllowsNext(isConsentPreview, Hw, Ev));

  WriteLn('== Побудова діалогу ==');

  Ev := MakeEv('synthetic/verified', True);

  { Кожен крок мусить дати непорожній діалог і вкластися в ліміт. }
  AllOk := True;
  for Step := Low(TInstallerStep) to High(TInstallerStep) do
  begin
    N := InstallerBuildStep(Dlg, Step, Hw, Ev);
    if (N <= 0) or (Dlg.Count > 16) or (Dlg.Count < 1) then
      AllOk := False;
  end;
  Check('кожен крок: діалог непорожній і в межах 16', AllOk);

  { Безпечне значення за замовчуванням: Esc веде на «Скасувати». }
  N := InstallerBuildStep(Dlg, isHardware, Hw, Ev);
  Check('Esc веде на Скасувати', Dlg.CancelCmd = InstCmdCancel);

  { Крок «Обладнання» мусить показати стан звіту. }
  Check('крок обладнання: елементів достатньо', N >= 5);

  { Останній крок не має «Далі». }
  Ev := MakeEv('synthetic/verified', True);
  Check('підсумок: далі недоступне',
    not InstallerStepAllowsNext(isSummary, Hw, Ev));
  Check('підсумок: причина названа',
    Pos('останній', InstallerNextBlockReason(isSummary, Hw, Ev)) > 0);

  WriteLn('== Сторінки дисків ==');

  Hw := SyntheticVerified;
  Check('один диск — одна сторінка', InstallerDiskPageCount(Hw) = 1);
  SetLength(Hw.Disks, 0);
  Check('без дисків — нуль сторінок', InstallerDiskPageCount(Hw) = 0);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
