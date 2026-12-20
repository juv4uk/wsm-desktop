{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест сп╕льно╖ диспетчеризац╕╖ до виконавц╕в джерел д╕й. }
program vy_action_dispatch_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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

  Action := BuildAction('kernel.input.resume', 'Продовжити вв╕д', [acDesk, acWindow]);
  Check('д╕я ядра ╓ у сп╕льному ре╓стр╕',
    ActionRegistryRegisterFromSource(Actions, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    [acWindow, acIcon]);
  Check('д╕я драйвера ╓ у сп╕льному ре╓стр╕',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', 'Зм╕нити режим',
    [acWindow]);
  Check('друга д╕я того самого драйвера ре╓стру╓ться',
    ActionRegistryRegisterFromSource(Actions, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', 'П╕д''╓днати мережу',
    [acDesk, acWindow]);
  Check('д╕я служби ╓ у сп╕льному ре╓стр╕',
    ActionRegistryRegisterFromSource(Actions, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', 'З╕брати', [acWindow, acSelection]);
  Check('д╕я програми ╓ у сп╕льному ре╓стр╕',
    ActionRegistryRegisterFromSource(Actions, AppSource, Action, Error));
  Check('ус╕ джерела використовують один ре╓стр', Actions.Count = 5);

  Check('в╕д''╓мний контекст власника в╕дхиля╓ться',
    not ActionExecutorRegister(Executors, KernelSource, -1, @ExecuteKernel, Error));
  Check('в╕дмова не ре╓стру╓ виконавця',
    Executors.Count = 0);
  Check('виконавець ядра ре╓стру╓ться',
    ActionExecutorRegister(Executors, KernelSource, 11, @ExecuteKernel, Error));
  Check('виконавець драйвера ре╓стру╓ться',
    ActionExecutorRegister(Executors, DeviceSource, 22, @ExecuteDevice, Error));
  Check('виконавець програми ре╓стру╓ться',
    ActionExecutorRegister(Executors, AppSource, 44, @ExecuteApplication, Error));
  Check('служба поки не ма╓ виконавця', Executors.Count = 3);

  Check('дубльований виконавець джерела в╕дхиля╓ться',
    not ActionExecutorRegister(Executors, DeviceSource, 99, @ExecuteDevice, Error));
  Check('помилка дубльованого виконавця пояснена', Error <> '');
  Check('виконавець без процедури в╕дхиля╓ться',
    not ActionExecutorRegister(Executors, ServiceSource, 33, nil, Error));
  Check('в╕дмова не дода╓ порожн╕й виконавець', Executors.Count = 3);

  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('д╕я ядра доходить до його виконавця', DispatchResult = adrExecuted);
  Check('виконавець отриму╓ св╕й контекст ╕ номер д╕╖',
    (LastExecutor = 1) and (LastOwner = 11) and
    (LastActionIndex = ActionIndex) and (ActionIndex = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('д╕я пристрою доходить до його виконавця', DispatchResult = adrExecuted);
  Check('виконавець пристрою отриму╓ св╕й контекст',
    (LastExecutor = 2) and (LastOwner = 22) and (ActionIndex = 1));

  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acSelection, ActionIndex);
  Check('д╕я програми доходить до ╖╖ виконавця', DispatchResult = adrExecuted);
  Check('виконавець програми отриму╓ св╕й контекст',
    (LastExecutor = 4) and (LastOwner = 44) and (ActionIndex = 4));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'service.network.connect', acDesk, ActionIndex);
  Check('без виконавця д╕я не викону╓ться',
    (DispatchResult = adrNoExecutor) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, ServiceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('╕нше джерело не може виконати д╕ю драйвера',
    (DispatchResult = adrWrongOwner) and (Calls = 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acDesk, ActionIndex);
  Check('диспетчер не виходить за контекст д╕╖',
    (DispatchResult = adrWrongContext) and (Calls = 0));

  Check('власник може вимкнути свою д╕ю',
    ActionRegistrySetStateFromSource(Actions, DeviceSource,
      'device.gp107.display.reset', aaDisabled, 'дисплей не готовий',
      False, Error));
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('вимкнена д╕я не доходить до виконавця',
    (DispatchResult = adrDisabled) and (Calls = 0));

  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.unknown', acWindow, ActionIndex);
  Check('нев╕дома д╕я в╕дхиля╓ться', DispatchResult = adrUnknownAction);
  Check('нев╕дома д╕я не ма╓ ╕ндексу', ActionIndex = -1);
  DispatchResult := ActionDispatch(Actions, Executors, BadSource,
    'device.gp107.display.mode', acWindow, ActionIndex);
  Check('невизначене джерело в╕дхиля╓ться', DispatchResult = adrInvalidSource);

  Executors.Count := ActionMax + 1;
  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('пошкоджений ре╓стр в╕дхиля╓ться до виклику',
    (DispatchResult = adrInvalidRegistry) and (Calls = 0));
  Executors.Count := 3;

  CallbackAccept := False;
  DispatchResult := ActionDispatch(Actions, Executors, AppSource,
    'app.editor.build', acWindow, ActionIndex);
  Check('в╕дмова виконавця поверта╓ться виклику', DispatchResult = adrRejected);
  Check('виконавець справд╕ отримав виклик', LastExecutor = 4);
  CallbackAccept := True;

  Executors.Count := ActionMax + 1;
  Check('пошкоджений ре╓стр виконавц╕в зупиня╓ в╕д''╓днання',
    not ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('в╕дмова в╕д''╓днання не зм╕ню╓ ре╓стр д╕й',
    (Actions.Count = 5) and (ActionsRemoved = 0) and
    (not ExecutorRemoved));
  Executors.Count := 3;

  Check('в╕д''╓днання драйвера проходить одн╕╓ю операц╕╓ю',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error));
  Check('в╕д''╓днання вилучило обидв╕ д╕╖ драйвера й виконавця',
    (ActionsRemoved = 2) and ExecutorRemoved);
  Check('п╕сля в╕д''╓днання д╕╖ драйвера зникли',
    (ActionRegistryFindId(Actions, 'device.gp107.display.reset') < 0) and
    (ActionRegistryFindId(Actions, 'device.gp107.display.mode') < 0));
  Check('п╕сля в╕д''╓днання ре╓стри стиснулися',
    (Actions.Count = 3) and (Executors.Count = 2));
  Check('╕нш╕ джерела зберегли д╕╖ й виконавц╕в',
    (ActionRegistryFindId(Actions, 'kernel.input.resume') >= 0) and
    (ActionRegistryFindId(Actions, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Actions, 'app.editor.build') >= 0));

  Calls := 0;
  DispatchResult := ActionDispatch(Actions, Executors, DeviceSource,
    'device.gp107.display.reset', acWindow, ActionIndex);
  Check('в╕д''╓днане джерело б╕льше не може виконувати сво╖ д╕╖',
    (DispatchResult = adrUnknownAction) and (Calls = 0));

  Check('повторне в╕д''╓днання ╓ безпечним',
    ActionSourceDisconnect(Actions, Executors, DeviceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  SavedExecutor := Executors.Items[1];
  Executors.Items[1] := Executors.Items[0];
  Calls := 0;
  Check('повторне джерело робить ре╓стр виконавц╕в нед╕йсним для виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('неоднозначний ре╓стр не виклика╓ жодного виконавця', Calls = 0);
  Check('неоднозначний ре╓стр блоку╓ в╕д''╓днання до зм╕ни д╕й',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Check('ре╓страц╕я блоку╓ться для неоднозначного ре╓стру',
    (not ActionExecutorRegister(Executors, ServiceSource, 66,
      @ExecuteService, Error)) and (Executors.Count = 2));
  Executors.Items[1] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Execute := nil;
  Calls := 0;
  Check('порожн╕й запис виконавця робить ре╓стр нед╕йсним для виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('порожн╕й виконавець не виклика╓ стороннього коду', Calls = 0);
  Check('порожн╕й виконавець блоку╓ в╕д''╓днання до зм╕ни д╕й',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].OwnerContext := -1;
  Calls := 0;
  Check('в╕д''╓мний контекст у запис╕ робить ре╓стр нед╕йсним',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('в╕д''╓мний контекст блоку╓ в╕д''╓днання без частково╖ зм╕ни',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  SavedExecutor := Executors.Items[0];
  Executors.Items[0].Source := BadSource;
  Calls := 0;
  Check('некоректне джерело в запис╕ робить ре╓стр нед╕йсним',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acDesk, ActionIndex) = adrInvalidRegistry);
  Check('некоректне джерело блоку╓ в╕д''╓днання без частково╖ зм╕ни',
    (not ActionSourceDisconnect(Actions, Executors, KernelSource,
      ActionsRemoved, ExecutorRemoved, Error)) and
    (Actions.Count = 3) and (Executors.Count = 2) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));
  Executors.Items[0] := SavedExecutor;

  ActionRegistryInit(AtomicActions);
  ActionExecutorRegistryInit(AtomicExecutors);
  ConnectSpecs[0] := BuildAction('device.atomic.first', 'Перша д╕я',
    [acWindow]);
  ConnectSpecs[1] := BuildAction('device.atomic.second', 'Друга д╕я',
    [acWindow]);
  Check('п╕д''╓днання атомарно дода╓ д╕╖ та виконавця',
    ActionSourceConnect(AtomicActions, AtomicExecutors, DeviceSource,
      ConnectSpecs, 55, @ExecuteDevice, Error) and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));
  DispatchResult := ActionDispatch(AtomicActions, AtomicExecutors,
    DeviceSource, 'device.atomic.second', acWindow, ActionIndex);
  Check('атомарно п╕д''╓днаний виконавець уже може виконувати д╕╖',
    (DispatchResult = adrExecuted) and (LastOwner = 55) and
    (LastActionIndex = 1));

  InvalidConnectSpecs[0] := BuildAction('service.network.new',
    'Нова д╕я', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('Bad.ID',
    'Некоректний ╕дентиф╕катор на другому кроц╕', [acWindow]);
  Check('помилка друго╖ д╕╖ в╕дхиля╓ все п╕д''╓днання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('частков╕ д╕╖ та виконавець не потрапили в початков╕ ре╓стри',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.new') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.key.first',
    'Перша д╕я з клав╕шею', [acWindow]);
  InvalidConnectSpecs[0].Shortcut.Present := True;
  InvalidConnectSpecs[0].Shortcut.Key := Ord('x');
  InvalidConnectSpecs[0].Shortcut.Modifiers := ActionModCtrl;
  InvalidConnectSpecs[1] := BuildAction('service.network.key.second',
    'Друга д╕я з т╕╓ю самою клав╕шею', [acWindow]);
  InvalidConnectSpecs[1].Shortcut := InvalidConnectSpecs[0].Shortcut;
  Check('повторне сполучення в набор╕ в╕дхиля╓ все п╕д''╓днання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('конфл╕кт у набор╕ не дода╓ жодно╖ д╕╖',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.key.first') < 0));

  InvalidConnectSpecs[0] := BuildAction('service.network.same-id',
    'Перше оголошення', [acWindow]);
  InvalidConnectSpecs[1] := BuildAction('service.network.same-id',
    'Друге оголошення', [acWindow]);
  Check('повторний ╕дентиф╕катор усередин╕ набору в╕дхиля╓ться атомарно',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      InvalidConnectSpecs, 66, @ExecuteService, Error));
  Check('повторний ╕дентиф╕катор не лиша╓ частково╖ д╕╖',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  AtomicActions.Items[0].Shortcut.Present := True;
  AtomicActions.Items[0].Shortcut.Key := Ord('q');
  AtomicActions.Items[0].Shortcut.Modifiers := ActionModCtrl;
  SingleConnectSpec[0] := BuildAction('service.network.existing-key',
    'Д╕я з уже зайнятим сполученням', [acWindow]);
  SingleConnectSpec[0].Shortcut := AtomicActions.Items[0].Shortcut;
  Check('сполучення, вже зайняте ре╓стром, в╕дхиля╓ п╕д''╓днання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error));
  Check('конфл╕кт ╕з наявним ре╓стром не лиша╓ частково╖ д╕╖',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.existing-key') < 0));
  AtomicActions.Items[0].Shortcut := Default(TActionShortcut);

  SingleConnectSpec[0] := BuildAction('device.atomic.first',
    'Такий самий текстовий ID ╕ншого джерела', [acWindow]);
  Check('в╕дсутн╕й виконавець в╕дхиля╓ п╕д''╓днання',
    not ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, nil, Error));
  Check('в╕дсутн╕й виконавець не лиша╓ частково╖ д╕╖',
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1) and
    (ActionRegistryFindId(AtomicActions, 'service.network.pending') < 0));

  Check('порожн╕й наб╕р д╕й не створю╓ порожнього джерела',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      [], 66, @ExecuteService, Error) = False);
  Check('атомарне п╕д''╓днання дозволя╓ повторний ID ╕ншого джерела',
    ActionSourceConnect(AtomicActions, AtomicExecutors, ServiceSource,
      SingleConnectSpec, 66, @ExecuteService, Error) and
    (AtomicActions.Count = 3) and (AtomicExecutors.Count = 2));
  Check('повторний ID м╕ж джерелами викону╓ться власним виконавцем',
    (ActionDispatch(AtomicActions, AtomicExecutors, ServiceSource,
      'device.atomic.first', acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 66) and (LastExecutor = 3));
  Check('в╕д''╓днання прибира╓ щойно п╕д''╓днану службу',
    ActionSourceDisconnect(AtomicActions, AtomicExecutors, ServiceSource,
      ActionsRemoved, ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved and
    (AtomicActions.Count = 2) and (AtomicExecutors.Count = 1));

  Check('невал╕дний контекст в╕дмовля╓ без виклику',
    ActionDispatch(Actions, Executors, KernelSource,
      'kernel.input.resume', acIcon, ActionIndex) = adrWrongContext);

  ActionRegistryInit(DuplicateIdActions);
  ActionExecutorRegistryInit(DuplicateIdExecutors);
  Check('створюються р╕зн╕ типи джерел з однаковою назвою',
    ActionSourceCreate(askKernel, 'shared', DuplicateKernelSource, Error) and
    ActionSourceCreate(askDevice, 'shared', DuplicateDeviceSource, Error));
  Action := BuildAction('shared.command', 'Команда ядра', [acWindow]);
  Check('ядро ре╓стру╓ сп╕льний текстовий ID',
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
  Check('трет╓ джерело не може виконати чужий сп╕льний ID',
    ActionDispatch(DuplicateIdActions, DuplicateIdExecutors,
      ServiceSource, 'shared.command', acWindow, ActionIndex) = adrWrongOwner);

  WriteLn('vy_action_dispatch selftest: ', Checks, ' перев╕рок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-DISPATCH-SELFTEST-PASS');
  Halt(Failures);
end.