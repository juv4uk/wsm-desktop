{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Регресійна самоперевірка семантичного каталогу кроків інсталятора.
  Усі hardware/profile значення синтетичні; це не фізичні докази.
}
program wsm_install_steps_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils,
  wsm_install_steps;

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Condition: Boolean);
begin
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

var
  Preview, Ready: TStepModel;
begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(StdErr, 'usage: wsm_install_steps_selftest --selftest');
    Halt(2);
  end;

  Check('без звіту лише preview',
    ModeFor(False, False, False, False, False) = moPreviewOnly);
  Check('застарілий звіт лише preview',
    ModeFor(True, False, True, True, True) = moPreviewOnly);
  Check('без профілю лише preview',
    ModeFor(True, True, False, False, False) = moPreviewOnly);
  Check('профіль без evidence лише preview',
    ModeFor(True, True, True, False, True) = moPreviewOnly);
  Check('профіль без exact match лише preview',
    ModeFor(True, True, True, True, False) = moPreviewOnly);
  Check('свіжий report і валідований exact-match profile відкривають evidence path',
    ModeFor(True, True, True, True, True) = moEvidenceReady);

  Preview := BuildModel(moPreviewOnly);
  Ready := BuildModel(moEvidenceReady);

  Check('preview path містить обладнання, профіль і підсумок',
    (Preview.Count = 3) and
    (Preview.Steps[0].Title = 'Огляд обладнання') and
    (Preview.Steps[1].Title = 'Апаратний профіль') and
    (Pos('Підсумок', Preview.Steps[2].Title) = 1));
  Check('без доказів Далі на профілі вимкнене',
    not CanRun(Preview, 1, icNext));
  Check('причина вимкнення профілю названа',
    (FindCommand(Preview, 1, icNext) >= 0) and
    (Preview.Steps[1].Command[FindCommand(Preview, 1, icNext)].Reason <> ''));
  Check('preview залишає попередній перегляд доступним',
    CanRun(Preview, 2, icPreview));
  Check('preview залишає read-only журнал доступним',
    CanRun(Preview, 2, icJournal));
  Check('preview не пропонує крок цілі чи розбиття',
    FindCommand(Preview, 2, icNext) = -1);

  Check('evidence-ready path має шість read-only кроків',
    Ready.Count = 6);
  Check('ціль є лише read-only оглядом',
    Pos('read-only', Ready.Steps[2].Title) > 0);
  Check('розбиття є лише read-only оглядом',
    Pos('read-only', Ready.Steps[3].Title) > 0);
  Check('згода не є APPLY',
    Pos('лише перегляд', Ready.Steps[4].Title) > 0);
  Check('останній крок явно не має APPLY',
    Pos('APPLY недоступний', Ready.Steps[5].Title) > 0);
  Check('невідома команда не знайдена',
    FindCommand(Ready, 0, 'installer.nonexistent') = -1);
  Check('крок поза межами недоступний',
    not CanRun(Ready, 99, icNext));
  Check('відʼємний крок недоступний',
    not CanRun(Ready, -1, icNext));
  Check('у каталозі немає APPLY-команди',
    FindCommand(Ready, 5, 'installer.apply') = -1);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
