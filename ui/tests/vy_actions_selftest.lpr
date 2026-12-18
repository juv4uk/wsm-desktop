{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест чисто╖ модел╕ д╕й. Збира╓ться ╕ в режим╕ -dWSM_KERNEL. }
program vy_actions_selftest;

{$mode objfpc}{$H+}

uses
  vy_actions;

var
  Failures: LongInt;
  Registry: TActionRegistry;
  ActionA, ActionB: TActionSpec;
  Error: TActionError;
  Index: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end
  else
    WriteLn('PASS: ', Name);
end;

function BuildAction(
  const Identifier, Caption, Group: string;
  Order, Key, Modifiers: LongInt;
  HasShortcut: Boolean;
  Contexts: TActionContexts
): TActionSpec;
begin
  Result := Default(TActionSpec);
  Result.Identifier := Identifier;
  Result.Caption := Caption;
  Result.Group := Group;
  Result.Order := Order;
  Result.Contexts := Contexts;
  Result.Availability := aaEnabled;
  Result.Shortcut.Present := HasShortcut;
  if HasShortcut then
  begin
    Result.Shortcut.Key := Key;
    Result.Shortcut.Modifiers := Modifiers;
  end;
end;

begin
  Failures := 0;
  ActionRegistryInit(Registry);
  Check(Registry.Count = 0, #$D2#$C5#$A4#$D3#$D4#$D2' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'');
  Check(ActionRegistryFindId(Registry, 'editor.build') = -1,
    #$D0#$CF#$DB#$D5#$CB' '#$D5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' -1');

  ActionA := BuildAction('editor.build', #$FA#$A6#$C2#$D2#$C1#$D4#$C9'', 'editor', 10,
    Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check(ActionRegistryRegister(Registry, ActionA, Error),
    #$C4#$A6#$D1' '#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0', '#$C7#$D2#$D5#$D0#$CF#$C0' '#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$C1#$CD#$C9' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(Error = '', #$D5#$D3#$D0#$A6#$DB#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$CE#$C5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'');
  Check(Registry.Count = 1, #$D2#$C5#$A4#$D3#$D4#$D2' '#$DA#$C2#$A6#$CC#$D8#$DB#$C9#$D7#$D3#$D1' '#$CE#$C1' '#$CF#$C4#$CE#$D5' '#$C4#$A6#$C0'');
  Check(ActionRegistryFindId(Registry, 'editor.build') = 0,
    #$C4#$A6#$D1' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$D3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$C9#$CD' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 0,
    #$C4#$A6#$D1' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$D0#$C1#$D2#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'');

  ActionB := BuildAction('editor.run', #$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'', 'editor', 20,
    Ord('b'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(Error <> '', #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DE#$C5#$D2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$C1'');
  Check(Registry.Count = 1, #$D0#$A6#$D3#$CC#$D1' '#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4#$D5' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'');

  ActionB.Shortcut.Modifiers := ActionModCtrl or ActionModShift;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    #$D4#$C1' '#$D3#$C1#$CD#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$DA' '#$A6#$CE#$DB#$CF#$C0' '#$CB#$CF#$CD#$C2#$A6#$CE#$C1#$C3#$A6#$A4#$C0' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C1'');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'),
    ActionModCtrl or ActionModShift) = 1,
    #$D0#$CF#$DB#$D5#$CB' '#$D2#$CF#$DA#$D2#$A6#$DA#$CE#$D1#$A4' '#$D2#$A6#$DA#$CE#$A6' '#$CB#$CF#$CD#$C2#$A6#$CE#$C1#$C3#$A6#$A7' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'');

  ActionB := BuildAction('editor.build', #$FA#$A6#$C2#$D2#$C1#$D4#$C9' '#$DD#$C5' '#$D2#$C1#$DA'', 'editor', 30,
    Ord('r'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$D7#$A6#$D4#$D8' '#$DA' '#$A6#$CE#$DB#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'');
  Check(Registry.Count = 2, #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DE#$C5#$D2#$C5#$DA' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' ID '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$C1'');

  ActionB := BuildAction('editor.unknown-modifier', #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'', 'editor', 35,
    Ord('z'), ActionModCtrl or 16, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C2#$A6#$D4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(Registry.Count = 2, #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DE#$C5#$D2#$C5#$DA' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$C1'');
  Check(ActionRegistryFindShortcut(Registry, Ord('z'), ActionModCtrl or 16) = -1,
    #$D0#$CF#$DB#$D5#$CB' '#$CE#$C5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$DA' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CD' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'');

  ActionB := BuildAction('editor.stop', #$FA#$D5#$D0#$C9#$CE#$C9#$D4#$C9'', 'editor', 40,
    0, 0, False, [acWindow, acSelection]);
  ActionB.Checked := True;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    #$C4#$A6#$D1' '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C1'');
  Check(ActionRegistryFindShortcut(Registry, Ord('x'), ActionModCtrl) = -1,
    #$C4#$A6#$D1' '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$DA#$C1#$CA#$CD#$C1#$A4' shortcut');

  ActionB := BuildAction('Editor.invalid', #$EE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' ID', 'editor', 50,
    0, 0, False, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA' '#$D7#$C5#$CC#$C9#$CB#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');

  ActionB := BuildAction('editor.empty-context', #$E2#$C5#$DA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$D5'', 'editor', 50,
    0, 0, False, []);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$C4#$A6#$D1' '#$C2#$C5#$DA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');

  ActionB := BuildAction('editor.disabled', #$EE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1'', 'editor', 60,
    0, 0, False, [acDesk]);
  ActionB.Availability := aaDisabled;
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  ActionB.DisabledReason := #$D0#$CF#$D4#$D2#$A6#$C2#$C5#$CE' '#$D7#$C9#$C2#$D2#$C1#$CE#$C9#$CA' '#$CF#$C2''''#$A4#$CB#$D4'';
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(not ActionCanRunInContext(ActionB, acDesk),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$D5' '#$C4#$A6#$C0' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9'');

  Check(ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    #$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'', True, Error),
    #$D3#$D4#$C1#$CE' '#$C4#$A6#$A7' '#$CD#$CF#$D6#$CE#$C1' '#$D7#$C9#$CD#$CB#$CE#$D5#$D4#$C9' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD' '#$A6' '#$D0#$CF#$DA#$CE#$C1#$DE#$CB#$CF#$C0'');
  Index := ActionRegistryFindId(Registry, 'editor.build');
  Check((Index = 0) and
    (Registry.Items[Index].Availability = aaDisabled) and
    (Registry.Items[Index].DisabledReason = #$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'') and
    Registry.Items[Index].Checked,
    #$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D3#$D4#$C1#$CE#$D5' '#$CE#$C5' '#$C7#$D5#$C2#$C9#$D4#$D8' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$C1#$C2#$CF' checked');
  Check(not ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    '', False, Error),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(not ActionCanRunInContext(Registry.Items[0], acWindow),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0', '#$C1#$CC#$C5' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(ActionRegistrySetState(Registry, 'editor.build', aaEnabled,
    '', False, Error),
    #$C4#$A6#$C0' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$CE#$CF#$D7#$D5' '#$D5#$D7#$A6#$CD#$CB#$CE#$D5#$D4#$C9'');
  Check(ActionCanRunInContext(Registry.Items[0], acWindow),
    #$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$D5' '#$D3#$D7#$CF#$A4#$CD#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$A6'');
  Check(not ActionCanRunInContext(Registry.Items[0], acDesk),
    #$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$D7#$CF#$C7#$CF' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$D5'');

  Check(ActionRegistryContextCount(Registry, acWindow) = 3,
    #$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$CE#$C5' '#$D0#$C5#$D2#$C5#$D2#$C1#$C8#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7#$CB#$CC#$C0#$DE#$C1#$A4' '#$CA' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6' '#$C4#$A6#$A7'');
  Check(ActionRegistryContextAt(Registry, acWindow, 0, Index) and (Index = 0),
    #$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$C4#$A6#$A7'');
  Check(not ActionRegistryContextAt(Registry, acDesk, 1, Index),
    #$D7#$C9#$C8#$A6#$C4' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(ActionRegistryContextCount(Registry, acIcon) = 0,
    #$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$C2#$C5#$DA' '#$C4#$A6#$CA' '#$CD#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$D5' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'');

  ActionA := Registry.Items[0];
  ActionB := Registry.Items[1];
  Check(ActionCompareOrder(ActionA, ActionB) < 0,
    #$D3#$CF#$D2#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7#$C9#$DA#$CE#$C1#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD' '#$D5' '#$C7#$D2#$D5#$D0#$A6'');

  WriteLn('vy_actions selftest: ', Failures, ' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'');
  if Failures = 0 then
    WriteLn('ACTION-MODEL-SELFTEST-PASS');
  Halt(Failures);
end.
