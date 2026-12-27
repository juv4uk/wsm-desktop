{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест спільної диспетчеризації до виконавців джерел дій. }
program vy_action_dispatch_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  BuildAction := Default(TActionSpec);
  BuildAction.Identifier := Identifier;
  BuildAction.Caption := Caption;
  BuildAction.Group := 'test';
  BuildAction.Order := 10;
  BuildAction.Contexts := Contexts;
  BuildAction.Availability := aaEnabled;
end;

function RecordCall(ExecutorKind, OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  LastExecutor := ExecutorKind;
  LastOwner := OwnerContext;
  LastActionIndex := Index;
  RecordCall := CallbackAccept;
end;

function ExecuteKernel(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteKernel := RecordCall(1, OwnerContext, Index);
end;

function ExecuteDevice(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteDevice := RecordCall(2, OwnerContext, Index);
end;

function ExecuteService(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteService := RecordCall(3, OwnerContext, Index);
end;

function ExecuteApplication(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteApplication := RecordCall(4, OwnerContext, Index);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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

  SavedExecutor := Executors.Items[1];
  Executors.Items[1] := Executors.Items[0];
  Calls := 0;
  Check('повторне джерело робить реєстр виконавців недійсним для виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('неоднозначний реєстр не викликає жодного виконавця', Calls = 0);
  Check('неоднозначний реєстр блокує від''єднання до зміни дій',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Check('реєстрація блокується для неоднозначного реєстру',
    (not ActionExecutorRegister(Executors, ServiceSource, 66,
      @ExecuteService, Error)) and (Executors.Count = 2));
  Executors.Items[1] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Execute := nil;
  Calls := 0;
  Check('порожній запис виконавця робить реєстр недійсним для виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('порожній виконавець не викликає стороннього коду', Calls = 0);
  Check('порожній виконавець блокує від''єднання до зміни дій',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].OwnerContext := -1;
  Calls := 0;
  Check('від''ємний контекст у записі робить реєстр недійсним',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('від''ємний контекст блокує від''єднання без часткової зміни',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Source := BadSource;
  Calls := 0;
  Check('некоректне джерело в записі робить реєстр недійсним',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('некоректне джерело блокує від''єднання без часткової зміни',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  ActionRegistryInit(AtomicActions);
  ActionExecutorRegistryInit(AtomicExecutors);
  ConnectSpecs[0] := BuildAction('device.atomic.first', 'Перша дія',
    [acWindow]);
  ConnectSpecs[1] := BuildAction('device.atomic.second', 'Друга дія',
    [acWindow]);
  Check('під''єднання атомарно додає дії та виконавця',
    ActionSourceConnect(AtomicActions, AtomicExecutors, DeviceSource,
      ConnectSpecs, 55, @ExecuteDevice, Error) and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));
  DispatchResult := ActionDispatch(AtomicActions, AtomicExecutors,
    DeviceSource, 'device.atomic.second', acWindow, ActionIndex);
  Check('атомарно під''єднаний виконавець уже може виконувати дії',
    (DispatchResult = adrExecuted) and (LastOwner = 55) and
    (LastActionIndex = 1));

  InvalidConnectSpecs[0] := BuildAction('service.network.new',
    'Нова дія', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('Bad.ID',
    'Некоректний ідентифікатор на другому кроці', [acWindow]);
  Check('помилка другої дії відхиляє все під''єднання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('часткові дії та виконавець не потрапили в початкові реєстри',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.new') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.key.first',
    'Перша дія з клавішею', [acWindow]);
  InvalidConnectSpecs[0].Shortcut.Present := True;
  InvalidConnectSpecs[0].Shortcut.Key := Ord('x');
  InvalidConnectSpecs[0].Shortcut.Modifiers := ActionModCtrl;
  InvalidConnectSpecs[1] := BuildAction('service.network.key.second',
    'Друга дія з тією самою клавішею', [acWindow]);
  InvalidConnectSpecs[1].Shortcut := InvalidConnectSpecs[0].Shortcut;
  Check('повторне сполучення в наборі відхиляє все під''єднання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('конфлікт у наборі не додає жодної дії',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.key.first') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.same-id',
    'Перше оголошення', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('service.network.same-id',
    'Друге оголошення', [acWindow]);
  Check('повторний ідентифікатор усередині набору відхиляється атомарно',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('повторний ідентифікатор не лишає часткової дії',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  AtomicActions.Items[0].Shortcut.Present := True;
  AtomicActions.Items[0].Shortcut.Key := Ord('q');
  AtomicActions.Items[0].Shortcut.Modifiers := ActionModCtrl;
  SingleConnectSpec[0] := BuildAction('service.network.existing-key',
    'Дія з уже зайнятим сполученням', [acWindow]);
  SingleConnectSpec[0].Shortcut := AtomicActions.Items[0].Shortcut;
  Check('сполучення, вже зайняте реєстром, відхиляє під''єднання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error));
  Check('конфлікт із наявним реєстром не лишає часткової дії',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.existing-key') < 0));
  AtomicActions.Items[0].Shortcut := Default(TActionShortcut);

  SingleConnectSpec[0] := BuildAction('device.atomic.first',
    'Такий самий текстовий ID іншого джерела', [acWindow]);
  Check('відсутній виконавець відхиляє під''єднання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, nil, Error));
  Check('відсутній виконавець не лишає часткової дії',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.pending') < 0));

  Check('порожній набір дій не створює порожнього джерела',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      [], 66, @ExecuteService, Error) = False);
  Check('атомарне під''єднання дозволяє повторний ID іншого джерела',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error) and
    (AtomicActions.Count = 3) and (AtomicExecutors.Count = 2));
  Check('повторний ID між джерелами виконується власним виконавцем',
    (ActionDispatch(AtomicActions, AtomicExecutors, ServiceSource,
      'device.atomic.first', acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 66) and (LastExecutor = 3));
  Check('від''єднання прибирає щойно під''єднану службу',
    ActionSourceDisconnect(AtomicActions, AtomicExecutors, ServiceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  Check('невалідний контекст відмовляє без виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acIcon, ActionIndex) = adrWrongContext);

  ActionRegistryInit(DuplicateIdActions);
  ActionExecutorRegistryInit(DuplicateIdExecutors);
  Check('створюються різні типи джерел з однаковою назвою',
    ActionSourceCreate(askKernel, 'shared', DuplicateKernelSource, Error) and
    ActionSourceCreate(askDevice, 'shared', DuplicateDeviceSource, Error));
  Action := BuildAction('shared.command', 'Команда ядра', [acWindow]);
  Check('ядро реєструє спільний текстовий ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateKernelSource, Action, Error));
  Action := BuildAction('shared.command', 'Команда пристрою', [acWindow]);
  Check('драйвер може мати той самий текстовий ID',
    ActionRegistryRegisterFromSource(DuplicateIdActions,
      DuplicateDeviceSource, Action, Error));
  Check('обидва власники мають власного виконавця',
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateKernelSource,
      71, @ExecuteKernel, Error) and
    ActionExecutorRegister(DuplicateIdExecutors, DuplicateDeviceSource,
      72, @ExecuteDevice, Error));
  Calls := 0;
  Check('диспетчер знаходить команду ядра за парою власник та ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateKernelSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 1) and (LastOwner = 71) and (Calls = 1));
  Check('диспетчер знаходить команду драйвера з тим самим ID',
    (ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      DuplicateDeviceSource, 'shared.command', acWindow, ActionIndex) = adrExecuted) and
    (LastExecutor = 2) and (LastOwner = 72) and (Calls = 2));
  Check('третє джерело не може виконати чужий спільний ID',
    ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      ServiceSource, 'shared.command', acWindow, ActionIndex) = adrWrongOwner);

  WriteLn('vy_action_dispatch selftest: ', Checks, ' перевірок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-DISPATCH-SELFTEST-PASS');
  Halt(Failures);
end.