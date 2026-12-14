{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Самоперевірка моделі кроків інсталятора.

  Кожна перевірка ловить конкретну регресію: без виправлення вона червона,
  з виправленням зелена.
}
program wsm_install_steps_selftest;

{$mode objfpc}{$H+}

uses
  vy_cmd, wsm_install_steps;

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

var
  Reg: TCmdRegistry;
  WantSelftest: Boolean;
  RegErr: string;
  Preview, Full: TStepModel;
  I: LongInt;
  AllStepsHaveCommands: Boolean;
begin
  { У стилі vyshnia_m0: без --selftest нічого не запускаємо. }
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: wsm_install_steps_selftest --selftest');
    Halt(2);
  end;

  Check('без профілю режим попередній',
    ModeFor(False, False) = moPreview);
  Check('профіль без доказів режим попередній',
    ModeFor(True, False) = moPreview);
  Check('профіль з доказами режим повний',
    ModeFor(True, True) = moFull);

  Preview := BuildModel(moPreview);
  Full := BuildModel(moFull);

  Check('модель непорожня', Preview.Count > 0);

  AllStepsHaveCommands := True;
  for I := 0 to Preview.Count - 1 do
    if Preview.Steps[I].CommandCount = 0 then
      AllStepsHaveCommands := False;
  Check('кожен крок має команди', AllStepsHaveCommands);

  { Головна регресія: у попередньому режимі «Далі» на підтвердженні
    мусить бути вимкнене. Прибрати перевірку — почервоніє саме тут. }
  Check('попередній: Далі на підтвердженні вимкнено',
    not CanRun(Preview, 4, icNext));

  I := FindCommand(Preview, 4, icNext);
  Check('причина вимкнення названа',
    (I >= 0) and (Preview.Steps[4].Command[I].Reason <> ''));

  Check('повний: Далі на підтвердженні доступне',
    CanRun(Full, 4, icNext));
  Check('невідома команда не знайдена',
    FindCommand(Full, 0, 'installer.nonexistent') = -1);
  Check('крок поза межами недоступний',
    not CanRun(Full, 99, icNext));
  Check('відʼємний крок недоступний',
    not CanRun(Full, -1, icNext));
  Check('Скасувати доступне завжди',
    CanRun(Preview, 0, icCancel) and CanRun(Full, 0, icCancel));

  { 13. Команди інсталятора реєструються в реєстрі системи без відмови. }
  RegInit(Reg);
  RegisterStandard(Reg);
  RegErr := RegisterInstallerCommands(Reg);
  Check('команди реєструються', RegErr = '');
  if RegErr <> '' then
    WriteLn('     причина: ', RegErr);

  { 14. Повторна реєстрація відхиляється реєстром, а не проходить мовчки. }
  Check('повторна реєстрація відхиляється',
    RegisterInstallerCommands(Reg) <> '');

  { 15. Стандартні клавіші не перехоплені інсталятором. }
  Check('стандартні клавіші вільні',
    (StandardIndex(icNext) = -1) and (StandardIndex(icCancel) = -1));

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS 15/15');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
