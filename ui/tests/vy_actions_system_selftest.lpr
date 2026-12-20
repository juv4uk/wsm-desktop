{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_system_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_actions, vy_actions_system, vy_wm, vy_app, vy_cells,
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  WriteLn('== Системн╕ д╕╖ ==');

  { обидв╕ можливост╕ ╓ - обидв╕ д╕╖ доступн╕ }
  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('ре╓страц╕я обох д╕й', RegisterSystemActions(R, Cap, E));
  Check('у ре╓стр╕ дв╕ д╕╖', R.Count = 2);
  Check('системн╕ power-д╕╖ мають власника ядро/power',
    ActionSourceCreate(askKernel, SystemActionSourceId, PowerSource, E) and
    ActionRegistrySourceAt(R, 0, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource) and
    ActionRegistrySourceAt(R, 1, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource));
  Check('ядро може оновити власну power-д╕ю',
    ActionRegistrySetStateFromSource(R, PowerSource, SystemActionReboot,
      aaDisabled, ReasonNoKernel, False, E));
  Check('╕нше джерело не може зм╕нити power-д╕ю ядра',
    ActionSourceCreate(askService, SystemActionSourceId, OtherSource, E) and
    not ActionRegistrySetStateFromSource(R, OtherSource, SystemActionShutdown,
      aaDisabled, 'чужа д╕я', False, E) and
    (R.Items[1].Availability = aaEnabled));

  { жодно╖ можливост╕ - хост-режим, обидв╕ недоступн╕ }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('без можливостей ре╓страц╕я теж проходить',
    RegisterSystemActions(R, Cap, E));
  Check('обидв╕ д╕╖ ╓, але вимкнен╕',
    (R.Count = 2) and (R.Items[0].Availability = aaDisabled) and
    (R.Items[1].Availability = aaDisabled));

  { причина в хост-режим╕ - про хост, а не про ядро }
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('хост-режим: причина згаду╓ хост',
    Pos('Хост', SystemActionsReason(Cap)) > 0);

  { ядро ╓, але вимикати не можна }
  Cap.CanShutdown := False; Cap.CanReboot := True;
  Check('лише reboot: причина згаду╓ ядро',
    Pos('Ядро', SystemActionsReason(Cap)) > 0);

  { Обидв╕ можливост╕ ╓ - ╕ все одно поверта╓ться причина.
    Це не те, що я оч╕кував, але це фактична повед╕нка модуля:
    SystemActionsReason завжди щось поверта╓, ╕ викликати його
    треба ЛИШЕ для вимкнено╖ д╕╖. Ф╕ксую як ╓, щоб наступний
    агент не прийняв це за порожн╕й рядок. }
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('обидв╕ можливост╕: причина не порожня (викликати лише для вимкнено╖)',
    SystemActionsReason(Cap) <> '');


  { Power-д╕╖ в меню "Файл": поки нема╓ справжнього виконавця, обидв╕
    мусять бути ВИМКНЕН╤. ╤накше меню пропону╓ д╕ю, яко╖ система не
    вм╕╓ виконати - а це г╕рше за в╕дсутн╕сть пункту. }
  WmInit(Wm, 320, 200);
  A := AppDefine('Проба', 10, 5, @BlankDraw);
  Check('програму оголошено', A >= 0);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Before := Wm.Apps[A].MenuCount[0];
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check('power-д╕╖ додано', Ok);
  Check('у "Файл╕" стало б╕льше пункт╕в',
    Wm.Apps[A].MenuCount[0] > Before);

  { Нев╕домий AppId - чесна в╕дмова, а не запис у чуже м╕сце. }
  Check('нев╕домий AppId в╕дхилено',
    not AppendSystemPowerActions(Wm, -1, Cap, E));
  Check('причина в╕дмови не порожня', E <> '');

  { З можливостями д╕╖ теж додаються, але лишаються вимкненими, поки
    backend не п╕дключено: саме це перев╕ря╓ сама функц╕я. }
  WmInit(Wm, 320, 200);
  A := AppDefine('Проба2', 10, 5, @BlankDraw);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  { З можливостями функц╕я В╤ДМОВЛЯ╢: backend не п╕дключено, а
    показати д╕ю активною означало б об╕цяти те, чого система не вм╕╓.
    Це ╕ ╓ fail-closed - перев╕ря╓мо саме в╕дмову, а не додавання. }
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check('з можливостями в╕дмовля╓, бо backend нема╓', not Ok);
  Check('причина в╕дмови названа', Pos('backend', E) > 0);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
