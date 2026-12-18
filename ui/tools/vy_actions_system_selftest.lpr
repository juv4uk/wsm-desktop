{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест vy_actions_system: ре╓стр д╕й ╕ системн╕ можливост╕.
  ╤м'я програми мусить зб╕гатися з ╕менем файла - цього вимага╓
  wsm_pascal_sources. }

program vy_actions_system_selftest;
{$mode objfpc}{$H+}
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
  WriteLn('== '#$F3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' ==');

  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Ok := RegisterSystemActions(R, Cap, E);
  Check(#$CF#$C2#$C9#$C4#$D7#$A6' '#$C4#$A6#$A7' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF'', Ok and (E = ''));

  Check(#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'',
    ActionRegistryFindId(R, SystemActionShutdown) >= 0);
  Check(#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'',
    ActionRegistryFindId(R, SystemActionReboot) >= 0);

  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := True;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check(#$D5' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$A6' '#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1'',
    A.Availability = aaDisabled);
  Check(#$A6' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'', A.DisabledReason <> '');

  { Хост-режим - це в╕дсутн╕сть обох можливостей: тод╕ причина в обох д╕й
    та сама, щоб людина бачила одне пояснення, а не два р╕зн╕. }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  RegisterSystemActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, SystemActionShutdown)];
  Check(#$C2#$C5#$DA' '#$D1#$C4#$D2#$C1' '#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$D5'',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  A := R.Items[ActionRegistryFindId(R, SystemActionReboot)];
  Check(#$C2#$C5#$DA' '#$D1#$C4#$D2#$C1' '#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9' '#$CD#$C1#$A4' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'',
    (A.Availability = aaDisabled) and (A.DisabledReason = ReasonHostMode));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' SystemActionsReason',
    SystemActionsReason(Cap) = ReasonHostMode);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
