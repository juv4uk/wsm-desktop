{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест походження дій: програми, ядро, драйвери та служби користуються одним реєстром. }
program vy_actions_source_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  vy_actions, vy_actions_search;

type
  TRepeatToken = string[63];

var
  Registry: TActionRegistry;
  KernelSource, DeviceSource, ServiceSource, AppSource, SameIdOtherKind: TActionSource;
  InvalidSource, FoundSource: TActionSource;
  Action, ConflictingAction, LegacyAction: TActionSpec;
  Error: TActionError;
  Removed, Failures, Checks: LongInt;
  Search: TActionSearchResult;

function RepeatToken(C: Char; Count: LongInt): TRepeatToken;
var
  N: LongInt;
begin
  RepeatToken := '';
  for N := 1 to Count do
    RepeatToken := RepeatToken + C;
end;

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

function BuildAction(const Identifier, Caption, Group: string;
  Order, Key, Modifiers: LongInt; HasShortcut: Boolean;
  Contexts: TActionContexts): TActionSpec;
begin
  BuildAction := Default(TActionSpec);
  BuildAction.Identifier := Identifier;
  BuildAction.Caption := Caption;
  BuildAction.Group := Group;
  BuildAction.Order := Order;
  BuildAction.Contexts := Contexts;
  BuildAction.Availability := aaEnabled;
  BuildAction.Shortcut.Present := HasShortcut;
  if HasShortcut then
  begin
    BuildAction.Shortcut.Key := Key;
    BuildAction.Shortcut.Modifiers := Modifiers;
  end;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failures := 0;
  ActionRegistryInit(Registry);
  Check('єдиний реєстр починається порожнім', Registry.Count = 0);

  Check('створюється джерело ядра',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error));
  Check('створюється джерело драйвера',
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error));
  Check('створюється джерело служби',
    ActionSourceCreate(askService, 'network', ServiceSource, Error));
  Check('створюється джерело програми',
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));
  Check('ідентичність містить і тип, і назву',
    not ActionSourceEqual(DeviceSource, ServiceSource));

  Check('невизначене джерело не можна створити',
    not ActionSourceCreate(askUnowned, 'ghost', InvalidSource, Error));
  Check('ідентифікатор джерела з пробілом відхиляється',
    not ActionSourceCreate(askDevice, 'bad device', InvalidSource, Error));
  Check('невизначене джерело не рівне самому собі',
    not ActionSourceEqual(InvalidSource, InvalidSource));
  Check('ідентифікатор джерела понад 31 символ відхиляється',
    not ActionSourceCreate(askDevice,
      RepeatToken('a', ActionSourceIdentifierMax + 1), InvalidSource, Error));
  Check('порожній ідентифікатор джерела відхиляється',
    not ActionSourceCreate(askKernel, '', InvalidSource, Error));

  Action := BuildAction('kernel.input.keyboard', 'Стан клавіатури',
    'input', 10, 0, 0, False, [acDesk, acWindow]);
  Check('ядро публікує дію у спільний реєстр',
    ActionRegistryRegisterFromSource(Registry, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    'display', 10, Ord('r'), ActionModCtrl or ActionModAlt, True,
    [acWindow, acIcon]);
  Check('драйвер публікує першу дію',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', 'Змінити режим',
    'display', 20, 0, 0, False, [acWindow]);
  Check('той самий драйвер публікує другу дію',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', 'Під''єднати мережу',
    'network', 10, 0, 0, False, [acDesk, acWindow]);
  Check('служба публікує дію у спільний реєстр',
    ActionRegistryRegisterFromSource(Registry, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', 'Зібрати',
    'editor', 10, Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check('програма публікує дію у той самий реєстр',
    ActionRegistryRegisterFromSource(Registry, AppSource, Action, Error));

  Check('усі чотири типи джерел користуються одним реєстром',
    Registry.Count = 5);
  Check('пошук бачить дію драйвера без окремого реєстру',
    ActionRegistryFindId(Registry, 'device.gp107.display.reset') = 1);
  Check('клавіші всіх джерел мають спільну унікальність',
    (ActionRegistryFindShortcut(Registry, Ord('r'),
      ActionModCtrl or ActionModAlt) = 1) and
    (ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 4));
  Check('контексти лишаються незалежними від походження',
    (ActionRegistryContextCount(Registry, acWindow) = 5) and
    (ActionRegistryContextCount(Registry, acIcon) = 1));

  Check('походження дії ядра читається',
    ActionRegistrySourceAt(Registry, 0, FoundSource) and
    ActionSourceEqual(FoundSource, KernelSource));
  Check('походження дії драйвера читається',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, DeviceSource));
  Check('походження дії служби читається',
    ActionRegistrySourceAt(Registry, 3, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('походження дії програми читається',
    ActionRegistrySourceAt(Registry, 4, FoundSource) and
    ActionSourceEqual(FoundSource, AppSource));
  Check('запит поза межами реєстру не повертає джерело',
    not ActionRegistrySourceAt(Registry, Registry.Count, FoundSource));

  ConflictingAction := BuildAction('device.gp107.display.reset',
    'Конфліктний повтор', 'other', 10, 0, 0, False, [acWindow]);
  Check('те саме джерело не може повторно зайняти власний ID',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      ConflictingAction, Error));
  Check('повтор власного ID не змінює спільний реєстр',
    Registry.Count = 5);
  ConflictingAction := BuildAction('device.gp107.display.other',
    'Інша дія з тією самою клавішею', 'display', 30,
    Ord('r'), ActionModCtrl or ActionModAlt, True, [acWindow]);
  Check('спільний реєстр відхиляє однакове скорочення з іншого джерела',
    not ActionRegistryRegisterFromSource(Registry, ServiceSource,
      ConflictingAction, Error) and (Registry.Count = 5));

  Check('не-власник не може змінити дію драйвера',
    not ActionRegistrySetStateFromSource(Registry, ServiceSource,
      'device.gp107.display.reset', aaDisabled, 'чужа дія', False, Error));
  Check('старий setter не обходить власність',
    not ActionRegistrySetState(Registry, 'device.gp107.display.reset',
      aaDisabled, 'обхід власника', False, Error));
  Check('відмова не змінила доступність',
    Registry.Items[1].Availability = aaEnabled);

  Check('власник вимикає власну дію з поясненням',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaDisabled,
      'дисплей не відповідає', True, Error));
  Check('вимкнена дія лишається видимою в контексті',
    ActionRegistryContextCount(Registry, acIcon) = 1);
  Check('вимкнена дія не може виконуватися',
    not ActionCanRunInContext(Registry.Items[1], acIcon));
  Search := ActionSearch(Registry, 'device.gp107.display.reset');
  Check('спільний пошук знаходить вимкнену дію драйвера',
    (Search.Count = 1) and (Search.Hits[0].Index = 1) and
    (Registry.Items[Search.Hits[0].Index].Availability = aaDisabled));
  Check('власник може знову ввімкнути власну дію',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));
  Check('повторне ввімкнення відновлює виконуваність',
    ActionCanRunInContext(Registry.Items[1], acWindow));

  LegacyAction := BuildAction('legacy.compat', 'Перехідна дія',
    'legacy', 10, 0, 0, False, [acWindow]);
  LegacyAction.Source := DeviceSource;
  Check('перехідна реєстрація очищує чужий Source з вхідного запису',
    ActionRegistryRegister(Registry, LegacyAction, Error));
  Check('перехідна дія явно лишається без власника',
    not ActionRegistrySourceAt(Registry, Registry.Count - 1, FoundSource));
  Check('старий setter зберігає сумісність для unowned-дій',
    ActionRegistrySetState(Registry, 'legacy.compat', aaDisabled,
      'старий адаптер', False, Error));

  Check('ідентичний текстовий ID іншого типу джерела дозволений',
    ActionSourceCreate(askApplication, 'network', SameIdOtherKind, Error));
  ConflictingAction := BuildAction('service.network.connect',
    'Команда програми з таким самим ID', 'network', 15, 0, 0, False,
    [acWindow]);
  Check('різні власники можуть мати однаковий текстовий ID',
    ActionRegistryRegisterFromSource(Registry, SameIdOtherKind,
      ConflictingAction, Error) and (Registry.Count = 7));
  Check('пошук за джерелом розрізняє однакові ID',
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, KernelSource,
      'service.network.connect') = -1));
  Check('власник змінює лише свою дію з повторним ID',
    ActionRegistrySetStateFromSource(Registry, SameIdOtherKind,
      'service.network.connect', aaDisabled, 'програма зайнята',
      False, Error) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      SameIdOtherKind, 'service.network.connect')].Availability = aaDisabled) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      ServiceSource, 'service.network.connect')].Availability = aaEnabled));
  Check('від''єднання іншого власника прибирає лише його повторний ID',
    ActionRegistryRemoveSource(Registry, SameIdOtherKind, Removed, Error) and
    (Removed = 1) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') = -1) and
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0));

  Check('від''єднання драйвера атомарно вилучає обидві його дії',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 2));
  Check('після від''єднання дії драйвера зникають',
    (ActionRegistryFindId(Registry, 'device.gp107.display.reset') = -1) and
    (ActionRegistryFindId(Registry, 'device.gp107.display.mode') = -1));
  Check('дії ядра, служби, програми та unowned лишаються',
    (Registry.Count = 4) and
    (ActionRegistryFindId(Registry, 'kernel.input.keyboard') >= 0) and
    (ActionRegistryFindId(Registry, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Registry, 'app.editor.build') >= 0) and
    (ActionRegistryFindId(Registry, 'legacy.compat') >= 0));
  Check('компактація зберігає джерела решти дій',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('повторне від''єднання є безпечним і нічого не вилучає',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 0));
  Check('невизначене джерело не може вилучати дії',
    not ActionRegistryRemoveSource(Registry, InvalidSource, Removed, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    'display', 10, 0, 0, False, [acWindow]);
  Check('після від''єднання джерело може зареєструватися знову',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));
  Check('повторна реєстрація відновлює власність',
    ActionRegistrySourceAt(Registry,
      ActionRegistryFindId(Registry, 'device.gp107.display.reset'),
      FoundSource) and ActionSourceEqual(FoundSource, DeviceSource));

  Check('неправильна дія від джерела відхиляється атомарно',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      BuildAction('Bad.ID', 'Погано', 'display', 30, 0, 0, False,
        [acWindow]), Error));
  Check('неправильна дія не збільшує лічильник',
    Registry.Count = 5);

  WriteLn('vy_actions_source selftest: ', Checks, ' перевірок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-SOURCE-SELFTEST-PASS');
  Halt(Failures);
end.