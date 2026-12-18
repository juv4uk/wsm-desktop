{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_system_selftest;
{$mode objfpc}{$H+}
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
  Fails := 0; Checks := 0;
  WriteLn('== '#$F3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' ==');

  { обидв╕ можливост╕ ╓ - обидв╕ д╕╖ доступн╕ }
  ActionRegistryInit(R);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check(#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$CF#$C2#$CF#$C8' '#$C4#$A6#$CA'', RegisterSystemActions(R, Cap, E));
  Check(#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6' '#$C4#$D7#$A6' '#$C4#$A6#$A7'', R.Count = 2);
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' power-'#$C4#$A6#$A7' '#$CD#$C1#$C0#$D4#$D8' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1' '#$D1#$C4#$D2#$CF'/power',
    ActionSourceCreate(askKernel, SystemActionSourceId, PowerSource, E) and
    ActionRegistrySourceAt(R, 0, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource) and
    ActionRegistrySourceAt(R, 1, FoundSource) and
    ActionSourceEqual(FoundSource, PowerSource));
  Check(#$D1#$C4#$D2#$CF' '#$CD#$CF#$D6#$C5' '#$CF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D7#$CC#$C1#$D3#$CE#$D5' power-'#$C4#$A6#$C0'',
    ActionRegistrySetStateFromSource(R, PowerSource, SystemActionReboot,
      aaDisabled, ReasonNoKernel, False, E));
  Check(#$A6#$CE#$DB#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$DA#$CD#$A6#$CE#$C9#$D4#$C9' power-'#$C4#$A6#$C0' '#$D1#$C4#$D2#$C1'',
    ActionSourceCreate(askService, SystemActionSourceId, OtherSource, E) and
    not ActionRegistrySetStateFromSource(R, OtherSource, SystemActionShutdown,
      aaDisabled, #$DE#$D5#$D6#$C1' '#$C4#$A6#$D1'', False, E) and
    (R.Items[1].Availability = aaEnabled));

  { жодно╖ можливост╕ - хост-режим, обидв╕ недоступн╕ }
  ActionRegistryInit(R);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check(#$C2#$C5#$DA' '#$CD#$CF#$D6#$CC#$C9#$D7#$CF#$D3#$D4#$C5#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D4#$C5#$D6' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8'',
    RegisterSystemActions(R, Cap, E));
  Check(#$CF#$C2#$C9#$C4#$D7#$A6' '#$C4#$A6#$A7' '#$A4', '#$C1#$CC#$C5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6'',
    (R.Count = 2) and (R.Items[0].Availability = aaDisabled) and
    (R.Items[1].Availability = aaDisabled));

  { причина в хост-режим╕ - про хост, а не про ядро }
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Check(#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$DA#$C7#$C1#$C4#$D5#$A4' '#$C8#$CF#$D3#$D4'',
    Pos(#$E8#$CF#$D3#$D4'', SystemActionsReason(Cap)) > 0);

  { ядро ╓, але вимикати не можна }
  Cap.CanShutdown := False; Cap.CanReboot := True;
  Check(#$CC#$C9#$DB#$C5' reboot: '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$DA#$C7#$C1#$C4#$D5#$A4' '#$D1#$C4#$D2#$CF'',
    Pos(#$F1#$C4#$D2#$CF'', SystemActionsReason(Cap)) > 0);

  { Обидв╕ можливост╕ ╓ - ╕ все одно поверта╓ться причина.
    Це не те, що я оч╕кував, але це фактична повед╕нка модуля:
    SystemActionsReason завжди щось поверта╓, ╕ викликати його
    треба ЛИШЕ для вимкнено╖ д╕╖. Ф╕ксую як ╓, щоб наступний
    агент не прийняв це за порожн╕й рядок. }
  Cap.CanShutdown := True; Cap.CanReboot := True;
  Check(#$CF#$C2#$C9#$C4#$D7#$A6' '#$CD#$CF#$D6#$CC#$C9#$D7#$CF#$D3#$D4#$A6': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' ('#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$D4#$C9' '#$CC#$C9#$DB#$C5' '#$C4#$CC#$D1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF#$A7')',
    SystemActionsReason(Cap) <> '');


  { Power-д╕╖ в меню "Файл": поки нема╓ справжнього виконавця, обидв╕
    мусять бути ВИМКНЕН╤. ╤накше меню пропону╓ д╕ю, яко╖ система не
    вм╕╓ виконати - а це г╕рше за в╕дсутн╕сть пункту. }
  WmInit(Wm, 320, 200);
  A := AppDefine(#$F0#$D2#$CF#$C2#$C1'', 10, 5, @BlankDraw);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF'', A >= 0);
  Cap.CanShutdown := False; Cap.CanReboot := False;
  Before := Wm.Apps[A].MenuCount[0];
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check('power-'#$C4#$A6#$A7' '#$C4#$CF#$C4#$C1#$CE#$CF'', Ok);
  Check(#$D5' "'#$E6#$C1#$CA#$CC#$A6'" '#$D3#$D4#$C1#$CC#$CF' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$D0#$D5#$CE#$CB#$D4#$A6#$D7'',
    Wm.Apps[A].MenuCount[0] > Before);

  { Нев╕домий AppId - чесна в╕дмова, а не запис у чуже м╕сце. }
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' AppId '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not AppendSystemPowerActions(Wm, -1, Cap, E));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', E <> '');

  { З можливостями д╕╖ теж додаються, але лишаються вимкненими, поки
    backend не п╕дключено: саме це перев╕ря╓ сама функц╕я. }
  WmInit(Wm, 320, 200);
  A := AppDefine(#$F0#$D2#$CF#$C2#$C1'2', 10, 5, @BlankDraw);
  Cap.CanShutdown := True; Cap.CanReboot := True;
  { З можливостями функц╕я В╤ДМОВЛЯ╢: backend не п╕дключено, а
    показати д╕ю активною означало б об╕цяти те, чого система не вм╕╓.
    Це ╕ ╓ fail-closed - перев╕ря╓мо саме в╕дмову, а не додавання. }
  Ok := AppendSystemPowerActions(Wm, A, Cap, E);
  Check(#$DA' '#$CD#$CF#$D6#$CC#$C9#$D7#$CF#$D3#$D4#$D1#$CD#$C9' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4', '#$C2#$CF' backend '#$CE#$C5#$CD#$C1#$A4'', not Ok);
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'', Pos('backend', E) > 0);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
