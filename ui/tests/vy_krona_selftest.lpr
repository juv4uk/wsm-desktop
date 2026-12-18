{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест єдиного стану Крони: джерела, дії та виконавці. }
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
  DuplicateSpecs: array[0..1] of TActionSpec;
  Snapshot, Action: TActionSpec;
  Error: TActionError;
  Checks, Failures: LongInt;
  ActionIndex, LastOwner, LastActionIndex, Calls: LongInt;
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
  Check('дві Крони мають незалежний початковий стан',
    (Krona.ActionCount = 0) and (OtherKrona.ActionCount = 0));

  Check('створюються джерела ядра, пристрою й програми',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askService, 'other', OtherSource, Error));

  KernelSpecs[0] := BuildAction('kernel.input.resume', 'Продовжити ввід',
    [acDesk, acWindow]);
  KernelSpecs[1] := BuildAction('kernel.input.pause', 'Призупинити ввід',
    [acWindow]);
  Check('ядро атомарно під''єднує пакет дій і виконавця',
    Krona.ConnectSource(KernelSource, KernelSpecs, 11,
      @ExecuteKernel, Error));
  Check('обидві дії ядра з''явилися в одній Кроні',
    (Krona.ActionCount = 2) and
    (Krona.FindAction('kernel.input.resume') = 0) and
    (Krona.FindAction('kernel.input.pause') = 1));

  DeviceSpecs[0] := BuildAction('device.gp107.display.reset',
    'Скинути дисплей', [acWindow, acIcon]);
  Check('драйвер під''єднується до тієї самої Крони',
    Krona.ConnectSource(DeviceSource, DeviceSpecs, 22,
      @ExecuteDevice, Error));
  Check('реєстр Крони містить дії різних джерел',
    (Krona.ActionCount = 3) and
    (Krona.FindAction('device.gp107.display.reset') = 2));

  Check('читання дії повертає копію її опису',
    Krona.ReadAction(2, Snapshot) and
    (Snapshot.Identifier = 'device.gp107.display.reset') and
    ActionSourceEqual(Snapshot.Source, DeviceSource));
  Snapshot.Caption := 'Підмінений підпис';
  Check('зміна копії не змінює запис Крони',
    Krona.ReadAction(2, Action) and
    (Action.Caption <> Snapshot.Caption));
  Check('неіснуючий індекс не читається',
    (not Krona.ReadAction(99, Snapshot)) and
    (Snapshot.Identifier = ''));

  Calls := 0;
  DispatchResult := Krona.Dispatch(KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('виконання ядрової дії проходить через Крону',
    (DispatchResult = adrExecuted) and (Calls = 1) and
    (LastOwner = 11) and (LastActionIndex = 0));
  DispatchResult := Krona.Dispatch(DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('виконання дії драйвера проходить через ту саму Крону',
    (DispatchResult = adrExecuted) and (Calls = 2) and
    (LastOwner = 22) and (LastActionIndex = 2));

  Calls := 0;
  Check('інше джерело не може виконати дію ядра',
    Krona.Dispatch(DeviceSource, 'kernel.input.resume',
      acDesk, ActionIndex) = adrWrongOwner);
  Check('невідповідний контекст не доходить до виконавця',
    (Krona.Dispatch(KernelSource, 'kernel.input.resume',
      acIcon, ActionIndex) = adrWrongContext) and (Calls = 0));

  Check('власник змінює доступність своєї дії',
    Krona.SetActionState(DeviceSource,
      'device.gp107.display.reset', aaDisabled, 'дисплей не готовий',
      False, Error));
  Calls := 0;
  Check('вимкнена дія залишається видимою, але не виконується',
    (Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrDisabled) and (Calls = 0));
  Check('інше джерело не може змінити доступність чужої дії',
    not Krona.SetActionState(AppSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));

  DuplicateSpecs[0] := BuildAction('app.editor.open', 'Відкрити',
    [acWindow]);
  DuplicateSpecs[1] := BuildAction('app.editor.open', 'Дублікат',
    [acWindow]);
  Check('помилковий пакет не під''єднується',
    not Krona.ConnectSource(AppSource, DuplicateSpecs, 33,
      @ExecuteApplication, Error));
  Check('помилковий пакет не лишає ні дій, ні виконавця',
    (Krona.ActionCount = 3) and
    (Krona.FindAction('app.editor.open') < 0) and
    (Krona.Dispatch(AppSource, 'app.editor.open',
      acWindow, ActionIndex) = adrUnknownAction));

  Check('застосунок під''єднується після виправлення пакета',
    Krona.ConnectSource(AppSource,
      [BuildAction('app.editor.open', 'Відкрити', [acWindow])],
      33, @ExecuteApplication, Error));
  ServiceSpecs[0] := BuildAction('service.network.connect',
    'Під''єднати мережу', [acDesk, acWindow]);
  Check('служба під''єднується до тієї самої Крони',
    Krona.ConnectSource(ServiceSource, ServiceSpecs, 44,
      @ExecuteService, Error));
  Check('ядро, драйвер, програма та служба мають один реєстр',
    (Krona.ActionCount = 5) and
    (Krona.FindAction('service.network.connect') = 4));
  Calls := 0;
  Check('дія служби проходить тим самим диспетчером',
    (Krona.Dispatch(ServiceSource, 'service.network.connect',
      acDesk, ActionIndex) = adrExecuted) and
    (Calls = 1) and (LastOwner = 44) and (LastActionIndex = 4));
  Check('інша Крона не бачить чужих джерел',
    (OtherKrona.ActionCount = 0) and
    (OtherKrona.FindAction('kernel.input.resume') < 0));

  Check('від''єднання драйвера прибирає всі його дії та виконавця',
    Krona.DisconnectSource(DeviceSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved);
  Check('після від''єднання дія драйвера зникла',
    (Krona.ActionCount = 4) and
    (Krona.FindAction('device.gp107.display.reset') < 0));
  Calls := 0;
  Check('від''єднане джерело не може виконувати старі дії',
    Krona.Dispatch(DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrUnknownAction);
  Check('ядро, програма та служба лишаються у Кроні',
    (Krona.FindAction('kernel.input.resume') >= 0) and
    (Krona.FindAction('app.editor.open') >= 0) and
    (Krona.FindAction('service.network.connect') >= 0));

  Check('від''єднання невідомого джерела безпечне',
    Krona.DisconnectSource(OtherSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  WriteLn('vy_krona selftest: ', Checks, ' перевірок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('KRONA-SELFTEST-PASS');
  Halt(Failures);
end.