{ SPDX-License-Identifier: LicenseRef-Volnist }
program wsm_install_steps_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm_install_steps;

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

procedure EmptyContext(out C: TInstallerContext);
begin
  FillChar(C, SizeOf(C), 0);
  C.ReportState := rsMissing;
  C.ProfileState := psAbsent;
  C.TargetState := tsUnknown;
  C.LayoutState := lsUnavailable;
  C.JournalAvailable := False;
end;

procedure ValidPreviewContext(out C: TInstallerContext);
begin
  EmptyContext(C);
  C.ReportState := rsValid;
  C.ReportId := 'report-test-0001';
  C.ReportSchema := '1.1.0';
  C.ReportSource := 'fixture:hardware-report.json';
  C.ProfileState := psValid;
  C.ProfileSlug := 'vendor/model';
  C.ProfileSource := 'fixture:evidence.json';
  C.TargetState := tsReady;
  C.TargetPath := '/dev/vda';
  C.LayoutState := lsReady;
  C.JournalAvailable := True;
  C.ObservationCount := 2;

  C.Observation[0].Step := siHardware;
  C.Observation[0].Kind := ekInventory;
  C.Observation[0].State := esConfirmed;
  C.Observation[0].Name := 'PCI GPU';
  C.Observation[0].Value := '10de:1c82';
  C.Observation[0].Source := 'sysfs:/sys/bus/pci/devices';
  C.Observation[0].Detail := 'inventory observation, not a functional test';

  C.Observation[1].Step := siHardware;
  C.Observation[1].Kind := ekFunctionalTest;
  C.Observation[1].State := esNotAssessed;
  C.Observation[1].Name := 'GPU acceleration';
  C.Observation[1].Value := 'not assessed';
  C.Observation[1].Source := '';
  C.Observation[1].Detail := 'no functional artifact';
end;

var
  C, NoProfile, BadReport, NoJournal: TInstallerContext;
  Model, ModelWithoutProfile, ModelBadReport: TInstallerModel;
  I, CmdIndex: LongInt;
  AllStepsHaveContext, ApplyCommandFound: Boolean;
begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: wsm_install_steps_selftest --selftest');
    Halt(2);
  end;

  EmptyContext(C);
  Model := BuildModel(C);

  Check('порожній report дає preview-only',
    Model.Mode = moPreviewOnly);
  Check('без профілю APPLY недоступний',
    not CanApply(Model));
  Check('без валідного report Далі на огляді вимкнено',
    not CanRun(Model, 0, icNext));

  CmdIndex := FindCommand(Model, 0, icNext);
  Check('відсутність report має причину вимкнення',
    (CmdIndex >= 0) and
    (Model.Step[0].Command[CmdIndex].Reason <> ''));

  Check('модель має рівно п’ять preview-кроків',
    Model.StepCount = StepMax);
  Check('фінальний крок не має активного Далі',
    not CanRun(Model, 4, icNext));
  Check('невідома команда не знайдена',
    FindCommand(Model, 0, 'installer.nonexistent') = -1);
  Check('крок поза межами недоступний',
    not CanRun(Model, 99, icNext));
  Check('відʼємний крок недоступний',
    not CanRun(Model, -1, icNext));

  ValidPreviewContext(C);
  Model := BuildModel(C);

  Check('валідний report дозволяє перейти з огляду',
    CanRun(Model, 0, icNext));
  Check('валідний profile evidence не вмикає APPLY',
    (Model.Mode = moPreviewOnly) and (not CanApply(Model)));
  Check('ідентифікована ціль дозволяє попередній перегляд layout',
    CanRun(Model, 2, icNext));
  Check('готовий layout дозволяє перейти до review',
    CanRun(Model, 3, icNext));
  Check('Далі на review вимкнено навіть із валідним profile',
    not CanRun(Model, 4, icNext));

  ApplyCommandFound := False;
  for I := 0 to Model.StepCount - 1 do
    if FindCommand(Model, I, 'installer.apply') >= 0 then
      ApplyCommandFound := True;
  Check('команди installer.apply немає в жодному кроці',
    not ApplyCommandFound);

  NoJournal := C;
  NoJournal.JournalAvailable := False;
  Check('Журнал вимкнений, коли journal source недоступний',
    not CanRun(BuildModel(NoJournal), 0, icJournal));
  Check('Журнал доступний лише за наявності source',
    CanRun(Model, 0, icJournal));
  Check('Скасувати доступне на першому кроці',
    CanRun(Model, 0, icCancel));
  Check('Назад недоступне на першому кроці',
    not CanRun(Model, 0, icBack));
  Check('Назад доступне на наступних кроках',
    CanRun(Model, 1, icBack));

  AllStepsHaveContext := True;
  for I := 0 to Model.StepCount - 1 do
    if (Model.Step[I].HardwareSummary = '') or
       (Model.Step[I].ProfileSummary = '') then
      AllStepsHaveContext := False;
  Check('кожен крок несе hardware та profile context',
    AllStepsHaveContext);

  Check('inventory observation зберігає raw source',
    (Model.ObservationCount = 2) and
    (Model.Observation[0].State = esConfirmed) and
    (Model.Observation[0].Source = 'sysfs:/sys/bus/pci/devices'));
  Check('неоцінений functional test не стає підтвердженим',
    Model.Observation[1].State = esNotAssessed);

  NoProfile := C;
  NoProfile.ProfileState := psAbsent;
  NoProfile.ProfileSlug := '';
  NoProfile.ProfileSource := '';
  ModelWithoutProfile := BuildModel(NoProfile);
  Check('без профілю Далі вимкнено на кроці профілю',
    not CanRun(ModelWithoutProfile, 1, icNext));
  Check('без профілю попередній перегляд доступний',
    CanRun(ModelWithoutProfile, 1, icPreview));
  Check('без профілю не можна перейти до вибору цільового диска',
    not CanRun(ModelWithoutProfile, 2, icNext));
  Check('без профілю не можна перейти до огляду плану',
    not CanRun(ModelWithoutProfile, 3, icNext));
  CmdIndex := FindCommand(ModelWithoutProfile, 1, icNext);
  Check('відсутність профілю має пояснення для вимкненої команди',
    (CmdIndex >= 0) and
    (Pos('профіль', ModelWithoutProfile.Step[1].Command[CmdIndex].Reason) > 0));

  NoProfile.ProfileState := psWithoutEvidence;
  ModelWithoutProfile := BuildModel(NoProfile);
  Check('профіль без evidence блокує Далі',
    not CanRun(ModelWithoutProfile, 1, icNext));
  Check('профіль без evidence лишає preview доступним',
    CanRun(ModelWithoutProfile, 1, icPreview));

  NoProfile.ProfileState := psInvalid;
  ModelWithoutProfile := BuildModel(NoProfile);
  Check('невалідний evidence блокує Далі',
    not CanRun(ModelWithoutProfile, 1, icNext));
  Check('невалідний evidence не вмикає APPLY',
    not CanApply(ModelWithoutProfile));

  Check('валідний profile evidence дозволяє перехід до цільового диска',
    CanRun(Model, 1, icNext));
  Check('відсутній профіль не змінює preview-only',
    ModelWithoutProfile.Mode = moPreviewOnly);
  Check('валідний profile не змінює preview-only',
    ModeFor(rsValid, psValid) = moPreviewOnly);
  Check('profile без evidence не змінює preview-only',
    ModeFor(rsValid, psWithoutEvidence) = moPreviewOnly);

  BadReport := C;
  BadReport.ReportState := rsInvalid;
  BadReport.ReportReason := 'schema-version mismatch';
  ModelBadReport := BuildModel(BadReport);
  Check('некоректний report блокує Далі',
    not CanRun(ModelBadReport, 0, icNext));
  Check('некоректний report не блокує діагностичний preview',
    CanRun(ModelBadReport, 0, icPreview));

  C.TargetState := tsAmbiguous;
  Check('неоднозначна ціль блокує наступний крок',
    not CanRun(BuildModel(C), 2, icNext));
  C.TargetState := tsLiveMedia;
  Check('live media не може бути ціллю',
    not CanRun(BuildModel(C), 2, icNext));
  C.TargetState := tsChanged;
  Check('змінена identity цілі блокує продовження',
    not CanRun(BuildModel(C), 2, icNext));

  C.TargetState := tsReady;
  C.LayoutState := lsInvalid;
  Check('некоректний layout блокує review',
    not CanRun(BuildModel(C), 3, icNext));
  C.LayoutState := lsReady;
  Check('валідний layout не вмикає APPLY',
    not CanRun(BuildModel(C), 4, icNext));

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
