{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_system_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_system;
var Fails, Checks: LongInt; R: TActionRegistry; E: TActionError;
    Cap: TPowerCapability;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Системні дії ==');

  { обидві можливості є — обидві дії доступні }
  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('реєстрація обох дій', RegisterSystemActions(R, Cap, E));
  Check('у реєстрі дві дії', R.Count = 2);

  { жодної можливості — хост-режим, обидві недоступні }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('без можливостей реєстрація теж проходить',
    RegisterSystemActions(R, Cap, E));
  Check('обидві дії є, але вимкнені',
    (R.Count = 2) and (R.Items[0].Availability = aaDisabled) and
    (R.Items[1].Availability = aaDisabled));

  { причина в хост-режимі — про хост, а не про ядро }
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check('хост-режим: причина згадує хост',
    Pos('Хост', SystemActionsReason(Cap)) > 0);

  { ядро є, але вимикати не можна }
  Cap.CanShutdown := False; Cap.CanReboot := True;
  Check('лише reboot: причина згадує ядро',
    Pos('Ядро', SystemActionsReason(Cap)) > 0);

  { Обидві можливості є — і все одно повертається причина.
    Це не те, що я очікував, але це фактична поведінка модуля:
    SystemActionsReason завжди щось повертає, і викликати його
    треба ЛИШЕ для вимкненої дії. Фіксую як є, щоб наступний
    агент не прийняв це за порожній рядок. }
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check('обидві можливості: причина не порожня (викликати лише для вимкненої)',
    SystemActionsReason(Cap) <> '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
