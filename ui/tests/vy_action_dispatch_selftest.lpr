{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �������� �Ц���ϧ ������������æ� �� �������æ� ������ Ħ�. }
program vy_action_dispatch_selftest;

{$mode objfpc}{$H+}


uses
  vy_actions, vy_action_dispatch;

var
  Actions: TActionRegistry;
  Executors: TActionExecutorRegistry;
  AtomicActions: TActionRegistry;
  AtomicExecutors: TActionExecutorRegistry;
  DuplicateIdActions: TActionRegistry;
  DuplicateIdExecutors: TActionExecutorRegistry;
  ConnectSpecs: array[0..1] of TActionSpec;
  InvalidConnectSpecs: array[0..1] of TActionSpec;
  SingleConnectSpec: array[0..0] of TActionSpec;
  KernelSource, DeviceSource, ServiceSource, AppSource, BadSource: TActionSource;
  DuplicateKernelSource, DuplicateDeviceSource: TActionSource;
  Action: TActionSpec;
  SavedExecutor: TActionExecutorEntry;
  Error: TActionError;
  Checks, Failures: LongInt;
  ActionIndex, LastActionIndex, LastOwner, LastExecutor: LongInt;
  Calls, ActionsRemoved: LongInt;
  ExecutorRemoved, CallbackAccept: Boolean;
  DispatchResult: TActionDispatchResult;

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

function BuildAction(const Identifier, Caption: string;
  Contexts: TActionContexts): TActionSpec;
begin
  Result := Default(TActionSpec);
  Result.Identifier := Identifier;
  Result.Caption := Caption;
  Result.Group := 'test';
  Result.Order := 10;
  Result.Contexts := Contexts;
  Result.Availability := aaEnabled;
end;

function RecordCall(ExecutorKind, OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  LastExecutor := ExecutorKind;
  LastOwner := OwnerContext;
  LastActionIndex := Index;
  Result := CallbackAccept;
end;

function ExecuteKernel(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(1, OwnerContext, Index);
end;

function ExecuteDevice(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(2, OwnerContext, Index);
end;

function ExecuteService(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(3, OwnerContext, Index);
end;

function ExecuteApplication(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(4, OwnerContext, Index);
end;

begin
  Checks := 0;
  Failures := 0;
  Calls := 0;
  LastExecutor := 0;
  LastOwner := -1;
  LastActionIndex := -1;
  CallbackAccept := True;
  BadSource.Kind := askUnowned;
  BadSource.Identifier := '';
  ActionRegistryInit(Actions);
  ActionExecutorRegistryInit(Executors);

  Check('����������� ������� ����, ��������, ������ � ��������',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));

  Action := BuildAction('kernel.input.resume', '���������� �צ�', [acDesk, acWindow]);
  Check('Ħ� ���� � � �Ц������ �Ť��Ҧ',
    ActionRegistryRegisterFromSource(Actions, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', '������� �������',
    [acWindow, acIcon]);
  Check('Ħ� �������� � � �Ц������ �Ť��Ҧ',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', '�ͦ���� �����',
    [acWindow]);
  Check('����� Ħ� ���� ������ �������� �Ť���դ����',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', '��''������ ������',
    [acDesk, acWindow]);
  Check('Ħ� ������ � � �Ц������ �Ť��Ҧ',
    ActionRegistryRegisterFromSource(Actions, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', '�������', [acWindow, acSelection]);
  Check('Ħ� �������� � � �Ц������ �Ť��Ҧ',
    ActionRegistryRegisterFromSource(Actions, AppSource, Action, Error));
  Check('�Ӧ ������� �������������� ���� �Ť���', Actions.Count = 5);

  Check('צ�''����� �������� �������� צ����Ѥ����',
    not ActionExecutorRegister(Executors, KernelSource, -1, @ExecuteKernel, Error));
  Check('צ����� �� �Ť���դ ���������',
    Executors.Count = 0);
  Check('���������� ���� �Ť���դ����',
    ActionExecutorRegister(Executors, KernelSource, 11, @ExecuteKernel, Error));
  Check('���������� �������� �Ť���դ����',
    ActionExecutorRegister(Executors, DeviceSource, 22, @ExecuteDevice, Error));
  Check('���������� �������� �Ť���դ����',
    ActionExecutorRegister(Executors, AppSource, 44, @ExecuteApplication, Error));
  Check('������ ���� �� ��� ���������', Executors.Count = 3);

  Check('����������� ���������� ������� צ����Ѥ����',
    not ActionExecutorRegister(Executors, DeviceSource, 99, @ExecuteDevice, Error));
  Check('������� ������������ ��������� ��������', Error <> '');
  Check('���������� ��� ��������� צ����Ѥ����',
    not ActionExecutorRegister(Executors, ServiceSource, 33, nil, Error));
  Check('צ����� �� ����� �����Φ� ����������', Executors.Count = 3);

  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('Ħ� ���� �������� �� ���� ���������', DispatchResult = adrExecuted);
  Check('���������� �����դ �צ� �������� � ����� Ħ�',
    (LastExecutor = 1) and (LastOwner = 11) and
    (LastActionIndex = ActionIndex) and (ActionIndex = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('Ħ� �������� �������� �� ���� ���������', DispatchResult = adrExecuted);
  Check('���������� �������� �����դ �צ� ��������',
    (LastExecutor = 2) and (LastOwner = 22) and (ActionIndex = 1));

  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acSelection, ActionIndex);
  Check('Ħ� �������� �������� �� �� ���������', DispatchResult = adrExecuted);
  Check('���������� �������� �����դ �צ� ��������',
    (LastExecutor = 4) and (LastOwner = 44) and (ActionIndex = 4));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'service.network.connect', acDesk, ActionIndex);
  Check('��� ��������� Ħ� �� �����դ����',
    (DispatchResult = adrNoExecutor) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('���� ������� �� ���� �������� Ħ� ��������',
    (DispatchResult = adrWrongOwner) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acDesk, ActionIndex);
  Check('��������� �� �������� �� �������� Ħ�',
    (DispatchResult = adrWrongContext) and (Calls = 0));

  Check('������� ���� �������� ���� Ħ�',
    ActionRegistrySetStateFromSource(Actions, DeviceSource,
      'device.gp107.display.reset', aaDisabled, '������� �� �������',
      False, Error));
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('�������� Ħ� �� �������� �� ���������',
    (DispatchResult = adrDisabled) and (Calls = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.unknown', acWindow, ActionIndex);
  Check('��צ���� Ħ� צ����Ѥ����', DispatchResult = adrUnknownAction);
  Check('��צ���� Ħ� �� ��� �������', ActionIndex = -1);
  DispatchResult := ActionDispatch(Actions, Executors, BadSource,
    'device.gp107.display.mode', acWindow, ActionIndex);
  Check('����������� ������� צ����Ѥ����', DispatchResult = adrInvalidSource);

  Executors.Count := ActionMax + 1;
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('����������� �Ť��� צ����Ѥ���� �� �������',
    (DispatchResult = adrInvalidRegistry) and (Calls = 0));
  Executors.Count := 3;

  CallbackAccept := False;
  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acWindow, ActionIndex);
  Check('צ����� ��������� ������������ �������', DispatchResult = adrRejected);
  Check('���������� �����Ħ ������� ������', LastExecutor = 4);
  CallbackAccept := True;

  Executors.Count := ActionMax + 1;
  Check('����������� �Ť��� �������æ� �����Ѥ צ�''�������',
    not ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('צ����� צ�''������� �� �ͦ��� �Ť��� Ħ�',
    (Actions.Count = 5) and (ActionsRemoved = 0) and
    (not ExecutorRemoved));
  Executors.Count := 3;

  Check('צ�''������� �������� ��������� ��Φ�� �����æ��',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('צ�''������� �������� ����צ Ħ� �������� � ���������',
    (ActionsRemoved = 2) and ExecutorRemoved);
  Check('Ц��� צ�''������� Ħ� �������� ������',
    (ActionRegistryFindId(Actions, 'device.gp107.display.reset') < 0) and
    (ActionRegistryFindId(Actions, 'device.gp107.display.mode') < 0));
  Check('Ц��� צ�''������� �Ť���� ����������',
    (Actions.Count = 3) and (Executors.Count = 2));
  Check('��ۦ ������� �������� Ħ� � �������æ�',
    (ActionRegistryFindId(Actions, 'kernel.input.resume') >= 0) and
    (ActionRegistryFindId(Actions, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Actions, 'app.editor.build') >= 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('צ�''������ ������� ¦���� �� ���� ���������� ��ϧ Ħ�',
    (DispatchResult = adrUnknownAction) and (Calls = 0));

  Check('�������� צ�''������� � ���������',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  SavedExecutor := Executors.Items[1];
  Executors.Items[1] := Executors.Items[0];
  Calls := 0;
  Check('�������� ������� ������ �Ť��� �������æ� ��Ħ����� ��� �������',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('������������� �Ť��� �� �������� ������� ���������', Calls = 0);
  Check('������������� �Ť��� ����դ צ�''������� �� �ͦ�� Ħ�',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Check('�Ť����æ� ����դ���� ��� �������������� �Ť����',
    (not ActionExecutorRegister(Executors, ServiceSource, 66,
      @ExecuteService, Error)) and (Executors.Count = 2));
  Executors.Items[1] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Execute := nil;
  Calls := 0;
  Check('�����Φ� ����� ��������� ������ �Ť��� ��Ħ����� ��� �������',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('�����Φ� ���������� �� �������� ����������� ����', Calls = 0);
  Check('�����Φ� ���������� ����դ צ�''������� �� �ͦ�� Ħ�',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].OwnerContext := -1;
  Calls := 0;
  Check('צ�''����� �������� � ����Ӧ ������ �Ť��� ��Ħ�����',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('צ�''����� �������� ����դ צ�''������� ��� �������ϧ �ͦ��',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Source := BadSource;
  Calls := 0;
  Check('���������� ������� � ����Ӧ ������ �Ť��� ��Ħ�����',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('���������� ������� ����դ צ�''������� ��� �������ϧ �ͦ��',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  ActionRegistryInit(AtomicActions);
  ActionExecutorRegistryInit(AtomicExecutors);
  ConnectSpecs[0] := BuildAction('device.atomic.first', '����� Ħ�',
    [acWindow]);
  ConnectSpecs[1] := BuildAction('device.atomic.second', '����� Ħ�',
    [acWindow]);
  Check('Ц�''������� �������� ����� Ħ� �� ���������',
    ActionSourceConnect(AtomicActions, AtomicExecutors, DeviceSource,
      ConnectSpecs, 55, @ExecuteDevice, Error) and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));
  DispatchResult := ActionDispatch(AtomicActions, AtomicExecutors,
    DeviceSource, 'device.atomic.second', acWindow, ActionIndex);
  Check('�������� Ц�''������� ���������� ��� ���� ���������� Ħ�',
    (DispatchResult = adrExecuted) and (LastOwner = 55) and
    (LastActionIndex = 1));

  InvalidConnectSpecs[0] := BuildAction('service.network.new',
    '���� Ħ�', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('Bad.ID',
    '����������� ������Ʀ����� �� ������� ���æ', [acWindow]);
  Check('������� ����ϧ Ħ� צ����Ѥ ��� Ц�''�������',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('������צ Ħ� �� ���������� �� ��������� � �������צ �Ť����',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.new') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.key.first',
    '����� Ħ� � ���צ���', [acWindow]);
  InvalidConnectSpecs[0].Shortcut.Present := True;
  InvalidConnectSpecs[0].Shortcut.Key := Ord('x');
  InvalidConnectSpecs[0].Shortcut.Modifiers := ActionModCtrl;
  InvalidConnectSpecs[1] := BuildAction('service.network.key.second',
    '����� Ħ� � Ԧ�� ����� ���צ���', [acWindow]);
  InvalidConnectSpecs[1].Shortcut := InvalidConnectSpecs[0].Shortcut;
  Check('�������� ���������� � ����Ҧ צ����Ѥ ��� Ц�''�������',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('����̦�� � ����Ҧ �� ����� ����ϧ Ħ�',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.key.first') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.same-id',
    '����� ����������', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('service.network.same-id',
    '����� ����������', [acWindow]);
  Check('��������� ������Ʀ����� �������Φ ������ צ����Ѥ���� ��������',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('��������� ������Ʀ����� �� ����� �������ϧ Ħ�',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  AtomicActions.Items[0].Shortcut.Present := True;
  AtomicActions.Items[0].Shortcut.Key := Ord('q');
  AtomicActions.Items[0].Shortcut.Modifiers := ActionModCtrl;
  SingleConnectSpec[0] := BuildAction('service.network.existing-key',
    '�� � ��� �������� �����������', [acWindow]);
  SingleConnectSpec[0].Shortcut := AtomicActions.Items[0].Shortcut;
  Check('����������, ��� ������� �Ť�����, צ����Ѥ Ц�''�������',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error));
  Check('����̦�� �� ������� �Ť����� �� ����� �������ϧ Ħ�',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.existing-key') < 0));
  AtomicActions.Items[0].Shortcut := Default(TActionShortcut);

  SingleConnectSpec[0] := BuildAction('device.atomic.first',
    '����� ����� ��������� ID ������ �������', [acWindow]);
  Check('צ����Φ� ���������� צ����Ѥ Ц�''�������',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, nil, Error));
  Check('צ����Φ� ���������� �� ����� �������ϧ Ħ�',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.pending') < 0));

  Check('�����Φ� ��¦� Ħ� �� ������� ���������� �������',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      [], 66, @ExecuteService, Error) = False);
  Check('�������� Ц�''������� ������Ѥ ��������� ID ������ �������',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error) and
    (AtomicActions.Count = 3) and (AtomicExecutors.Count = 2));
  Check('��������� ID ͦ� ��������� �����դ���� ������� ����������',
    (ActionDispatch(AtomicActions, AtomicExecutors, ServiceSource,
      'device.atomic.first', acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 66) and (LastExecutor = 3));
  Check('צ�''������� �������� ����� Ц�''������ ������',
    ActionSourceDisconnect(AtomicActions, AtomicExecutors, ServiceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  Check('����̦���� �������� צ�����Ѥ ��� �������',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acIcon, ActionIndex) = adrWrongContext);

  ActionRegistryInit(DuplicateIdActions);
  ActionExecutorRegistryInit(DuplicateIdExecutors);
  Check('����������� Ҧ�Φ ���� ������ � ��������� ������',
    ActionSourceCreate(askKernel, 'shared', DuplicateKernelSource, Error) and
    ActionSourceCreate(askDevice, 'shared', DuplicateDeviceSource, Error));
  Action := BuildAction('shared.command', '������� ����', [acWindow]);
  Check('���� �Ť���դ �Ц����� ��������� ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateKernelSource, Action, Error));
  Action := BuildAction('shared.command', '������� ��������', [acWindow]);
  Check('������� ���� ���� ��� ����� ��������� ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateDeviceSource, Action, Error));
  Check('������ �������� ����� �������� ���������',
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateKernelSource,
      71, @ExecuteKernel, Error) and
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateDeviceSource,
      72, @ExecuteDevice, Error));
  Calls := 0;
  Check('��������� ��������� ������� ���� �� ����� ������� �� ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateKernelSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 1) and (LastOwner = 71) and (Calls = 1));
  Check('��������� ��������� ������� �������� � ��� ����� ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateDeviceSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 2) and (LastOwner = 72) and (Calls = 2));
  Check('���Ԥ ������� �� ���� �������� ����� �Ц����� ID',
    ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      ServiceSource, 'shared.command', acWindow, ActionIndex) = adrWrongOwner);

  WriteLn('vy_action_dispatch selftest: ', Checks, ' ����צ���, ',
    Failures, ' �������');
  if Failures = 0 then
    WriteLn('ACTION-DISPATCH-SELFTEST-PASS');
  Halt(Failures);
end.