{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест ╓диного стану Крони: джерела, д╕╖ та виконавц╕. }
program vy_krona_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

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
  Check(#$C4#$D7#$A6' '#$EB#$D2#$CF#$CE#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$CE#$C5#$DA#$C1#$CC#$C5#$D6#$CE#$C9#$CA' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$D3#$D4#$C1#$CE'',
    (Krona.ActionCount = 0) and (OtherKrona.ActionCount = 0));

  Check(#$D3#$D4#$D7#$CF#$D2#$C0#$C0#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D1#$C4#$D2#$C1', '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askService, 'other', OtherSource, Error));

  KernelSpecs[0] := BuildAction('kernel.input.resume', #$F0#$D2#$CF#$C4#$CF#$D7#$D6#$C9#$D4#$C9' '#$D7#$D7#$A6#$C4'',
    [acDesk, acWindow]);
  KernelSpecs[1] := BuildAction('kernel.input.pause', #$F0#$D2#$C9#$DA#$D5#$D0#$C9#$CE#$C9#$D4#$C9' '#$D7#$D7#$A6#$C4'',
    [acWindow]);
  Check(#$D1#$C4#$D2#$CF' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$D5#$A4' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$C4#$CF' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$C4#$A6#$A7'',
    Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error) and
    (Krona.ActionCount = 0) and (Krona.SourceActionCount(KernelSource) = 0));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$D4#$CF#$C7#$CF' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error));
  Check(#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Krona.RegisterAction(AppSource, KernelSpecs[0], Error) and
    (Krona.ActionCount = 0));
  Check(#$D0#$C5#$D2#$DB#$C1' '#$C4#$A6#$D1' '#$D1#$C4#$D2#$C1' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CF#$CB#$D2#$C5#$CD#$CF' '#$C4#$CF' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$C7#$CF' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5'',
    Krona.RegisterAction(KernelSource, KernelSpecs[0], Error));
  Check(#$C4#$D2#$D5#$C7#$C1' '#$C4#$A6#$D1' '#$D1#$C4#$D2#$C1' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$CF#$A7' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$A7' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    Krona.RegisterAction(KernelSource, KernelSpecs[1], Error));
  Check(#$CF#$C2#$C9#$C4#$D7#$A6' '#$C4#$A6#$A7' '#$D1#$C4#$D2#$C1' '#$DA''''#$D1#$D7#$C9#$CC#$C9#$D3#$D1' '#$D7' '#$CF#$C4#$CE#$A6#$CA' '#$EB#$D2#$CF#$CE#$A6'',
    (Krona.ActionCount = 2) and
    (Krona.SourceActionCount(KernelSource) = 2) and
    (Krona.FindAction('kernel.input.resume') = 0) and
    (Krona.FindAction('kernel.input.pause') = 1));
  Check(#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$A6#$CE#$C4#$C5#$CB#$D3#$CF#$CD' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$C7#$CF' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5'',
    Krona.ReadSourceAction(KernelSource, 1, Snapshot, RegistryIndex) and
    (Snapshot.Identifier = 'kernel.input.pause') and (RegistryIndex = 1));
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$CB#$CF#$D0#$A6#$C0' '#$CC#$C9#$DB#$C5' '#$D7#$CC#$C1#$D3#$CE#$C9#$C8' '#$C4#$A6#$CA'',
    Krona.CopySourceActions(KernelSource, SnapshotRegistry) and
    (SnapshotRegistry.Count = 2) and
    ActionSourceEqual(SnapshotRegistry.Items[0].Source, KernelSource) and
    ActionSourceEqual(SnapshotRegistry.Items[1].Source, KernelSource));
  SnapshotRegistry.Items[0].Caption := #$F0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'';
  Check(#$DA#$CD#$A6#$CE#$C1' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    Krona.ReadAction(0, Snapshot) and
    (Snapshot.Caption = KernelSpecs[0].Caption));

  DeviceSpecs[0] := BuildAction('device.gp107.display.reset',
    #$F3#$CB#$C9#$CE#$D5#$D4#$C9' '#$C4#$C9#$D3#$D0#$CC#$C5#$CA'', [acWindow, acIcon]);
  Check(#$C4#$D2#$C1#$CA#$D7#$C5#$D2' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$D5#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D4#$A6#$A4#$A7' '#$D3#$C1#$CD#$CF#$A7' '#$EB#$D2#$CF#$CE#$C9'',
    Krona.ConnectSource(DeviceSource, DeviceSpecs, 22,
      @ExecuteDevice, Error));
  Check(#$D2#$C5#$A4#$D3#$D4#$D2' '#$EB#$D2#$CF#$CE#$C9' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$C4#$A6#$A7' '#$D2#$A6#$DA#$CE#$C9#$C8' '#$C4#$D6#$C5#$D2#$C5#$CC'',
    (Krona.ActionCount = 3) and
    (Krona.FindAction('device.gp107.display.reset') = 2));

  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$CF#$D0#$A6#$C0' '#$A7#$A7' '#$CF#$D0#$C9#$D3#$D5'',
    Krona.ReadAction(2, Snapshot) and
    (Snapshot.Identifier = 'device.gp107.display.reset') and
    ActionSourceEqual(Snapshot.Source, DeviceSource));
  Snapshot.Caption := #$F0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'';
  Check(#$DA#$CD#$A6#$CE#$C1' '#$CB#$CF#$D0#$A6#$A7' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$DA#$C1#$D0#$C9#$D3' '#$EB#$D2#$CF#$CE#$C9'',
    Krona.ReadAction(2, Action) and
    (Action.Caption <> Snapshot.Caption));
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    (not Krona.ReadAction(99, Snapshot)) and
    (Snapshot.Identifier = ''));

  Calls := 0;
  DispatchResult := Krona.Dispatch(KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CE#$D1' '#$D1#$C4#$D2#$CF#$D7#$CF#$A7' '#$C4#$A6#$A7' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$DE#$C5#$D2#$C5#$DA' '#$EB#$D2#$CF#$CE#$D5'',
    (DispatchResult = adrExecuted) and (Calls = 1) and
    (LastOwner = 11) and (LastActionIndex = 0));
  DispatchResult := Krona.Dispatch(DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check(#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CE#$D1' '#$C4#$A6#$A7' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$DE#$C5#$D2#$C5#$DA' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$EB#$D2#$CF#$CE#$D5'',
    (DispatchResult = adrExecuted) and (Calls = 2) and
    (LastOwner = 22) and (LastActionIndex = 2));

  Calls := 0;
  Check(#$A6#$CE#$DB#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9' '#$C4#$A6#$C0' '#$D1#$C4#$D2#$C1'',
    Krona.Dispatch(DeviceSource, 'kernel.input.resume',
      acDesk, ActionIndex) = adrWrongOwner);
  Check(#$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    (Krona.Dispatch(KernelSource, 'kernel.input.resume',
      acIcon, ActionIndex) = adrWrongContext) and (Calls = 0));

  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6#$D3#$D4#$D8' '#$D3#$D7#$CF#$A4#$A7' '#$C4#$A6#$A7'',
    Krona.SetActionState(DeviceSource,
      'device.gp107.display.reset', aaDisabled, #$C4#$C9#$D3#$D0#$CC#$C5#$CA' '#$CE#$C5' '#$C7#$CF#$D4#$CF#$D7#$C9#$CA'',
      False, Error));
  Calls := 0;
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$DA#$C1#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0', '#$C1#$CC#$C5' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'',
    (Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrDisabled) and (Calls = 0));
  Check(#$A6#$CE#$DB#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$DA#$CD#$A6#$CE#$C9#$D4#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6#$D3#$D4#$D8' '#$DE#$D5#$D6#$CF#$A7' '#$C4#$A6#$A7'',
    not Krona.SetActionState(AppSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));

  Check(#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CF#$CB' '#$D3#$D0#$C5#$D2#$DB#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$C2#$C5#$DA' '#$C4#$A6#$CA'',
    Krona.RegisterSource(AppSource, 33, @ExecuteApplication, Error));
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$C4#$C5#$CB#$CC#$C1#$D2#$C1#$C3#$A6#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    not Krona.RegisterAction(AppSource,
      BuildAction('app editor open', #$F0#$CF#$C7#$C1#$CE#$C1' '#$C4#$A6#$D1'', [acWindow]), Error) and
    (Krona.ActionCount = 3));
  Check(#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CF#$CB' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$A4' '#$C4#$A6#$C0' '#$D0#$A6#$DA#$CE#$A6#$DB#$C5' '#$CF#$CB#$D2#$C5#$CD#$CF#$C0' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$A4#$C0'',
    Krona.RegisterAction(AppSource,
      BuildAction('app.editor.open', #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'', [acWindow]), Error));
  Check(#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$D3#$D0#$A6#$CC#$D8#$CE#$D5' '#$EB#$D2#$CF#$CE#$D5'',
    (Krona.Dispatch(AppSource, 'app.editor.open',
      acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 33));
  ServiceSpecs[0] := BuildAction('service.network.connect',
    #$F0#$A6#$C4''''#$A4#$C4#$CE#$C1#$D4#$C9' '#$CD#$C5#$D2#$C5#$D6#$D5'', [acDesk, acWindow]);
  Check(#$D3#$CC#$D5#$D6#$C2#$C1' '#$D3#$D0#$C5#$D2#$DB#$D5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$D5#$A4' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    Krona.RegisterSource(ServiceSource, 44, @ExecuteService, Error));
  Check(#$D3#$CC#$D5#$D6#$C2#$C1' '#$C4#$CF#$C4#$C1#$A4' '#$C4#$A6#$C0' '#$D0#$A6#$D3#$CC#$D1' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1'',
    Krona.RegisterAction(ServiceSource, ServiceSpecs[0], Error));
  Check(#$D1#$C4#$D2#$CF', '#$C4#$D2#$C1#$CA#$D7#$C5#$D2', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D4#$C1' '#$D3#$CC#$D5#$D6#$C2#$C1' '#$CD#$C1#$C0#$D4#$D8' '#$CF#$C4#$C9#$CE' '#$D2#$C5#$A4#$D3#$D4#$D2'',
    (Krona.ActionCount = 5) and
    (Krona.FindAction('service.network.connect') = 4));
  Calls := 0;
  Check(#$C4#$A6#$D1' '#$D3#$CC#$D5#$D6#$C2#$C9' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D4#$C9#$CD' '#$D3#$C1#$CD#$C9#$CD' '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2#$CF#$CD'',
    (Krona.Dispatch(ServiceSource, 'service.network.connect',
      acDesk, ActionIndex) = adrExecuted) and
    (Calls = 1) and (LastOwner = 44) and (LastActionIndex = 4));
  Check(#$A6#$CE#$DB#$C1' '#$EB#$D2#$CF#$CE#$C1' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$DE#$D5#$D6#$C9#$C8' '#$C4#$D6#$C5#$D2#$C5#$CC'',
    (OtherKrona.ActionCount = 0) and
    (OtherKrona.FindAction('kernel.input.resume') < 0));

  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$D7#$D3#$A6' '#$CA#$CF#$C7#$CF' '#$C4#$A6#$A7' '#$D4#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
    Krona.DisconnectSource(DeviceSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$A6#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1' '#$DA#$CE#$C9#$CB#$CC#$C1'',
    (Krona.ActionCount = 4) and
    (Krona.FindAction('device.gp107.display.reset') < 0));
  Calls := 0;
  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$D4#$C9' '#$D3#$D4#$C1#$D2#$A6' '#$C4#$A6#$A7'',
    Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrUnknownAction);
  Check(#$D1#$C4#$D2#$CF', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D4#$C1' '#$D3#$CC#$D5#$D6#$C2#$C1' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$D5' '#$EB#$D2#$CF#$CE#$A6'',
    (Krona.FindAction('kernel.input.resume') >= 0) and
    (Krona.FindAction('app.editor.open') >= 0) and
    (Krona.FindAction('service.network.connect') >= 0));

  Check(#$D7#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C5'',
    Krona.DisconnectSource(OtherSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  WriteLn('vy_krona selftest: ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ',
    Failures, ' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'');
  if Failures = 0 then
    WriteLn('KRONA-SELFTEST-PASS');
  Halt(Failures);
end.