{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест походження д╕й: програми, ядро, драйвери та служби користуються одним ре╓стром. }
program vy_actions_source_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  vy_actions, vy_actions_search;

type
  TRepeatToken = string[63];

var
  Registry: TActionRegistry;
  KernelSource, DeviceSource, ServiceSource, AppSource, SameIdOtherKind: TActionSource;
  InvalidSource, FoundSource: TActionSource;
  Action, ConflictingAction, LegacyAction: TActionSpec;
  Error: TActionError;
  Removed, Failures, Checks: LongInt;
  Search: TActionSearchResult;

function RepeatToken(C: Char; Count: LongInt): TRepeatToken;
var
  N: LongInt;
begin
  Result := '';
  for N := 1 to Count do
    Result := Result + C;
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

function BuildAction(const Identifier, Caption, Group: string;
  Order, Key, Modifiers: LongInt; HasShortcut: Boolean;
  Contexts: TActionContexts): TActionSpec;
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
  Checks := 0;
  Failures := 0;
  ActionRegistryInit(Registry);
  Check(#$A4#$C4#$C9#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'', Registry.Count = 0);

  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D1#$C4#$D2#$C1'',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error));
  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error));
  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D3#$CC#$D5#$D6#$C2#$C9'',
    ActionSourceCreate(askService, 'network', ServiceSource, Error));
  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'',
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$A6' '#$D4#$C9#$D0', '#$A6' '#$CE#$C1#$DA#$D7#$D5'',
    not ActionSourceEqual(DeviceSource, ServiceSource));

  Check(#$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9'',
    not ActionSourceCreate(askUnowned, 'ghost', InvalidSource, Error));
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionSourceCreate(askDevice, 'bad device', InvalidSource, Error));
  Check(#$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$D2#$A6#$D7#$CE#$C5' '#$D3#$C1#$CD#$CF#$CD#$D5' '#$D3#$CF#$C2#$A6'',
    not ActionSourceEqual(InvalidSource, InvalidSource));
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D0#$CF#$CE#$C1#$C4' 31 '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionSourceCreate(askDevice,
      RepeatToken('a', ActionSourceIdentifierMax + 1), InvalidSource, Error));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionSourceCreate(askKernel, '', InvalidSource, Error));

  Action := BuildAction('kernel.input.keyboard', #$F3#$D4#$C1#$CE' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9'',
    'input', 10, 0, 0, False, [acDesk, acWindow]);
  Check(#$D1#$C4#$D2#$CF' '#$D0#$D5#$C2#$CC#$A6#$CB#$D5#$A4' '#$C4#$A6#$C0' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    ActionRegistryRegisterFromSource(Registry, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', #$F3#$CB#$C9#$CE#$D5#$D4#$C9' '#$C4#$C9#$D3#$D0#$CC#$C5#$CA'',
    'display', 10, Ord('r'), ActionModCtrl or ActionModAlt, True,
    [acWindow, acIcon]);
  Check(#$C4#$D2#$C1#$CA#$D7#$C5#$D2' '#$D0#$D5#$C2#$CC#$A6#$CB#$D5#$A4' '#$D0#$C5#$D2#$DB#$D5' '#$C4#$A6#$C0'',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', #$FA#$CD#$A6#$CE#$C9#$D4#$C9' '#$D2#$C5#$D6#$C9#$CD'',
    'display', 20, 0, 0, False, [acWindow]);
  Check(#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2' '#$D0#$D5#$C2#$CC#$A6#$CB#$D5#$A4' '#$C4#$D2#$D5#$C7#$D5' '#$C4#$A6#$C0'',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', #$F0#$A6#$C4''''#$A4#$C4#$CE#$C1#$D4#$C9' '#$CD#$C5#$D2#$C5#$D6#$D5'',
    'network', 10, 0, 0, False, [acDesk, acWindow]);
  Check(#$D3#$CC#$D5#$D6#$C2#$C1' '#$D0#$D5#$C2#$CC#$A6#$CB#$D5#$A4' '#$C4#$A6#$C0' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    ActionRegistryRegisterFromSource(Registry, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', #$FA#$A6#$C2#$D2#$C1#$D4#$C9'',
    'editor', 10, Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D0#$D5#$C2#$CC#$A6#$CB#$D5#$A4' '#$C4#$A6#$C0' '#$D5' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    ActionRegistryRegisterFromSource(Registry, AppSource, Action, Error));

  Check(#$D5#$D3#$A6' '#$DE#$CF#$D4#$C9#$D2#$C9' '#$D4#$C9#$D0#$C9' '#$C4#$D6#$C5#$D2#$C5#$CC' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$C0#$D4#$D8#$D3#$D1' '#$CF#$C4#$CE#$C9#$CD' '#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$CD'',
    Registry.Count = 5);
  Check(#$D0#$CF#$DB#$D5#$CB' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$C4#$A6#$C0' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$C2#$C5#$DA' '#$CF#$CB#$D2#$C5#$CD#$CF#$C7#$CF' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5'',
    ActionRegistryFindId(Registry, 'device.gp107.display.reset') = 1);
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D7#$D3#$A6#$C8' '#$C4#$D6#$C5#$D2#$C5#$CC' '#$CD#$C1#$C0#$D4#$D8' '#$D3#$D0#$A6#$CC#$D8#$CE#$D5' '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$A6#$D3#$D4#$D8'',
    (ActionRegistryFindShortcut(Registry, Ord('r'),
      ActionModCtrl or ActionModAlt) = 1) and
    (ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 4));
  Check(#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$C9' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C5#$DA#$C1#$CC#$C5#$D6#$CE#$C9#$CD#$C9' '#$D7#$A6#$C4' '#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1'',
    (ActionRegistryContextCount(Registry, acWindow) = 5) and
    (ActionRegistryContextCount(Registry, acIcon) = 1));

  Check(#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$D1#$C4#$D2#$C1' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    ActionRegistrySourceAt(Registry, 0, FoundSource) and
    ActionSourceEqual(FoundSource, KernelSource));
  Check(#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, DeviceSource));
  Check(#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$D3#$CC#$D5#$D6#$C2#$C9' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    ActionRegistrySourceAt(Registry, 3, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check(#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    ActionRegistrySourceAt(Registry, 4, FoundSource) and
    ActionSourceEqual(FoundSource, AppSource));
  Check(#$DA#$C1#$D0#$C9#$D4' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5' '#$CE#$C5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF'',
    not ActionRegistrySourceAt(Registry, Registry.Count, FoundSource));

  ConflictingAction := BuildAction('device.gp107.display.reset',
    #$EB#$CF#$CE#$C6#$CC#$A6#$CB#$D4#$CE#$C9#$CA' '#$D0#$CF#$D7#$D4#$CF#$D2'', 'other', 10, 0, 0, False, [acWindow]);
  Check(#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$CF' '#$DA#$C1#$CA#$CE#$D1#$D4#$C9' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' ID',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      ConflictingAction, Error));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2' '#$D7#$CC#$C1#$D3#$CE#$CF#$C7#$CF' ID '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    Registry.Count = 5);
  ConflictingAction := BuildAction('device.gp107.display.other',
    #$B6#$CE#$DB#$C1' '#$C4#$A6#$D1' '#$DA' '#$D4#$A6#$A4#$C0' '#$D3#$C1#$CD#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', 'display', 30,
    Ord('r'), ActionModCtrl or ActionModAlt, True, [acWindow]);
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C5' '#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1' '#$DA' '#$A6#$CE#$DB#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'',
    not ActionRegistryRegisterFromSource(Registry, ServiceSource,
      ConflictingAction, Error) and (Registry.Count = 5));

  Check(#$CE#$C5'-'#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$DA#$CD#$A6#$CE#$C9#$D4#$C9' '#$C4#$A6#$C0' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    not ActionRegistrySetStateFromSource(Registry, ServiceSource,
      'device.gp107.display.reset', aaDisabled, #$DE#$D5#$D6#$C1' '#$C4#$A6#$D1'', False, Error));
  Check(#$D3#$D4#$C1#$D2#$C9#$CA' setter '#$CE#$C5' '#$CF#$C2#$C8#$CF#$C4#$C9#$D4#$D8' '#$D7#$CC#$C1#$D3#$CE#$A6#$D3#$D4#$D8'',
    not ActionRegistrySetState(Registry, 'device.gp107.display.reset',
      aaDisabled, #$CF#$C2#$C8#$A6#$C4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1'', False, Error));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6#$D3#$D4#$D8'',
    Registry.Items[1].Availability = aaEnabled);

  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$D7#$C9#$CD#$C9#$CB#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$C4#$A6#$C0' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD'',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaDisabled,
      #$C4#$C9#$D3#$D0#$CC#$C5#$CA' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4'', True, Error));
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0' '#$D7' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$A6'',
    ActionRegistryContextCount(Registry, acIcon) = 1);
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$D4#$C9#$D3#$D1'',
    not ActionCanRunInContext(Registry.Items[1], acIcon));
  Search := ActionSearch(Registry, 'device.gp107.display.reset');
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D0#$CF#$DB#$D5#$CB' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$D5' '#$C4#$A6#$C0' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    (Search.Count = 1) and (Search.Hits[0].Index = 1) and
    (Registry.Items[Search.Hits[0].Index].Availability = aaDisabled));
  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$CD#$CF#$D6#$C5' '#$DA#$CE#$CF#$D7#$D5' '#$D7#$D7#$A6#$CD#$CB#$CE#$D5#$D4#$C9' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$C4#$A6#$C0'',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$CE#$A6#$D3#$D4#$D8'',
    ActionCanRunInContext(Registry.Items[1], acWindow));

  LegacyAction := BuildAction('legacy.compat', #$F0#$C5#$D2#$C5#$C8#$A6#$C4#$CE#$C1' '#$C4#$A6#$D1'',
    'legacy', 10, 0, 0, False, [acWindow]);
  LegacyAction.Source := DeviceSource;
  Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$CF#$DE#$C9#$DD#$D5#$A4' '#$DE#$D5#$D6#$C9#$CA' Source '#$DA' '#$D7#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$DA#$C1#$D0#$C9#$D3#$D5'',
    ActionRegistryRegister(Registry, LegacyAction, Error));
  Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4#$CE#$C1' '#$C4#$A6#$D1' '#$D1#$D7#$CE#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1'',
    not ActionRegistrySourceAt(Registry, Registry.Count - 1, FoundSource));
  Check(#$D3#$D4#$C1#$D2#$C9#$CA' setter '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D3#$D5#$CD#$A6#$D3#$CE#$A6#$D3#$D4#$D8' '#$C4#$CC#$D1' unowned-'#$C4#$A6#$CA'',
    ActionRegistrySetState(Registry, 'legacy.compat', aaDisabled,
      #$D3#$D4#$C1#$D2#$C9#$CA' '#$C1#$C4#$C1#$D0#$D4#$C5#$D2'', False, Error));

  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$C9#$CA' ID '#$A6#$CE#$DB#$CF#$C7#$CF' '#$D4#$C9#$D0#$D5' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C9#$CA'',
    ActionSourceCreate(askApplication, 'network', SameIdOtherKind, Error));
  ConflictingAction := BuildAction('service.network.connect',
    #$EB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA' '#$D4#$C1#$CB#$C9#$CD' '#$D3#$C1#$CD#$C9#$CD' ID', 'network', 15, 0, 0, False,
    [acWindow]);
  Check(#$D2#$A6#$DA#$CE#$A6' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C9' '#$CD#$CF#$D6#$D5#$D4#$D8' '#$CD#$C1#$D4#$C9' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$C9#$CA' ID',
    ActionRegistryRegisterFromSource(Registry, SameIdOtherKind,
      ConflictingAction, Error) and (Registry.Count = 7));
  Check(#$D0#$CF#$DB#$D5#$CB' '#$DA#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF#$CD' '#$D2#$CF#$DA#$D2#$A6#$DA#$CE#$D1#$A4' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$A6' ID',
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, KernelSource,
      'service.network.connect') = -1));
  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CC#$C9#$DB#$C5' '#$D3#$D7#$CF#$C0' '#$C4#$A6#$C0' '#$DA' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CD' ID',
    ActionRegistrySetStateFromSource(Registry, SameIdOtherKind,
      'service.network.connect', aaDisabled, #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C1'',
      False, Error) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      SameIdOtherKind, 'service.network.connect')].Availability = aaDisabled) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      ServiceSource, 'service.network.connect')].Availability = aaEnabled));
  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$A6#$CE#$DB#$CF#$C7#$CF' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CC#$C9#$DB#$C5' '#$CA#$CF#$C7#$CF' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' ID',
    ActionRegistryRemoveSource(Registry, SameIdOtherKind, Removed, Error) and
    (Removed = 1) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') = -1) and
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0));

  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF' '#$D7#$C9#$CC#$D5#$DE#$C1#$A4' '#$CF#$C2#$C9#$C4#$D7#$A6' '#$CA#$CF#$C7#$CF' '#$C4#$A6#$A7'',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 2));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$DA#$CE#$C9#$CB#$C1#$C0#$D4#$D8'',
    (ActionRegistryFindId(Registry, 'device.gp107.display.reset') = -1) and
    (ActionRegistryFindId(Registry, 'device.gp107.display.mode') = -1));
  Check(#$C4#$A6#$A7' '#$D1#$C4#$D2#$C1', '#$D3#$CC#$D5#$D6#$C2#$C9', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D4#$C1' unowned '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1'',
    (Registry.Count = 4) and
    (ActionRegistryFindId(Registry, 'kernel.input.keyboard') >= 0) and
    (ActionRegistryFindId(Registry, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Registry, 'app.editor.build') >= 0) and
    (ActionRegistryFindId(Registry, 'legacy.compat') >= 0));
  Check(#$CB#$CF#$CD#$D0#$C1#$CB#$D4#$C1#$C3#$A6#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D2#$C5#$DB#$D4#$C9' '#$C4#$A6#$CA'',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$A4' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CD' '#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$CC#$D5#$DE#$C1#$A4'',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 0));
  Check(#$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CC#$D5#$DE#$C1#$D4#$C9' '#$C4#$A6#$A7'',
    not ActionRegistryRemoveSource(Registry, InvalidSource, Removed, Error));

  Action := BuildAction('device.gp107.display.reset', #$F3#$CB#$C9#$CE#$D5#$D4#$C9' '#$C4#$C9#$D3#$D0#$CC#$C5#$CA'',
    'display', 10, 0, 0, False, [acWindow]);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CD#$CF#$D6#$C5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$D7#$C1#$D4#$C9#$D3#$D1' '#$DA#$CE#$CF#$D7#$D5'',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$D7#$CC#$C1#$D3#$CE#$A6#$D3#$D4#$D8'',
    ActionRegistrySourceAt(Registry,
      ActionRegistryFindId(Registry, 'device.gp107.display.reset'),
      FoundSource) and ActionSourceEqual(FoundSource, DeviceSource));

  Check(#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C1' '#$C4#$A6#$D1' '#$D7#$A6#$C4' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF'',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      BuildAction('Bad.ID', #$F0#$CF#$C7#$C1#$CE#$CF'', 'display', 30, 0, 0, False,
        [acWindow]), Error));
  Check(#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$DA#$C2#$A6#$CC#$D8#$DB#$D5#$A4' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB'',
    Registry.Count = 5);

  WriteLn('vy_actions_source selftest: ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ',
    Failures, ' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'');
  if Failures = 0 then
    WriteLn('ACTION-SOURCE-SELFTEST-PASS');
  Halt(Failures);
end.