{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
program vy_actions_package_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_package;
var
  R: TActionRegistry;
  E: TActionError;
  Fails, Checks: LongInt;
  Specs: array[0..1] of TActionSpec;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure MkSpec(var S: TActionSpec; const Id, Cap: string);
begin
  S.Identifier := Id; S.Caption := Cap;
  S.Shortcut.Present := False;
  S.Availability := aaEnabled; S.DisabledReason := '';
  S.Checked := False; S.Group := 'pkg'; S.Order := 0;
  S.Contexts := [acWindow];
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== '#$E4#$A6#$A7' '#$D0#$C1#$CB#$C5#$D4#$C1' ==');

  ActionRegistryInit(R);
  MkSpec(Specs[0], 'open', #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$D7' '#$D0#$C1#$CB#$C5#$D4#$A6'');
  MkSpec(Specs[1], 'close', #$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7' '#$D0#$C1#$CB#$C5#$D4#$A6'');

  Check(#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D5#$D3#$D0#$A6#$DB#$CE#$C1'',
    RegisterPackageActions(R, 'notes', Specs, E) and (E = ''));
  Check(#$C4#$A6#$D1' '#$CF#$D4#$D2#$C9#$CD#$C1#$CC#$C1' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3'',
    ActionRegistryFindId(R, 'pkg.notes.open') >= 0);
  Check(#$A6' '#$C4#$D2#$D5#$C7#$C1' '#$D4#$C5#$D6'',
    ActionRegistryFindId(R, 'pkg.notes.close') >= 0);

  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    not RegisterPackageActions(R, 'notes', Specs, E));
  Check(#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'', E <> '');

  ActionRegistryInit(R);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$C1#$CB#$C5#$D4' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    not RegisterPackageActions(R, '', Specs, E));

  ActionRegistryInit(R);
  MkSpec(Specs[0], 'system.shutdown', #$F0#$A6#$C4#$CD#$A6#$CE#$C9#$D4#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'');
  Check(#$DA#$C1#$CA#$CE#$D1#$D4#$C9' system. '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1'',
    not RegisterPackageActions(R, 'evil', Specs, E));
  Check(#$A6' '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$DA#$C7#$C1#$C4#$D5#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'', Pos(#$D3#$C9#$D3#$D4#$C5#$CD'', E) > 0);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
