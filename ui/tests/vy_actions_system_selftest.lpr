{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_system_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses vy_wm_types, {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_actions, vy_actions_system, vy_wm, vy_app, vy_cells,
  vy_actions_power_menu;
var Fails, Checks: LongInt; R: TActionRegistry; E: TActionError;
    Cap: TPowerCapability;
    PowerSource, OtherSource, FoundSource: TActionSource;
    Wm: TWm; A, Before: LongInt; Ok: Boolean;

procedure BlankDraw(var G: TCellGrid); begin end;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  WriteLn('== Системні дії ==');

  { обидві можливості є - обидві дії доступні }
  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('реєстрація обох дій', RegisterSystemActions(R, Cap, E));
  Check('у реєстрі дві дії', R.Count = 2);
  Check('системні power-дії мають власника ядро/power',
    ActionSourceCreate(askKernel, SystemActionSourceId, PowerSource, E) and
    ActionRegistrySourceAt(R, 0, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource) and
    ActionRegistrySourceAt(R, 1, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource));
  Check('ядро може оновити власну power-дію',
    ActionRegistrySetStateFromSource(R, PowerSource, SystemActionReboot,
      aaDisabled, ReasonNoKernel, False, E));
  Check('інше джерело не може змінити power-дію ядра',
    ActionSourceCreate(askService, SystemActionSourceId, OtherSource, E) and
    not ActionRegistrySetStateFromSource(R, OtherSource, SystemActionShutdown,
      aaDisabled, 'чужа дія', False, E) and
    (R.Items[1].Availability = aaEnabled));

  { жодної можливості - хост-режим, обидві недоступні }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('без можливостей реєстрація теж проходить',
    RegisterSystemActions(R, Cap, E));
  Check('обидві дії є, але вимкнені',
    (R.Count = 2) and (R.Items[0].Availability = aaDisabled) and
    (R.Items[1].Availability = aaDisabled));

  { причина в хост-режимі - про хост, а не про ядро }
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('хост-режим: причина згадує хост',
    Pos('Хост', SystemActionsReason(Cap)) > 0);

  { ядро є, але вимикати не можна }
  Cap.CanShutdown := False; Cap.CanReboot := True;
  Check('лише reboot: причина згадує ядро',
    Pos('Ядро', SystemActionsReason(Cap)) > 0);

  { Обидві можливості є - і все одно повертається причина.
    Це не те, що я очікував, але це фактична поведінка модуля:
    SystemActionsReason завжди щось повертає, і викликати його
    треба ЛИШЕ для вимкненої дії. Фіксую як є, щоб наступний
    агент не прийняв це за порожній рядок. }
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('обидві можливості: причина не порожня (викликати лише для вимкненої)',
    SystemActionsReason(Cap) <> '');


  { Power-дії в меню "Файл": поки немає справжнього виконавця, обидві
    мусять бути ВИМКНЕНІ. Інакше меню пропонує дію, якої система не
    вміє виконати - а це гірше за відсутність пункту. }
  WmInit(Wm, 320, 200);
  A := AppDefine('Проба', 10, 5, @BlankDraw);
  Check('програму оголошено', A >= 0);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Before := Wm.Apps[A].MenuCount[0];
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check('power-дії додано', Ok);
  Check('у "Файлі" стало більше пунктів',
    Wm.Apps[A].MenuCount[0] > Before);

  { Невідомий AppId - чесна відмова, а не запис у чуже місце. }
  Check('невідомий AppId відхилено',
    not AppendSystemPowerActions(Wm, -1, Cap, E));
  Check('причина відмови не порожня', E <> '');

  { З можливостями дії теж додаються, але лишаються вимкненими, поки
    backend не підключено: саме це перевіряє сама функція. }
  WmInit(Wm, 320, 200);
  A := AppDefine('Проба2', 10, 5, @BlankDraw);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  { З можливостями функція ВІДМОВЛЯЄ: backend не підключено, а
    показати дію активною означало б обіцяти те, чого система не вміє.
    Це і є fail-closed - перевіряємо саме відмову, а не додавання. }
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check('з можливостями відмовляє, бо backend немає', not Ok);
  Check('причина відмови названа', Pos('backend', E) > 0);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
