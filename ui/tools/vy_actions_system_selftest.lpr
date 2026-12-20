{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест vy_actions_system: ре╓стр д╕й ╕ системн╕ можливост╕.
  ╤м'я програми мусить зб╕гатися з ╕менем файла - цього вимага╓
  wsm_pascal_sources. }

program vy_actions_system_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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
  WriteLn('== Системн╕ д╕╖ ==');

  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Ok := RegisterSystemActions(R, Cap, E);
  Check('обидв╕ д╕╖ заре╓стровано', Ok and (E = ''));

  Check('Вимкнути знайдено',
    ActionRegistryFindId(R, SystemActionShutdown) >= 0);
  Check('Перезавантажити знайдено',
    ActionRegistryFindId(R, SystemActionReboot) >= 0);

  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := True;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check('у хост-режим╕ Вимкнути недоступна',
    A.Availability = aaDisabled);
  Check('╕ ма╓ причину', A.DisabledReason <> '');

  { Хост-режим - це в╕дсутн╕сть обох можливостей: тод╕ причина в обох д╕й
    та сама, щоб людина бачила одне пояснення, а не два р╕зн╕. }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check('без ядра Вимкнути ма╓ причину хост-режиму',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  A := R.Items[ActionRegistryFindId(R, SystemActionReboot)];
  Check('без ядра Перезавантажити ма╓ ту саму причину',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  Check('причина зб╕га╓ться з SystemActionsReason',
    SystemActionsReason(Cap) = ReasonHostMode);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
