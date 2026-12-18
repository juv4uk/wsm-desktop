{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест спільної диспетчеризації до виконавців джерел дій. }
program vy_action_dispatch_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  vy_actions, vy_action_dispatch;

var
  Actions: TActionRegistry;
  Executors: TActionExecutorRegistry;
  KernelSource, DeviceSource, ServiceSource, AppSource, BadSource: TActionSource;
  Action: TActionSpec;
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

  Check('створюються джерела ядра, пристрою, служби й програми',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error) and
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error) and
    ActionSourceCreate(askService, 'network', ServiceSource, Error) and
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));

  Action := BuildAction('kernel.input.resume', 'Продовжити ввід', [acDesk, acWindow]);
  Check('дія ядра є у спільному реєстрі',
    ActionRegistryRegisterFromSource(Actions, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    [acWindow, acIcon]);
  Check('дія драйвера є у спільному реєстрі',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', 'Змінити режим',
    [acWindow]);
  Check('друга дія того самого драйвера реєструється',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', 'Під''єднати мережу',
    [acDesk, acWindow]);
  Check('дія служби є у спільному реєстрі',
    ActionRegistryRegisterFromSource(Actions, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', 'Зібрати', [acWindow, acSelection]);
  Check('дія програми є у спільному реєстрі',
    ActionRegistryRegisterFromSource(Actions, AppSource, Action, Error));
  Check('усі джерела використовують один реєстр', Actions.Count = 5);

  Check('від''ємний контекст власника відхиляється',
    not ActionExecutorRegister(Executors, KernelSource, -1, @ExecuteKernel, Error));
  Check('відмова не реєструє виконавця',
    Executors.Count = 0);
  Check('виконавець ядра реєструється',
    ActionExecutorRegister(Executors, KernelSource, 11, @ExecuteKernel, Error));
  Check('виконавець драйвера реєструється',
    ActionExecutorRegister(Executors, DeviceSource, 22, @ExecuteDevice, Error));
  Check('виконавець програми реєструється',
    ActionExecutorRegister(Executors, AppSource, 44, @ExecuteApplication, Error));
  Check('служба поки не має виконавця', Executors.Count = 3);

  Check('дубльований виконавець джерела відхиляється',
    not ActionExecutorRegister(Executors, DeviceSource, 99, @ExecuteDevice, Error));
  Check('помилка дубльованого виконавця пояснена', Error <> '');
  Check('виконавець без процедури відхиляється',
    not ActionExecutorRegister(Executors, ServiceSource, 33, nil, Error));
  Check('відмова не додає порожній виконавець', Executors.Count = 3);

  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('дія ядра доходить до його виконавця', DispatchResult = adrExecuted);
  Check('виконавець отримує свій контекст і номер дії',
    (LastExecutor = 1) and (LastOwner = 11) and
    (LastActionIndex = ActionIndex) and (ActionIndex = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('дія пристрою доходить до його виконавця', DispatchResult = adrExecuted);
  Check('виконавець пристрою отримує свій контекст',
    (LastExecutor = 2) and (LastOwner = 22) and (ActionIndex = 1));

  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acSelection, ActionIndex);
  Check('дія програми доходить до її виконавця', DispatchResult = adrExecuted);
  Check('виконавець програми отримує свій контекст',
    (LastExecutor = 4) and (LastOwner = 44) and (ActionIndex = 4));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'service.network.connect', acDesk, ActionIndex);
  Check('без виконавця дія не виконується',
    (DispatchResult = adrNoExecutor) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('інше джерело не може виконати дію драйвера',
    (DispatchResult = adrWrongOwner) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acDesk, ActionIndex);
  Check('диспетчер не виходить за контекст дії',
    (DispatchResult = adrWrongContext) and (Calls = 0));

  Check('власник може вимкнути свою дію',
    ActionRegistrySetStateFromSource(Actions, DeviceSource,
      'device.gp107.display.reset', aaDisabled, 'дисплей не готовий',
      False, Error));
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('вимкнена дія не доходить до виконавця',
    (DispatchResult = adrDisabled) and (Calls = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.unknown', acWindow, ActionIndex);
  Check('невідома дія відхиляється', DispatchResult = adrUnknownAction);
  Check('невідома дія не має індексу', ActionIndex = -1);
  DispatchResult := ActionDispatch(Actions, Executors, BadSource,
    'device.gp107.display.mode', acWindow, ActionIndex);
  Check('невизначене джерело відхиляється', DispatchResult = adrInvalidSource);

  Executors.Count := ActionMax + 1;
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('пошкоджений реєстр відхиляється до виклику',
    (DispatchResult = adrInvalidRegistry) and (Calls = 0));
  Executors.Count := 3;

  CallbackAccept := False;
  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acWindow, ActionIndex);
  Check('відмова виконавця повертається виклику', DispatchResult = adrRejected);
  Check('виконавець справді отримав виклик', LastExecutor = 4);
  CallbackAccept := True;

  Executors.Count := ActionMax + 1;
  Check('пошкоджений реєстр виконавців зупиняє від''єднання',
    not ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('відмова від''єднання не змінює реєстр дій',
    (Actions.Count = 5) and (ActionsRemoved = 0) and
    (not ExecutorRemoved));
  Executors.Count := 3;

  Check('від''єднання драйвера проходить однією операцією',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('від''єднання вилучило обидві дії драйвера й виконавця',
    (ActionsRemoved = 2) and ExecutorRemoved);
  Check('після від''єднання дії драйвера зникли',
    (ActionRegistryFindId(Actions, 'device.gp107.display.reset') < 0) and
    (ActionRegistryFindId(Actions, 'device.gp107.display.mode') < 0));
  Check('після від''єднання реєстри стиснулися',
    (Actions.Count = 3) and (Executors.Count = 2));
  Check('інші джерела зберегли дії й виконавців',
    (ActionRegistryFindId(Actions, 'kernel.input.resume') >= 0) and
    (ActionRegistryFindId(Actions, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Actions, 'app.editor.build') >= 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('від''єднане джерело більше не може виконувати свої дії',
    (DispatchResult = adrUnknownAction) and (Calls = 0));

  Check('повторне від''єднання є безпечним',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  Check('невалідний контекст відмовляє без виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acIcon, ActionIndex) = adrWrongContext);

  WriteLn('vy_action_dispatch selftest: ', Checks, ' перевірок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-DISPATCH-SELFTEST-PASS');
  Halt(Failures);
end.