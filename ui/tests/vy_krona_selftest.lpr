{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �������� ������� ����� �����: �������, Ħ� �� �������æ. }
program vy_krona_selftest;

{$mode objfpc}{$H+}


uses
  vy_actions,
  vy_action_dispatch,
  vy_krona;

var
  Krona, OtherKrona: TKrona;
  KernelSource, DeviceSource, AppSource, ServiceSource, OtherSource: TActionSource;
  KernelSpecs: array[0..1] of TActionSpec;
  DeviceSpecs: array[0..0] of TActionSpec;
  ServiceSpecs: array[0..0] of TActionSpec;
  Snapshot, Action: TActionSpec;
  SnapshotRegistry: TActionRegistry;
  Error: TActionError;
  Checks, Failures: LongInt;
  ActionIndex, RegistryIndex, LastOwner, LastActionIndex, Calls: LongInt;
  ActionsRemoved: LongInt;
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
  Result.Group := 'krona';
  Result.Order := 10;
  Result.Contexts := Contexts;
  Result.Availability := aaEnabled;
end;

function RecordCall(OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  LastOwner := OwnerContext;
  LastActionIndex := Index;
  Result := CallbackAccept;
end;

function ExecuteKernel(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(OwnerContext, Index);
end;

function ExecuteDevice(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(OwnerContext, Index);
end;

function ExecuteApplication(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(OwnerContext, Index);
end;

function ExecuteService(OwnerContext, Index: LongInt): Boolean;
begin
  Result := RecordCall(OwnerContext, Index);
end;

begin
  Checks := 0;
  Failures := 0;
  Calls := 0;
  LastOwner := -1;
  LastActionIndex := -1;
  CallbackAccept := True;

  Krona.Init;
  OtherKrona.Init;
  Check('�צ ����� ����� ���������� ���������� ����',
    (Krona.ActionCount = 0) and (OtherKrona.ActionCount = 0));

  Check('����������� ������� ����, �������� � ��������',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askService, 'other', OtherSource, Error));

  KernelSpecs[0] := BuildAction('kernel.input.resume', '���������� �צ�',
    [acDesk, acWindow]);
  KernelSpecs[1] := BuildAction('kernel.input.pause', '����������� �צ�',
    [acWindow]);
  Check('���� Ц�''���դ ��������� �� ���������� ����ϧ Ħ�',
    Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error) and
    (Krona.ActionCount = 0) and (Krona.SourceActionCount(KernelSource) = 0));
  Check('�������� Ц�''������� ���� ������ ������� צ����Ѥ����',
    not Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error));
  Check('Ħ� ��� Ц�''�������� ������� צ����Ѥ����',
    not Krona.RegisterAction(AppSource, KernelSpecs[0], Error) and
    (Krona.ActionCount = 0));
  Check('����� Ħ� ���� ��������� ������ �� �Ц������ �Ť����',
    Krona.RegisterAction(KernelSource, KernelSpecs[0], Error));
  Check('����� Ħ� ���� ��������� ��� �������ϧ �Ť����æ� ���������',
    Krona.RegisterAction(KernelSource, KernelSpecs[1], Error));
  Check('����צ Ħ� ���� �''������� � ��Φ� ���Φ',
    (Krona.ActionCount = 2) and
    (Krona.SourceActionCount(KernelSource) = 2) and
    (Krona.FindAction('kernel.input.resume') = 0) and
    (Krona.FindAction('kernel.input.pause') = 1));
  Check('��������� ������ ������� ڦ�����Ѥ���� � �������� �Ц������ �Ť����',
    Krona.ReadSourceAction(KernelSource, 1, Snapshot, RegistryIndex) and
    (Snapshot.Identifier = 'kernel.input.pause') and (RegistryIndex = 1));
  Check('������� �����դ ��Ц� ���� ������� Ħ�',
    Krona.CopySourceActions(KernelSource, SnapshotRegistry) and
    (SnapshotRegistry.Count = 2) and
    ActionSourceEqual(SnapshotRegistry.Items[0].Source, KernelSource) and
    ActionSourceEqual(SnapshotRegistry.Items[1].Source, KernelSource));
  SnapshotRegistry.Items[0].Caption := '��ͦ����� Ц����';
  Check('�ͦ�� ��Ϥ�æ� �� �ͦ��� �Ц����� �Ť���',
    Krona.ReadAction(0, Snapshot) and
    (Snapshot.Caption = KernelSpecs[0].Caption));

  DeviceSpecs[0] := BuildAction('device.gp107.display.reset',
    '������� �������', [acWindow, acIcon]);
  Check('������� Ц�''���դ���� �� Ԧ�� ���ϧ �����',
    Krona.ConnectSource(DeviceSource, DeviceSpecs, 22,
      @ExecuteDevice, Error));
  Check('�Ť��� ����� ͦ����� Ħ� Ҧ���� ������',
    (Krona.ActionCount = 3) and
    (Krona.FindAction('device.gp107.display.reset') = 2));

  Check('������� Ħ� �������� ��Ц� �� �����',
    Krona.ReadAction(2, Snapshot) and
    (Snapshot.Identifier = 'device.gp107.display.reset') and
    ActionSourceEqual(Snapshot.Source, DeviceSource));
  Snapshot.Caption := '��ͦ����� Ц����';
  Check('�ͦ�� ��Ц� �� �ͦ��� ����� �����',
    Krona.ReadAction(2, Action) and
    (Action.Caption <> Snapshot.Caption));
  Check('�Ŧ������� ������ �� ���������',
    (not Krona.ReadAction(99, Snapshot)) and
    (Snapshot.Identifier = ''));

  Calls := 0;
  DispatchResult := Krona.Dispatch(KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('��������� �����ϧ Ħ� ��������� ����� �����',
    (DispatchResult = adrExecuted) and (Calls = 1) and
    (LastOwner = 11) and (LastActionIndex = 0));
  DispatchResult := Krona.Dispatch(DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('��������� Ħ� �������� ��������� ����� �� ���� �����',
    (DispatchResult = adrExecuted) and (Calls = 2) and
    (LastOwner = 22) and (LastActionIndex = 2));

  Calls := 0;
  Check('���� ������� �� ���� �������� Ħ� ����',
    Krona.Dispatch(DeviceSource, 'kernel.input.resume',
      acDesk, ActionIndex) = adrWrongOwner);
  Check('��צ���צ���� �������� �� �������� �� ���������',
    (Krona.Dispatch(KernelSource, 'kernel.input.resume',
      acIcon, ActionIndex) = adrWrongContext) and (Calls = 0));

  Check('������� �ͦ��� ������Φ��� ��Ϥ� Ħ�',
    Krona.SetActionState(DeviceSource,
      'device.gp107.display.reset', aaDisabled, '������� �� �������',
      False, Error));
  Calls := 0;
  Check('�������� Ħ� ����������� �������, ��� �� �����դ����',
    (Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrDisabled) and (Calls = 0));
  Check('���� ������� �� ���� �ͦ���� ������Φ��� ���ϧ Ħ�',
    not Krona.SetActionState(AppSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));

  Check('���������� ������ �Ť���դ ��������� ��� Ħ�',
    Krona.RegisterSource(AppSource, 33, @ExecuteApplication, Error));
  Check('���������� �������æ� �������� �� �ͦ��� �Ц����� �Ť���',
    not Krona.RegisterAction(AppSource,
      BuildAction('app editor open', '������ Ħ�', [acWindow]), Error) and
    (Krona.ActionCount = 3));
  Check('���������� ������դ Ħ� Ц�Φ�� ������� �����æ��',
    Krona.RegisterAction(AppSource,
      BuildAction('app.editor.open', '��������', [acWindow]), Error));
  Check('���Ť�������� �������� �����դ���� ����� �Ц���� �����',
    (Krona.Dispatch(AppSource, 'app.editor.open',
      acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 33));
  ServiceSpecs[0] := BuildAction('service.network.connect',
    '��''������ ������', [acDesk, acWindow]);
  Check('������ ������ Ц�''���դ ���������',
    Krona.RegisterSource(ServiceSource, 44, @ExecuteService, Error));
  Check('������ ����� Ħ� Ц��� Ц�''�������',
    Krona.RegisterAction(ServiceSource, ServiceSpecs[0], Error));
  Check('����, �������, �������� �� ������ ����� ���� �Ť���',
    (Krona.ActionCount = 5) and
    (Krona.FindAction('service.network.connect') = 4));
  Calls := 0;
  Check('Ħ� ������ ��������� ��� ����� �����������',
    (Krona.Dispatch(ServiceSource, 'service.network.connect',
      acDesk, ActionIndex) = adrExecuted) and
    (Calls = 1) and (LastOwner = 44) and (LastActionIndex = 4));
  Check('���� ����� �� ������ ����� ������',
    (OtherKrona.ActionCount = 0) and
    (OtherKrona.FindAction('kernel.input.resume') < 0));

  Check('צ�''������� �������� �������� �Ӧ ���� Ħ� �� ���������',
    Krona.DisconnectSource(DeviceSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved);
  Check('Ц��� צ�''������� Ħ� �������� ������',
    (Krona.ActionCount = 4) and
    (Krona.FindAction('device.gp107.display.reset') < 0));
  Calls := 0;
  Check('צ�''������ ������� �� ���� ���������� ���Ҧ Ħ�',
    Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrUnknownAction);
  Check('����, �������� �� ������ ��������� � ���Φ',
    (Krona.FindAction('kernel.input.resume') >= 0) and
    (Krona.FindAction('app.editor.open') >= 0) and
    (Krona.FindAction('service.network.connect') >= 0));

  Check('צ�''������� ��צ������ ������� ��������',
    Krona.DisconnectSource(OtherSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  WriteLn('vy_krona selftest: ', Checks, ' ����צ���, ',
    Failures, ' �������');
  if Failures = 0 then
    WriteLn('KRONA-SELFTEST-PASS');
  Halt(Failures);
end.