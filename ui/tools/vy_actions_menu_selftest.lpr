{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_menu_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_menu;
var R: TActionRegistry; E: TActionError; Fails, Checks: LongInt; M: TMenuModel; Sc: TActionShortcut;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure Add(const Id, Cap, Grp: string; Ord_: LongInt;
  Ctx: TActionContexts; Avail: TActionAvailability; Reason: string);
var S: TActionSpec;
begin
  S.Identifier := Id; S.Caption := Cap; S.Group := Grp; S.Order := Ord_;
  S.Shortcut.Present := False; S.Shortcut.Key := 0;
  S.Shortcut.Modifiers := 0; S.Checked := False;
  S.Availability := Avail; S.DisabledReason := Reason; S.Contexts := Ctx;
  ActionRegistryRegister(R, S, E);
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== '#$ED#$C5#$CE#$C0' '#$DA' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$C4#$A6#$CA' ==');
  ActionRegistryInit(R);
  Add('b.second', #$E4#$D2#$D5#$C7#$C1'', 'file', 20, [acDesk], aaEnabled, '');
  Add('a.first', #$F0#$C5#$D2#$DB#$C1'', 'file', 10, [acDesk], aaEnabled, '');
  Add('c.window', #$F7#$A6#$CB#$CF#$CE#$CE#$C1'', 'win', 5, [acWindow], aaEnabled, '');
  Add('d.off', #$F7#$C9#$CD#$CB#$CE#$C5#$CE#$C1'', 'sys', 30, [acDesk], aaDisabled, #$CE#$C5#$CD#$C1#$A4' '#$D1#$C4#$D2#$C1'');

  M := BuildMenu(R, acDesk);
  Check(#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$A6' '#$D3#$D4#$CF#$CC#$D5' - '#$D4#$D2#$C9' '#$C4#$A6#$A7'', M.Count = 3);
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1' Order', (M.Entries[0].Caption = #$F0#$C5#$D2#$DB#$C1'') and
    (M.Entries[1].Caption = #$E4#$D2#$D5#$C7#$C1'') and (M.Entries[2].Caption = #$F7#$C9#$CD#$CB#$CE#$C5#$CE#$C1''));
  Check(#$D7#$A6#$CB#$CF#$CE#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$C1#$D0#$C9#$CC#$C1'', M.Entries[0].Caption <> #$F7#$A6#$CB#$CF#$CE#$CE#$C1'');
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$CC#$C9#$DB#$C9#$CC#$C1#$D3#$D8' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'', M.Entries[2].Caption = #$F7#$C9#$CD#$CB#$CE#$C5#$CE#$C1'');
  Check(#$A6' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$C1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF#$C0'', not M.Entries[2].Enabled);
  Check(#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'', M.Entries[2].DisabledReason = #$CE#$C5#$CD#$C1#$A4' '#$D1#$C4#$D2#$C1'');

  M := BuildMenu(R, acWindow);
  Check(#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$A6' '#$D7#$A6#$CB#$CE#$C1' - '#$CF#$C4#$CE#$C1'', M.Count = 1);
  Check(#$D3#$C1#$CD#$C5' '#$D7#$A6#$CB#$CF#$CE#$CE#$C1'', M.Entries[0].Caption = #$F7#$A6#$CB#$CF#$CE#$CE#$C1'');

  Sc.Present := True; Sc.Key := Ord('A'); Sc.Modifiers := 0;
  Check(#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'', ShortcutToText(Sc) = 'A');
  Sc.Modifiers := ActionModCtrl or ActionModShift;
  Check('Ctrl+Shift', ShortcutToText(Sc) = 'Ctrl+Shift+A');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
