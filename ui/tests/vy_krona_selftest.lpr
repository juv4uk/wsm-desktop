{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест єдиного стану Крони: джерела, дії та виконавці. }
program vy_krona_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  BuildAction := Default(TActionSpec);
  BuildAction.Identifier := Identifier;
  BuildAction.Caption := Caption;
  BuildAction.Group := 'krona';
  BuildAction.Order := 10;
  BuildAction.Contexts := Contexts;
  BuildAction.Availability := aaEnabled;
end;

function RecordCall(OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  LastOwner := OwnerContext;
  LastActionIndex := Index;
  RecordCall := CallbackAccept;
end;

function ExecuteKernel(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteKernel := RecordCall(OwnerContext, Index);
end;

function ExecuteDevice(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteDevice := RecordCall(OwnerContext, Index);
end;

function ExecuteApplication(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteApplication := RecordCall(OwnerContext, Index);
end;

function ExecuteService(OwnerContext, Index: LongInt): Boolean;
begin
  ExecuteService := RecordCall(OwnerContext, Index);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failures := 0;
  Calls := 0;
  LastOwner := -1;
  LastActionIndex := -1;
  CallbackAccept := True;

  KronaInit(Krona);
  KronaInit(OtherKrona);
  Check('дві Крони мають незалежний початковий стан',
    (KronaActionCount(Krona) = 0) and (KronaActionCount(OtherKrona) = 0));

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
  Check('ядро під''єднує виконавця до оголошення першої дії',
    KronaRegisterSource(Krona, KernelSource, 11, @ExecuteKernel, Error) and
    (KronaActionCount(Krona) = 0) and (KronaSourceActionCount(Krona, KernelSource) = 0));
  Check('повторне під''єднання того самого джерела відхиляється',
    not KronaRegisterSource(Krona, KernelSource, 11, @ExecuteKernel, Error));
  Check('дія без під''єднаного джерела відхиляється',
    not KronaRegisterAction(Krona, AppSource, KernelSpecs[0], Error) and
    (KronaActionCount(Krona) = 0));
  Check('перша дія ядра додається окремо до спільного реєстру',
    KronaRegisterAction(Krona, KernelSource, KernelSpecs[0], Error));
  Check('друга дія ядра додається без повторної реєстрації виконавця',
    KronaRegisterAction(Krona, KernelSource, KernelSpecs[1], Error));
  Check('обидві дії ядра з''явилися в одній Кроні',
    (KronaActionCount(Krona) = 2) and
    (KronaSourceActionCount(Krona, KernelSource) = 2) and
    (KronaFindAction(Krona, 'kernel.input.resume') = 0) and
    (KronaFindAction(Krona, 'kernel.input.pause') = 1));
  Check('локальний індекс джерела зіставляється з індексом спільного реєстру',
    KronaReadSourceAction(Krona, KernelSource, 1, Snapshot, RegistryIndex) and
    (Snapshot.Identifier = 'kernel.input.pause') and (RegistryIndex = 1));
  Check('джерело отримує копію лише власних дій',
    KronaCopySourceActions(Krona, KernelSource, SnapshotRegistry) and
    (SnapshotRegistry.Count = 2) and
    ActionSourceEqual(SnapshotRegistry.Items[0].Source, KernelSource) and
    ActionSourceEqual(SnapshotRegistry.Items[1].Source, KernelSource));
  SnapshotRegistry.Items[0].Caption := 'Підмінений підпис';
  Check('зміна проєкції не змінює спільний реєстр',
    KronaReadAction(Krona, 0, Snapshot) and
    (Snapshot.Caption = KernelSpecs[0].Caption));

  DeviceSpecs[0] := BuildAction('device.gp107.display.reset',
    'Скинути дисплей', [acWindow, acIcon]);
  Check('драйвер під''єднується до тієї самої Крони',
    KronaConnectSource(Krona, DeviceSource, DeviceSpecs, 22,
      @ExecuteDevice, Error));
  Check('реєстр Крони містить дії різних джерел',
    (KronaActionCount(Krona) = 3) and
    (KronaFindAction(Krona, 'device.gp107.display.reset') = 2));

  Check('читання дії повертає копію її опису',
    KronaReadAction(Krona, 2, Snapshot) and
    (Snapshot.Identifier = 'device.gp107.display.reset') and
    ActionSourceEqual(Snapshot.Source, DeviceSource));
  Snapshot.Caption := 'Підмінений підпис';
  Check('зміна копії не змінює запис Крони',
    KronaReadAction(Krona, 2, Action) and
    (Action.Caption <> Snapshot.Caption));
  Check('неіснуючий індекс не читається',
    (not KronaReadAction(Krona, 99, Snapshot)) and
    (Snapshot.Identifier = ''));

  Calls := 0;
  DispatchResult := KronaDispatch(Krona, KernelSource,
    'kernel.input.resume', acDesk, ActionIndex);
  Check('виконання ядрової дії проходить через Крону',
    (DispatchResult = adrExecuted) and (Calls = 1) and
    (LastOwner = 11) and (LastActionIndex = 0));
  DispatchResult := KronaDispatch(Krona, DeviceSource,
    'device.gp107.display.reset', acIcon, ActionIndex);
  Check('виконання дії драйвера проходить через ту саму Крону',
    (DispatchResult = adrExecuted) and (Calls = 2) and
    (LastOwner = 22) and (LastActionIndex = 2));

  Calls := 0;
  Check('інше джерело не може виконати дію ядра',
    KronaDispatch(Krona, DeviceSource, 'kernel.input.resume',
      acDesk, ActionIndex) = adrWrongOwner);
  Check('невідповідний контекст не доходить до виконавця',
    (KronaDispatch(Krona, KernelSource, 'kernel.input.resume',
      acIcon, ActionIndex) = adrWrongContext) and (Calls = 0));

  Check('власник змінює доступність своєї дії',
    KronaSetActionState(Krona, DeviceSource,
      'device.gp107.display.reset', aaDisabled, 'дисплей не готовий',
      False, Error));
  Calls := 0;
  Check('вимкнена дія залишається видимою, але не виконується',
    (KronaDispatch(Krona, DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrDisabled) and (Calls = 0));
  Check('інше джерело не може змінити доступність чужої дії',
    not KronaSetActionState(Krona, AppSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));

  Check('застосунок спершу реєструє виконавця без дій',
    KronaRegisterSource(Krona, AppSource, 33, @ExecuteApplication, Error));
  Check('некоректна декларація програми не змінює спільний реєстр',
    not KronaRegisterAction(Krona, AppSource,
      BuildAction('app editor open', 'Погана дія', [acWindow]), Error) and
    (KronaActionCount(Krona) = 3));
  Check('застосунок оголошує дію пізніше окремою операцією',
    KronaRegisterAction(Krona, AppSource,
      BuildAction('app.editor.open', 'Відкрити', [acWindow]), Error));
  Check('зареєстрована програма виконується через спільну Крону',
    (KronaDispatch(Krona, AppSource, 'app.editor.open',
      acWindow, ActionIndex) = adrExecuted) and
    (LastOwner = 33));
  ServiceSpecs[0] := BuildAction('service.network.connect',
    'Під''єднати мережу', [acDesk, acWindow]);
  Check('служба спершу під''єднує виконавця',
    KronaRegisterSource(Krona, ServiceSource, 44, @ExecuteService, Error));
  Check('служба додає дію після під''єднання',
    KronaRegisterAction(Krona, ServiceSource, ServiceSpecs[0], Error));
  Check('ядро, драйвер, програма та служба мають один реєстр',
    (KronaActionCount(Krona) = 5) and
    (KronaFindAction(Krona, 'service.network.connect') = 4));
  Calls := 0;
  Check('дія служби проходить тим самим диспетчером',
    (KronaDispatch(Krona, ServiceSource, 'service.network.connect',
      acDesk, ActionIndex) = adrExecuted) and
    (Calls = 1) and (LastOwner = 44) and (LastActionIndex = 4));
  Check('інша Крона не бачить чужих джерел',
    (KronaActionCount(OtherKrona) = 0) and
    (KronaFindAction(OtherKrona, 'kernel.input.resume') < 0));

  Check('від''єднання драйвера прибирає всі його дії та виконавця',
    KronaDisconnectSource(Krona, DeviceSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 1) and ExecutorRemoved);
  Check('після від''єднання дія драйвера зникла',
    (KronaActionCount(Krona) = 4) and
    (KronaFindAction(Krona, 'device.gp107.display.reset') < 0));
  Calls := 0;
  Check('від''єднане джерело не може виконувати старі дії',
    KronaDispatch(Krona, DeviceSource, 'device.gp107.display.reset',
      acWindow, ActionIndex) = adrUnknownAction);
  Check('ядро, програма та служба лишаються у Кроні',
    (KronaFindAction(Krona, 'kernel.input.resume') >= 0) and
    (KronaFindAction(Krona, 'app.editor.open') >= 0) and
    (KronaFindAction(Krona, 'service.network.connect') >= 0));

  Check('від''єднання невідомого джерела безпечне',
    KronaDisconnectSource(Krona, OtherSource, ActionsRemoved,
      ExecutorRemoved, Error) and
    (ActionsRemoved = 0) and (not ExecutorRemoved));

  WriteLn('vy_krona selftest: ', Checks, ' перевірок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('KRONA-SELFTEST-PASS');
  Halt(Failures);
end.