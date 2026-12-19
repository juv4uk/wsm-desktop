{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �������� ���������� Ħ�: ��������, ����, �������� �� ������ ������������ ����� �Ť�����. }
program vy_actions_source_selftest;

{$mode objfpc}{$H+}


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
  Check('������ �Ť��� ����������� �����Φ�', Registry.Count = 0);

  Check('����������� ������� ����',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error));
  Check('����������� ������� ��������',
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error));
  Check('����������� ������� ������',
    ActionSourceCreate(askService, 'network', ServiceSource, Error));
  Check('����������� ������� ��������',
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));
  Check('�������Φ��� ͦ����� � ���, � �����',
    not ActionSourceEqual(DeviceSource, ServiceSource));

  Check('����������� ������� �� ����� ��������',
    not ActionSourceCreate(askUnowned, 'ghost', InvalidSource, Error));
  Check('������Ʀ����� ������� � ���¦��� צ����Ѥ����',
    not ActionSourceCreate(askDevice, 'bad device', InvalidSource, Error));
  Check('����������� ������� �� Ҧ��� ������ ��¦',
    not ActionSourceEqual(InvalidSource, InvalidSource));
  Check('������Ʀ����� ������� ����� 31 ������ צ����Ѥ����',
    not ActionSourceCreate(askDevice,
      RepeatToken('a', ActionSourceIdentifierMax + 1), InvalidSource, Error));
  Check('�����Φ� ������Ʀ����� ������� צ����Ѥ����',
    not ActionSourceCreate(askKernel, '', InvalidSource, Error));

  Action := BuildAction('kernel.input.keyboard', '���� ���צ�����',
    'input', 10, 0, 0, False, [acDesk, acWindow]);
  Check('���� ���̦�դ Ħ� � �Ц����� �Ť���',
    ActionRegistryRegisterFromSource(Registry, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', '������� �������',
    'display', 10, Ord('r'), ActionModCtrl or ActionModAlt, True,
    [acWindow, acIcon]);
  Check('������� ���̦�դ ����� Ħ�',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', '�ͦ���� �����',
    'display', 20, 0, 0, False, [acWindow]);
  Check('��� ����� ������� ���̦�դ ����� Ħ�',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', '��''������ ������',
    'network', 10, 0, 0, False, [acDesk, acWindow]);
  Check('������ ���̦�դ Ħ� � �Ц����� �Ť���',
    ActionRegistryRegisterFromSource(Registry, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', '�������',
    'editor', 10, Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check('�������� ���̦�դ Ħ� � ��� ����� �Ť���',
    ActionRegistryRegisterFromSource(Registry, AppSource, Action, Error));

  Check('�Ӧ ������ ���� ������ ������������ ����� �Ť�����',
    Registry.Count = 5);
  Check('����� ������ Ħ� �������� ��� �������� �Ť����',
    ActionRegistryFindId(Registry, 'device.gp107.display.reset') = 1);
  Check('���צۦ �Ӧ� ������ ����� �Ц���� �Φ����Φ���',
    (ActionRegistryFindShortcut(Registry, Ord('r'),
      ActionModCtrl or ActionModAlt) = 1) and
    (ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 4));
  Check('��������� ��������� ����������� צ� ����������',
    (ActionRegistryContextCount(Registry, acWindow) = 5) and
    (ActionRegistryContextCount(Registry, acIcon) = 1));

  Check('���������� Ħ� ���� ���������',
    ActionRegistrySourceAt(Registry, 0, FoundSource) and
    ActionSourceEqual(FoundSource, KernelSource));
  Check('���������� Ħ� �������� ���������',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, DeviceSource));
  Check('���������� Ħ� ������ ���������',
    ActionRegistrySourceAt(Registry, 3, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('���������� Ħ� �������� ���������',
    ActionRegistrySourceAt(Registry, 4, FoundSource) and
    ActionSourceEqual(FoundSource, AppSource));
  Check('����� ���� ������ �Ť���� �� �������� �������',
    not ActionRegistrySourceAt(Registry, Registry.Count, FoundSource));

  ConflictingAction := BuildAction('device.gp107.display.reset',
    '����̦����� ������', 'other', 10, 0, 0, False, [acWindow]);
  Check('�� ���� ������� �� ���� �������� ������� ������� ID',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      ConflictingAction, Error));
  Check('������ �������� ID �� �ͦ��� �Ц����� �Ť���',
    Registry.Count = 5);
  ConflictingAction := BuildAction('device.gp107.display.other',
    '���� Ħ� � Ԧ�� ����� ���צ���', 'display', 30,
    Ord('r'), ActionModCtrl or ActionModAlt, True, [acWindow]);
  Check('�Ц����� �Ť��� צ����Ѥ �������� ���������� � ������ �������',
    not ActionRegistryRegisterFromSource(Registry, ServiceSource,
      ConflictingAction, Error) and (Registry.Count = 5));

  Check('��-������� �� ���� �ͦ���� Ħ� ��������',
    not ActionRegistrySetStateFromSource(Registry, ServiceSource,
      'device.gp107.display.reset', aaDisabled, '���� Ħ�', False, Error));
  Check('������ setter �� �������� ����Φ���',
    not ActionRegistrySetState(Registry, 'device.gp107.display.reset',
      aaDisabled, '��Ȧ� ��������', False, Error));
  Check('צ����� �� �ͦ���� ������Φ���',
    Registry.Items[1].Availability = aaEnabled);

  Check('������� ������� ������ Ħ� � ����������',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaDisabled,
      '������� �� צ���צ���', True, Error));
  Check('�������� Ħ� ��������� ������� � �������Ԧ',
    ActionRegistryContextCount(Registry, acIcon) = 1);
  Check('�������� Ħ� �� ���� ������������',
    not ActionCanRunInContext(Registry.Items[1], acIcon));
  Search := ActionSearch(Registry, 'device.gp107.display.reset');
  Check('�Ц����� ����� ��������� �������� Ħ� ��������',
    (Search.Count = 1) and (Search.Hits[0].Index = 1) and
    (Registry.Items[Search.Hits[0].Index].Availability = aaDisabled));
  Check('������� ���� ����� �צ������ ������ Ħ�',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));
  Check('�������� �צ������� צ������� ��������Φ���',
    ActionCanRunInContext(Registry.Items[1], acWindow));

  LegacyAction := BuildAction('legacy.compat', '����Ȧ��� Ħ�',
    'legacy', 10, 0, 0, False, [acWindow]);
  LegacyAction.Source := DeviceSource;
  Check('����Ȧ��� �Ť����æ� ����դ ����� Source � �Ȧ����� ������',
    ActionRegistryRegister(Registry, LegacyAction, Error));
  Check('����Ȧ��� Ħ� ���� ��������� ��� ��������',
    not ActionRegistrySourceAt(Registry, Registry.Count - 1, FoundSource));
  Check('������ setter ���Ҧ��� ��ͦ�Φ��� ��� unowned-Ħ�',
    ActionRegistrySetState(Registry, 'legacy.compat', aaDisabled,
      '������ �������', False, Error));

  Check('���������� ��������� ID ������ ���� ������� ����������',
    ActionSourceCreate(askApplication, 'network', SameIdOtherKind, Error));
  ConflictingAction := BuildAction('service.network.connect',
    '������� �������� � ����� ����� ID', 'network', 15, 0, 0, False,
    [acWindow]);
  Check('Ҧ�Φ �������� ������ ���� ��������� ��������� ID',
    ActionRegistryRegisterFromSource(Registry, SameIdOtherKind,
      ConflictingAction, Error) and (Registry.Count = 7));
  Check('����� �� �������� ���Ҧ��Ѥ ������צ ID',
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, KernelSource,
      'service.network.connect') = -1));
  Check('������� �ͦ��� ���� ���� Ħ� � ��������� ID',
    ActionRegistrySetStateFromSource(Registry, SameIdOtherKind,
      'service.network.connect', aaDisabled, '�������� �������',
      False, Error) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      SameIdOtherKind, 'service.network.connect')].Availability = aaDisabled) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      ServiceSource, 'service.network.connect')].Availability = aaEnabled));
  Check('צ�''������� ������ �������� �������� ���� ���� ��������� ID',
    ActionRegistryRemoveSource(Registry, SameIdOtherKind, Removed, Error) and
    (Removed = 1) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') = -1) and
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0));

  Check('צ�''������� �������� �������� ������� ����צ ���� Ħ�',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 2));
  Check('Ц��� צ�''������� Ħ� �������� ��������',
    (ActionRegistryFindId(Registry, 'device.gp107.display.reset') = -1) and
    (ActionRegistryFindId(Registry, 'device.gp107.display.mode') = -1));
  Check('Ħ� ����, ������, �������� �� unowned ���������',
    (Registry.Count = 4) and
    (ActionRegistryFindId(Registry, 'kernel.input.keyboard') >= 0) and
    (ActionRegistryFindId(Registry, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Registry, 'app.editor.build') >= 0) and
    (ActionRegistryFindId(Registry, 'legacy.compat') >= 0));
  Check('��������æ� ���Ҧ��� ������� ����� Ħ�',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('�������� צ�''������� � ��������� � Φ���� �� �������',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 0));
  Check('����������� ������� �� ���� �������� Ħ�',
    not ActionRegistryRemoveSource(Registry, InvalidSource, Removed, Error));

  Action := BuildAction('device.gp107.display.reset', '������� �������',
    'display', 10, 0, 0, False, [acWindow]);
  Check('Ц��� צ�''������� ������� ���� ���Ť���������� �����',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));
  Check('�������� �Ť����æ� צ������� ����Φ���',
    ActionRegistrySourceAt(Registry,
      ActionRegistryFindId(Registry, 'device.gp107.display.reset'),
      FoundSource) and ActionSourceEqual(FoundSource, DeviceSource));

  Check('����������� Ħ� צ� ������� צ����Ѥ���� ��������',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      BuildAction('Bad.ID', '������', 'display', 30, 0, 0, False,
        [acWindow]), Error));
  Check('����������� Ħ� �� �¦���դ ̦�������',
    Registry.Count = 5);

  WriteLn('vy_actions_source selftest: ', Checks, ' ����צ���, ',
    Failures, ' �������');
  if Failures = 0 then
    WriteLn('ACTION-SOURCE-SELFTEST-PASS');
  Halt(Failures);
end.