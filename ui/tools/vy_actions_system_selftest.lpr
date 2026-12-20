{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест vy_actions_system: реєстр дій і системні можливості.
  Ім'я програми мусить збігатися з іменем файла - цього вимагає
  wsm_pascal_sources. }

program vy_actions_system_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_actions, vy_actions_system;
var
  R: TActionRegistry;
  E: TActionError;
  Cap: TPowerCapability;
  Fails, Checks: LongInt;
  A: TActionSpec;
  Ok: Boolean;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Системні дії ==');

  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Ok := RegisterSystemActions(R, Cap, E);
  Check('обидві дії зареєстровано', Ok and (E = ''));

  Check('÷имкнути знайдено',
    ActionRegistryFindId(R, SystemActionShutdown) >= 0);
  Check('Перезавантажити знайдено',
    ActionRegistryFindId(R, SystemActionReboot) >= 0);

  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := True;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check('у хост-режимі ÷имкнути недоступна',
    A.Availability = aaDisabled);
  Check('і має причину', A.DisabledReason <> '');

  { Хост-режим - це відсутність обох можливостей: тоді причина в обох дій
    та сама, щоб людина бачила одне пояснення, а не два різні. }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check('без ядра ÷имкнути має причину хост-режиму',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  A := R.Items[ActionRegistryFindId(R, SystemActionReboot)];
  Check('без ядра Перезавантажити має ту саму причину',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  Check('причина збігається з SystemActionsReason',
    SystemActionsReason(Cap) = ReasonHostMode);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
