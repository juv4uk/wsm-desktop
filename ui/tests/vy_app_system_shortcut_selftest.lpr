{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест переваги системних сполучень (#1699). }
program vy_app_system_shortcut_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_cells, vy_app;

const
  KeyF10 = 68;
  ModsAlt = 4;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure BlankDraw(var G: TCellGrid); begin end;

var
  Desk, Other, P, I: LongInt;
  Spec, Found: TActionSpec;
  Err: TActionError;
begin
  Failures := 0;

  Desk := AppDefine(#$F3#$D4#$A6#$CC'', 4, 2, @BlankDraw);
  Other := AppDefine(#$B6#$CE#$DB#$C1'', 4, 2, @BlankDraw);

  { Системна д╕я з╕ сполученням Alt+F10. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'system.shutdown';
  Spec.Caption := #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9'';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'system';
  Spec.Contexts := [acDesk];
  Check(AppActionRegister(Desk, Spec, Err), #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' '#$D5' '#$EB#$D2#$CF#$CE#$A6'');

  { Сп╕льний ре╓стр в╕дхиля╓ повторне сполучення з ╕ншого джерела. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'other.thing';
  Spec.Caption := #$FD#$CF#$D3#$D8'';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'other';
  Spec.Contexts := [acDesk];
  Check(not AppActionRegister(Other, Spec, Err),
    #$EB#$D2#$CF#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$CD#$A6#$D6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1#$CD#$C9'');

  { ╤нша програма ма╓ власну комб╕нац╕ю, яка не ╓ системною. }
  Spec.Identifier := 'other.thing';
  Spec.Shortcut.Key := KeyF10 + 1;
  Check(AppActionRegister(Other, Spec, Err),
    #$A6#$CE#$DB#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$A6#$CE#$DB#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$EB#$D2#$CF#$CE#$A6'');

  { 1. Системне сполучення знаходиться. }
  P := AppSystemShortcut(KeyF10, ModsAlt, I);
  Check(P = Desk, #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1' '#$C4#$A6#$D1' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$C1' '#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6' '#$F3#$D4#$A6#$CC'');
  Check(AppActionAt(Desk, I, Found) and
    (Found.Identifier = 'system.shutdown'),
    #$A6' '#$C3#$C5' '#$D3#$C1#$CD#$C5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1'');

  { 2. Чуже сполучення не вида╓ться за системне. }
  P := AppSystemShortcut(KeyF10, 0, I);
  Check(P < 0, #$D4#$C1' '#$D3#$C1#$CD#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$C2#$C5#$DA' Alt - '#$CE#$C5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1'');

  { 3. Нев╕дома клав╕ша - н╕чого. }
  P := AppSystemShortcut(KeyF10 + 1, ModsAlt, I);
  Check(P < 0, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' -> -1');

  WriteLn('vy_app_system_shortcut selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
