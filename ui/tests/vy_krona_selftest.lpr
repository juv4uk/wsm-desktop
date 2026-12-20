{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест ╓диного стану Крони: джерела, д╕╖ та виконавц╕. }
program vy_krona_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failures := 0;
  Calls := 0;
  LastOwner := -1;
  LastActionIndex := -1;
  CallbackAccept := True;

  Krona.Init;
  OtherKrona.Init;
  Check('дв╕ Крони мають незалежний початковий стан',
    (Krona.ActionCount = 0) and (OtherKrona.ActionCount = 0));

  Check('створюються джерела ядра, пристрою й програми',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askService, 'other', OtherSource, Error));

  KernelSpecs[0] := BuildAction('kernel.input.resume', 'Продовжити вв╕д',
    [acDesk, acWindow]);
  KernelSpecs[1] := BuildAction('kernel.input.pause', 'Призупинити вв╕д',
    [acWindow]);
  Check('ядро п╕д''╓дну╓ виконавця до оголошення першо╖ д╕╖',
    Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error) and
    (Krona.ActionCount = 0) and (Krona.SourceActionCount(KernelSource) = 0));
  Check('повторне п╕д''╓днання того самого джерела в╕дхиля╓ться',
    not Krona.RegisterSource(KernelSource, 11, @ExecuteKernel, Error));
  Check('д╕я без п╕д''╓днаного джерела в╕дхиля╓ться',
    not Krona.RegisterAction(AppSource, KernelSpecs[0], Error) and
    (Krona.ActionCount = 0));
  Check('перша д╕я ядра дода╓ться окремо до сп╕льного ре╓стру',
    Krona.RegisterAction(KernelSource, KernelSpecs[0], Error));
  Check('друга д╕я ядра дода╓ться без повторно╖ ре╓страц╕╖ виконавця',
    Krona.RegisterAction(KernelSource, KernelSpecs[1], Error));
  Check('обидв╕ д╕╖ ядра з''явилися в одн╕й Крон╕',
    (Krona.ActionCount = 2) and
    (Krona.SourceActionCount(KernelSource) = 2) and
    (Krona.FindAction('kernel.input.resume') = 0) and
    (Krona.FindAction('kernel.input.pause') = 1));
  Check('локальний ╕ндекс джерела з╕ставля╓ться з ╕ндексом сп╕льного ре╓стру',
    Krona.ReadSourceAction(KernelSource, 1, Snapshot, RegistryIndex) and
    (Snapshot.Identifier = 'kernel.input.pause') and (RegistryIndex = 1));
  Check('джерело отриму╓ коп╕ю лише власних д╕й',
    Krona.CopySourceActions(KernelSource, SnapshotRegistry) and
    (SnapshotRegistry.Count = 2) and
    ActionSourceEqual(SnapshotRegistry.Items[0].Source, KernelSource) and
    ActionSourceEqual(SnapshotRegistry.Items[1].Source, KernelSource));
  SnapshotRegistry.Items[0].Caption := 'П╕дм╕нений п╕дпис';
  Check('зм╕на про╓кц╕╖ не зм╕ню╓ сп╕льний ре╓стр',
    Krona.ReadAction(0, Snapshot) and
    (Snapshot.Caption = KernelSpecs[0].Caption));

  DeviceSpecs[0] := BuildAction('device.gp107.display.reset',
    'Скинути дисплей', [acWindow, acIcon]);
  Check('драйвер п╕д''╓дну╓ться до т╕╓╖ само╖ Крони',
    Krona.ConnectSource(DeviceSource, DeviceSpecs, 22,
      @ExecuteDevice, Error));
  Check('ре╓стр Крони м╕стить д╕╖ р╕зних джерел',
    (Krona.ActionCount = 3) and
    (Krona.FindAction('device.gp107.display.reset') = 2));

  Check('читання д╕╖ поверта╓ коп╕ю ╖╖ опису',
    Krona.ReadAction(2, Snapshot) and
    (Snapshot.Identifier = 'device.gp107.display.reset') and
    ActionSourceEqual(Snapshot.Source, DeviceSource));
  Snapshot.Caption := 'П╕дм╕нений п╕дпис';
  Check('зм╕на коп╕╖ не зм╕ню╓ запис Крони',
    Krona.ReadAction(2, Action) and
    (Action.Caption <> Snapshot.Caption));
  Check('не╕снуючий ╕ндекс не чита╓ться',
    (not Krona.ReadAction(99, Snapshot)) and
    (Snapshot.Identifier = ''));

  Calls := 0;
  DispatchResult := Krona.Dispatch(KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('виконання ядрово╖ д╕╖ проходить через Крону',
    (DispatchResult = adrExecuted) and (Calls = 1) and
    (LastOwner = 11) and (LastActionIndex = 0));
  DispatchResult := Krona.Dispatch(DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('виконання д╕╖ драйвера проходить через ту саму Крону',
    (DispatchResult = adrExecuted) and (Calls = 2) and
    (LastOwner = 22) and (LastActionIndex = 2));

  Calls := 0;
  Check('╕нше джерело не може виконати д╕ю ядра',
    Krona.Dispatch(DeviceSource, 'kernel.input.resume',
      acDesk, ActionIndex) = adrWrongOwner);
  Check('нев╕дпов╕дний контекст не доходить до виконавця',
    (Krona.Dispatch(KernelSource, 'kernel.input.resume',
      acIcon, ActionIndex) = adrWrongContext) and (Calls = 0));

  Check('власник зм╕ню╓ доступн╕сть сво╓╖ д╕╖',
    Krona.SetActionState(DeviceSource,
      'device.gp107.display.reset', aaDisabled, 'дисплей не готовий',
      False, Error));
  Calls := 0;
  Check('вимкнена д╕я залиша╓ться видимою, але не викону╓ться',
    (Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrDisabled) and (Calls = 0));
  Check('╕нше джерело не може зм╕нити доступн╕сть чужо╖ д╕╖',
    not Krona.SetActionState(AppSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));

  Check('застосунок спершу ре╓стру╓ виконавця без д╕й',
    Krona.RegisterSource(AppSource, 33, @ExecuteApplication, Error));
  Check('некоректна декларац╕я програми не зм╕ню╓ сп╕льний ре╓стр',
    not Krona.RegisterAction(AppSource,
      BuildAction('app editor open', 'Погана д╕я', [acWindow]), Error) and
    (Krona.ActionCount = 3));
  Check('застосунок оголошу╓ д╕ю п╕зн╕ше окремою операц╕╓ю',
    Krona.RegisterAction(AppSource,
      BuildAction('app.editor.open', 'В╕дкрити', [acWindow]), Error));
  Check('заре╓стрована програма викону╓ться через сп╕льну Крону',
    (Krona.Dispatch(AppSource, 'app.editor.open',
      acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 33));
  ServiceSpecs[0] := BuildAction('service.network.connect',
    'П╕д''╓днати мережу', [acDesk, acWindow]);
  Check('служба спершу п╕д''╓дну╓ виконавця',
    Krona.RegisterSource(ServiceSource, 44, @ExecuteService, Error));
  Check('служба дода╓ д╕ю п╕сля п╕д''╓днання',
    Krona.RegisterAction(ServiceSource, ServiceSpecs[0], Error));
  Check('ядро, драйвер, програма та служба мають один ре╓стр',
    (Krona.ActionCount = 5) and
    (Krona.FindAction('service.network.connect') = 4));
  Calls := 0;
  Check('д╕я служби проходить тим самим диспетчером',
    (Krona.Dispatch(ServiceSource, 'service.network.connect',
      acDesk, ActionIndex) = adrExecuted) and
    (Calls = 1) and (LastOwner = 44) and (LastActionIndex = 4));
  Check('╕нша Крона не бачить чужих джерел',
    (OtherKrona.ActionCount = 0) and
    (OtherKrona.FindAction('kernel.input.resume') < 0));

  Check('в╕д''╓днання драйвера прибира╓ вс╕ його д╕╖ та виконавця',
    Krona.DisconnectSource(DeviceSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved);
  Check('п╕сля в╕д''╓днання д╕я драйвера зникла',
    (Krona.ActionCount = 4) and
    (Krona.FindAction('device.gp107.display.reset') < 0));
  Calls := 0;
  Check('в╕д''╓днане джерело не може виконувати стар╕ д╕╖',
    Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrUnknownAction);
  Check('ядро, програма та служба лишаються у Крон╕',
    (Krona.FindAction('kernel.input.resume') >= 0) and
    (Krona.FindAction('app.editor.open') >= 0) and
    (Krona.FindAction('service.network.connect') >= 0));

  Check('в╕д''╓днання нев╕домого джерела безпечне',
    Krona.DisconnectSource(OtherSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  WriteLn('vy_krona selftest: ', Checks, ' перев╕рок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('KRONA-SELFTEST-PASS');
  Halt(Failures);
end.