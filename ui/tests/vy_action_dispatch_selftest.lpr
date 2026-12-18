{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест сп╕льно╖ диспетчеризац╕╖ до виконавц╕в джерел д╕й. }
program vy_action_dispatch_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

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

  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$C0#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D1#$C4#$D2#$C1', '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0', '#$D3#$CC#$D5#$D6#$C2#$C9' '#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));

  Action := BuildAction('kernel.input.resume', #$F0#$D2#$CF#$C4#$CF#$D7#$D6#$C9#$D4#$C9' '#$D7#$D7#$A6#$C4'', [acDesk, acWindow]);
  Check(#$C4#$A6#$D1' '#$D1#$C4#$D2#$C1' '#$A4' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'',
    ActionRegistryRegisterFromSource(Actions, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', #$F3#$CB#$C9#$CE#$D5#$D4#$C9' '#$C4#$C9#$D3#$D0#$CC#$C5#$CA'',
    [acWindow, acIcon]);
  Check(#$C4#$A6#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$A4' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', #$FA#$CD#$A6#$CE#$C9#$D4#$C9' '#$D2#$C5#$D6#$C9#$CD'',
    [acWindow]);
  Check(#$C4#$D2#$D5#$C7#$C1' '#$C4#$A6#$D1' '#$D4#$CF#$C7#$CF' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', #$F0#$A6#$C4''''#$A4#$C4#$CE#$C1#$D4#$C9' '#$CD#$C5#$D2#$C5#$D6#$D5'',
    [acDesk, acWindow]);
  Check(#$C4#$A6#$D1' '#$D3#$CC#$D5#$D6#$C2#$C9' '#$A4' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'',
    ActionRegistryRegisterFromSource(Actions, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', #$FA#$A6#$C2#$D2#$C1#$D4#$C9'', [acWindow, acSelection]);
  Check(#$C4#$A6#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$A4' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'',
    ActionRegistryRegisterFromSource(Actions, AppSource, Action, Error));
  Check(#$D5#$D3#$A6' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$CF#$D7#$D5#$C0#$D4#$D8' '#$CF#$C4#$C9#$CE' '#$D2#$C5#$A4#$D3#$D4#$D2'', Actions.Count = 5);

  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionExecutorRegister(Executors, KernelSource, -1, @ExecuteKernel, Error));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C5' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    Executors.Count = 0);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D1#$C4#$D2#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'',
    ActionExecutorRegister(Executors, KernelSource, 11, @ExecuteKernel, Error));
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'',
    ActionExecutorRegister(Executors, DeviceSource, 22, @ExecuteDevice, Error));
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1'',
    ActionExecutorRegister(Executors, AppSource, 44, @ExecuteApplication, Error));
  Check(#$D3#$CC#$D5#$D6#$C2#$C1' '#$D0#$CF#$CB#$C9' '#$CE#$C5' '#$CD#$C1#$A4' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'', Executors.Count = 3);

  Check(#$C4#$D5#$C2#$CC#$D8#$CF#$D7#$C1#$CE#$C9#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionExecutorRegister(Executors, DeviceSource, 99, @ExecuteDevice, Error));
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$C4#$D5#$C2#$CC#$D8#$CF#$D7#$C1#$CE#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$C1'', Error <> '');
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not ActionExecutorRegister(Executors, ServiceSource, 33, nil, Error));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8'', Executors.Count = 3);

  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check(#$C4#$A6#$D1' '#$D1#$C4#$D2#$C1' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$CA#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'', DispatchResult = adrExecuted);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D3#$D7#$A6#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$A6' '#$CE#$CF#$CD#$C5#$D2' '#$C4#$A6#$A7'',
    (LastExecutor = 1) and (LastOwner = 11) and
    (LastActionIndex = ActionIndex) and (ActionIndex = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check(#$C4#$A6#$D1' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$CA#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'', DispatchResult = adrExecuted);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D3#$D7#$A6#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4'',
    (LastExecutor = 2) and (LastOwner = 22) and (ActionIndex = 1));

  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acSelection, ActionIndex);
  Check(#$C4#$A6#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$A7#$A7' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'', DispatchResult = adrExecuted);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D3#$D7#$A6#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4'',
    (LastExecutor = 4) and (LastOwner = 44) and (ActionIndex = 4));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'service.network.connect', acDesk, ActionIndex);
  Check(#$C2#$C5#$DA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$C4#$A6#$D1' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'',
    (DispatchResult = adrNoExecutor) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check(#$A6#$CE#$DB#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9' '#$C4#$A6#$C0' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    (DispatchResult = adrWrongOwner) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acDesk, ActionIndex);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$C4#$A6#$A7'',
    (DispatchResult = adrWrongContext) and (Calls = 0));

  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CD#$CB#$CE#$D5#$D4#$C9' '#$D3#$D7#$CF#$C0' '#$C4#$A6#$C0'',
    ActionRegistrySetStateFromSource(Actions, DeviceSource,
      'device.gp107.display.reset', aaDisabled, #$C4#$C9#$D3#$D0#$CC#$C5#$CA' '#$CE#$C5' '#$C7#$CF#$D4#$CF#$D7#$C9#$CA'',
      False, Error));
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    (DispatchResult = adrDisabled) and (Calls = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.unknown', acWindow, ActionIndex);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$C4#$A6#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', DispatchResult = adrUnknownAction);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$CD#$C1#$A4' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5'', ActionIndex = -1);
  DispatchResult := ActionDispatch(Actions, Executors, BadSource,
    'device.gp107.display.mode', acWindow, ActionIndex);
  Check(#$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', DispatchResult = adrInvalidSource);

  Executors.Count := ActionMax + 1;
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check(#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5'',
    (DispatchResult = adrInvalidRegistry) and (Calls = 0));
  Executors.Count := 3;

  CallbackAccept := False;
  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acWindow, ActionIndex);
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5'', DispatchResult = adrRejected);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$CF#$D4#$D2#$C9#$CD#$C1#$D7' '#$D7#$C9#$CB#$CC#$C9#$CB'', LastExecutor = 4);
  CallbackAccept := True;

  Executors.Count := ActionMax + 1;
  Check(#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$A6#$D7' '#$DA#$D5#$D0#$C9#$CE#$D1#$A4' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    not ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$C4#$A6#$CA'',
    (Actions.Count = 5) and (ActionsRemoved = 0) and
    (not ExecutorRemoved));
  Executors.Count := 3;

  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$CF#$C4#$CE#$A6#$A4#$C0' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$A4#$C0'',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$D7#$C9#$CC#$D5#$DE#$C9#$CC#$CF' '#$CF#$C2#$C9#$C4#$D7#$A6' '#$C4#$A6#$A7' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    (ActionsRemoved = 2) and ExecutorRemoved);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$DA#$CE#$C9#$CB#$CC#$C9'',
    (ActionRegistryFindId(Actions, 'device.gp107.display.reset') < 0) and
    (ActionRegistryFindId(Actions, 'device.gp107.display.mode') < 0));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C9' '#$D3#$D4#$C9#$D3#$CE#$D5#$CC#$C9#$D3#$D1'',
    (Actions.Count = 3) and (Executors.Count = 2));
  Check(#$A6#$CE#$DB#$A6' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$DA#$C2#$C5#$D2#$C5#$C7#$CC#$C9' '#$C4#$A6#$A7' '#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$A6#$D7'',
    (ActionRegistryFindId(Actions, 'kernel.input.resume') >= 0) and
    (ActionRegistryFindId(Actions, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Actions, 'app.editor.build') >= 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$D4#$C9' '#$D3#$D7#$CF#$A7' '#$C4#$A6#$A7'',
    (DispatchResult = adrUnknownAction) and (Calls = 0));

  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$A4' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CD'',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  SavedExecutor := Executors.Items[1];
  Executors.Items[1] := Executors.Items[0];
  Calls := 0;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$A6#$D7' '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CD' '#$C4#$CC#$D1' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5'',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check(#$CE#$C5#$CF#$C4#$CE#$CF#$DA#$CE#$C1#$DE#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'', Calls = 0);
  Check(#$CE#$C5#$CF#$C4#$CE#$CF#$DA#$CE#$C1#$DE#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$C2#$CC#$CF#$CB#$D5#$A4' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$CF' '#$DA#$CD#$A6#$CE#$C9' '#$C4#$A6#$CA'',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Check(#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$C2#$CC#$CF#$CB#$D5#$A4#$D4#$D8#$D3#$D1' '#$C4#$CC#$D1' '#$CE#$C5#$CF#$C4#$CE#$CF#$DA#$CE#$C1#$DE#$CE#$CF#$C7#$CF' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5'',
    (not ActionExecutorRegister(Executors, ServiceSource, 66,
      @ExecuteService, Error)) and (Executors.Count = 2));
  Executors.Items[1] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Execute := nil;
  Calls := 0;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CD' '#$C4#$CC#$D1' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5'',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4' '#$D3#$D4#$CF#$D2#$CF#$CE#$CE#$D8#$CF#$C7#$CF' '#$CB#$CF#$C4#$D5'', Calls = 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$C2#$CC#$CF#$CB#$D5#$A4' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$CF' '#$DA#$CD#$A6#$CE#$C9' '#$C4#$A6#$CA'',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].OwnerContext := -1;
  Calls := 0;
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$D5' '#$DA#$C1#$D0#$C9#$D3#$A6' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CD'',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$C2#$CC#$CF#$CB#$D5#$A4' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$A7' '#$DA#$CD#$A6#$CE#$C9'',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Source := BadSource;
  Calls := 0;
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7' '#$DA#$C1#$D0#$C9#$D3#$A6' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CD'',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C2#$CC#$CF#$CB#$D5#$A4' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$A7' '#$DA#$CD#$A6#$CE#$C9'',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  ActionRegistryInit(AtomicActions);
  ActionExecutorRegistryInit(AtomicExecutors);
  ConnectSpecs[0] := BuildAction('device.atomic.first', #$F0#$C5#$D2#$DB#$C1' '#$C4#$A6#$D1'',
    [acWindow]);
  ConnectSpecs[1] := BuildAction('device.atomic.second', #$E4#$D2#$D5#$C7#$C1' '#$C4#$A6#$D1'',
    [acWindow]);
  Check(#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF' '#$C4#$CF#$C4#$C1#$A4' '#$C4#$A6#$A7' '#$D4#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    ActionSourceConnect(AtomicActions, AtomicExecutors, DeviceSource,
      ConnectSpecs, 55, @ExecuteDevice, Error) and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));
  DispatchResult := ActionDispatch(AtomicActions, AtomicExecutors,
    DeviceSource, 'device.atomic.second', acWindow, ActionIndex);
  Check(#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$C9#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D5#$D6#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$D4#$C9' '#$C4#$A6#$A7'',
    (DispatchResult = adrExecuted) and (LastOwner = 55) and
    (LastActionIndex = 1));

  InvalidConnectSpecs[0] := BuildAction('service.network.new',
    #$EE#$CF#$D7#$C1' '#$C4#$A6#$D1'', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('Bad.ID',
    #$EE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$CE#$C1' '#$C4#$D2#$D5#$C7#$CF#$CD#$D5' '#$CB#$D2#$CF#$C3#$A6'', [acWindow]);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$C4#$D2#$D5#$C7#$CF#$A7' '#$C4#$A6#$A7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$D3#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check(#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$A6' '#$C4#$A6#$A7' '#$D4#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$C1#$D0#$C9#$CC#$C9' '#$D7' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$A6' '#$D2#$C5#$A4#$D3#$D4#$D2#$C9'',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.new') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.key.first',
    #$F0#$C5#$D2#$DB#$C1' '#$C4#$A6#$D1' '#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', [acWindow]);
  InvalidConnectSpecs[0].Shortcut.Present := True;
  InvalidConnectSpecs[0].Shortcut.Key := Ord('x');
  InvalidConnectSpecs[0].Shortcut.Modifiers := ActionModCtrl;
  InvalidConnectSpecs[1] := BuildAction('service.network.key.second',
    #$E4#$D2#$D5#$C7#$C1' '#$C4#$A6#$D1' '#$DA' '#$D4#$A6#$A4#$C0' '#$D3#$C1#$CD#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', [acWindow]);
  InvalidConnectSpecs[1].Shortcut := InvalidConnectSpecs[0].Shortcut;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D7' '#$CE#$C1#$C2#$CF#$D2#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$D3#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check(#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4' '#$D5' '#$CE#$C1#$C2#$CF#$D2#$A6' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4' '#$D6#$CF#$C4#$CE#$CF#$A7' '#$C4#$A6#$A7'',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.key.first') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.same-id',
    #$F0#$C5#$D2#$DB#$C5' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('service.network.same-id',
    #$E4#$D2#$D5#$C7#$C5' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', [acWindow]);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D5#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$CE#$C1#$C2#$CF#$D2#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF'',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$A7' '#$C4#$A6#$A7'',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  AtomicActions.Items[0].Shortcut.Present := True;
  AtomicActions.Items[0].Shortcut.Key := Ord('q');
  AtomicActions.Items[0].Shortcut.Modifiers := ActionModCtrl;
  SingleConnectSpec[0] := BuildAction('service.network.existing-key',
    #$E4#$A6#$D1' '#$DA' '#$D5#$D6#$C5' '#$DA#$C1#$CA#$CE#$D1#$D4#$C9#$CD' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1#$CD'', [acWindow]);
  SingleConnectSpec[0].Shortcut := AtomicActions.Items[0].Shortcut;
  Check(#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1', '#$D7#$D6#$C5' '#$DA#$C1#$CA#$CE#$D1#$D4#$C5' '#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$CD', '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error));
  Check(#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4' '#$A6#$DA' '#$CE#$C1#$D1#$D7#$CE#$C9#$CD' '#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$CD' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$A7' '#$C4#$A6#$A7'',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.existing-key') < 0));
  AtomicActions.Items[0].Shortcut := Default(TActionShortcut);

  SingleConnectSpec[0] := BuildAction('device.atomic.first',
    #$F4#$C1#$CB#$C9#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$C9#$CA' ID '#$A6#$CE#$DB#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'', [acWindow]);
  Check(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, nil, Error));
  Check(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$A7' '#$C4#$A6#$A7'',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.pending') < 0));

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$C4#$A6#$CA' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      [], 66, @ExecuteService, Error) = False);
  Check(#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' ID '#$A6#$CE#$DB#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error) and
    (AtomicActions.Count = 3) and (AtomicExecutors.Count = 2));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' ID '#$CD#$A6#$D6' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1#$CD#$C9' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7#$CC#$C1#$D3#$CE#$C9#$CD' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$C5#$CD'',
    (ActionDispatch(AtomicActions, AtomicExecutors, ServiceSource,
      'device.atomic.first', acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 66) and (LastExecutor = 3));
  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$DD#$CF#$CA#$CE#$CF' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$D5' '#$D3#$CC#$D5#$D6#$C2#$D5'',
    ActionSourceDisconnect(AtomicActions, AtomicExecutors, ServiceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  Check(#$CE#$C5#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' '#$C2#$C5#$DA' '#$D7#$C9#$CB#$CC#$C9#$CB#$D5'',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acIcon, ActionIndex) = adrWrongContext);

  ActionRegistryInit(DuplicateIdActions);
  ActionExecutorRegistryInit(DuplicateIdExecutors);
  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$C0#$D4#$D8#$D3#$D1' '#$D2#$A6#$DA#$CE#$A6' '#$D4#$C9#$D0#$C9' '#$C4#$D6#$C5#$D2#$C5#$CC' '#$DA' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$CF#$C0' '#$CE#$C1#$DA#$D7#$CF#$C0'',
    ActionSourceCreate(askKernel, 'shared', DuplicateKernelSource, Error) and
    ActionSourceCreate(askDevice, 'shared', DuplicateDeviceSource, Error));
  Action := BuildAction('shared.command', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D1#$C4#$D2#$C1'', [acWindow]);
  Check(#$D1#$C4#$D2#$CF' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$C9#$CA' ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateKernelSource, Action, Error));
  Action := BuildAction('shared.command', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0'', [acWindow]);
  Check(#$C4#$D2#$C1#$CA#$D7#$C5#$D2' '#$CD#$CF#$D6#$C5' '#$CD#$C1#$D4#$C9' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$C9#$CA' ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateDeviceSource, Action, Error));
  Check(#$CF#$C2#$C9#$C4#$D7#$C1' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$D7#$CC#$C1#$D3#$CE#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateKernelSource,
      71, @ExecuteKernel, Error) and
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateDeviceSource,
      72, @ExecuteDevice, Error));
  Calls := 0;
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D1#$C4#$D2#$C1' '#$DA#$C1' '#$D0#$C1#$D2#$CF#$C0' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$D4#$C1' ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateKernelSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 1) and (LastOwner = 71) and (Calls = 1));
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$DA' '#$D4#$C9#$CD' '#$D3#$C1#$CD#$C9#$CD' ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateDeviceSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 2) and (LastOwner = 72) and (Calls = 2));
  Check(#$D4#$D2#$C5#$D4#$A4' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9' '#$DE#$D5#$D6#$C9#$CA' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' ID',
    ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      ServiceSource, 'shared.command', acWindow, ActionIndex) = adrWrongOwner);

  WriteLn('vy_action_dispatch selftest: ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ',
    Failures, ' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'');
  if Failures = 0 then
    WriteLn('ACTION-DISPATCH-SELFTEST-PASS');
  Halt(Failures);
end.