{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест походження д╕й: програми, ядро, драйвери та служби користуються одним ре╓стром. }
program vy_actions_source_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


uses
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
  Result := '';
  for N := 1 to Count do
    Result := Result + C;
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
  Result := Default(TActionSpec);
  Result.Identifier := Identifier;
  Result.Caption := Caption;
  Result.Group := Group;
  Result.Order := Order;
  Result.Contexts := Contexts;
  Result.Availability := aaEnabled;
  Result.Shortcut.Present := HasShortcut;
  if HasShortcut then
  begin
    Result.Shortcut.Key := Key;
    Result.Shortcut.Modifiers := Modifiers;
  end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failures := 0;
  ActionRegistryInit(Registry);
  Check('╓диний ре╓стр почина╓ться порожн╕м', Registry.Count = 0);

  Check('створю╓ться джерело ядра',
    ActionSourceCreate(askKernel, 'input', KernelSource, Error));
  Check('створю╓ться джерело драйвера',
    ActionSourceCreate(askDevice, 'gp107', DeviceSource, Error));
  Check('створю╓ться джерело служби',
    ActionSourceCreate(askService, 'network', ServiceSource, Error));
  Check('створю╓ться джерело програми',
    ActionSourceCreate(askApplication, 'editor', AppSource, Error));
  Check('╕дентичн╕сть м╕стить ╕ тип, ╕ назву',
    not ActionSourceEqual(DeviceSource, ServiceSource));

  Check('невизначене джерело не можна створити',
    not ActionSourceCreate(askUnowned, 'ghost', InvalidSource, Error));
  Check('╕дентиф╕катор джерела з проб╕лом в╕дхиля╓ться',
    not ActionSourceCreate(askDevice, 'bad device', InvalidSource, Error));
  Check('невизначене джерело не р╕вне самому соб╕',
    not ActionSourceEqual(InvalidSource, InvalidSource));
  Check('╕дентиф╕катор джерела понад 31 символ в╕дхиля╓ться',
    not ActionSourceCreate(askDevice,
      RepeatToken('a', ActionSourceIdentifierMax + 1), InvalidSource, Error));
  Check('порожн╕й ╕дентиф╕катор джерела в╕дхиля╓ться',
    not ActionSourceCreate(askKernel, '', InvalidSource, Error));

  Action := BuildAction('kernel.input.keyboard', 'Стан клав╕атури',
    'input', 10, 0, 0, False, [acDesk, acWindow]);
  Check('ядро публ╕ку╓ д╕ю у сп╕льний ре╓стр',
    ActionRegistryRegisterFromSource(Registry, KernelSource, Action, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    'display', 10, Ord('r'), ActionModCtrl or ActionModAlt, True,
    [acWindow, acIcon]);
  Check('драйвер публ╕ку╓ першу д╕ю',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('device.gp107.display.mode', 'Зм╕нити режим',
    'display', 20, 0, 0, False, [acWindow]);
  Check('той самий драйвер публ╕ку╓ другу д╕ю',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));

  Action := BuildAction('service.network.connect', 'П╕д''╓днати мережу',
    'network', 10, 0, 0, False, [acDesk, acWindow]);
  Check('служба публ╕ку╓ д╕ю у сп╕льний ре╓стр',
    ActionRegistryRegisterFromSource(Registry, ServiceSource, Action, Error));

  Action := BuildAction('app.editor.build', 'З╕брати',
    'editor', 10, Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check('програма публ╕ку╓ д╕ю у той самий ре╓стр',
    ActionRegistryRegisterFromSource(Registry, AppSource, Action, Error));

  Check('ус╕ чотири типи джерел користуються одним ре╓стром',
    Registry.Count = 5);
  Check('пошук бачить д╕ю драйвера без окремого ре╓стру',
    ActionRegistryFindId(Registry, 'device.gp107.display.reset') = 1);
  Check('клав╕ш╕ вс╕х джерел мають сп╕льну ун╕кальн╕сть',
    (ActionRegistryFindShortcut(Registry, Ord('r'),
      ActionModCtrl or ActionModAlt) = 1) and
    (ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 4));
  Check('контексти лишаються незалежними в╕д походження',
    (ActionRegistryContextCount(Registry, acWindow) = 5) and
    (ActionRegistryContextCount(Registry, acIcon) = 1));

  Check('походження д╕╖ ядра чита╓ться',
    ActionRegistrySourceAt(Registry, 0, FoundSource) and
    ActionSourceEqual(FoundSource, KernelSource));
  Check('походження д╕╖ драйвера чита╓ться',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, DeviceSource));
  Check('походження д╕╖ служби чита╓ться',
    ActionRegistrySourceAt(Registry, 3, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('походження д╕╖ програми чита╓ться',
    ActionRegistrySourceAt(Registry, 4, FoundSource) and
    ActionSourceEqual(FoundSource, AppSource));
  Check('запит поза межами ре╓стру не поверта╓ джерело',
    not ActionRegistrySourceAt(Registry, Registry.Count, FoundSource));

  ConflictingAction := BuildAction('device.gp107.display.reset',
    'Конфл╕ктний повтор', 'other', 10, 0, 0, False, [acWindow]);
  Check('те саме джерело не може повторно зайняти власний ID',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      ConflictingAction, Error));
  Check('повтор власного ID не зм╕ню╓ сп╕льний ре╓стр',
    Registry.Count = 5);
  ConflictingAction := BuildAction('device.gp107.display.other',
    '╤нша д╕я з т╕╓ю самою клав╕шею', 'display', 30,
    Ord('r'), ActionModCtrl or ActionModAlt, True, [acWindow]);
  Check('сп╕льний ре╓стр в╕дхиля╓ однакове скорочення з ╕ншого джерела',
    not ActionRegistryRegisterFromSource(Registry, ServiceSource,
      ConflictingAction, Error) and (Registry.Count = 5));

  Check('не-власник не може зм╕нити д╕ю драйвера',
    not ActionRegistrySetStateFromSource(Registry, ServiceSource,
      'device.gp107.display.reset', aaDisabled, 'чужа д╕я', False, Error));
  Check('старий setter не обходить власн╕сть',
    not ActionRegistrySetState(Registry, 'device.gp107.display.reset',
      aaDisabled, 'обх╕д власника', False, Error));
  Check('в╕дмова не зм╕нила доступн╕сть',
    Registry.Items[1].Availability = aaEnabled);

  Check('власник вимика╓ власну д╕ю з поясненням',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaDisabled,
      'дисплей не в╕дпов╕да╓', True, Error));
  Check('вимкнена д╕я лиша╓ться видимою в контекст╕',
    ActionRegistryContextCount(Registry, acIcon) = 1);
  Check('вимкнена д╕я не може виконуватися',
    not ActionCanRunInContext(Registry.Items[1], acIcon));
  Search := ActionSearch(Registry, 'device.gp107.display.reset');
  Check('сп╕льний пошук знаходить вимкнену д╕ю драйвера',
    (Search.Count = 1) and (Search.Hits[0].Index = 1) and
    (Registry.Items[Search.Hits[0].Index].Availability = aaDisabled));
  Check('власник може знову вв╕мкнути власну д╕ю',
    ActionRegistrySetStateFromSource(Registry, DeviceSource,
      'device.gp107.display.reset', aaEnabled, '', False, Error));
  Check('повторне вв╕мкнення в╕дновлю╓ виконуван╕сть',
    ActionCanRunInContext(Registry.Items[1], acWindow));

  LegacyAction := BuildAction('legacy.compat', 'Перех╕дна д╕я',
    'legacy', 10, 0, 0, False, [acWindow]);
  LegacyAction.Source := DeviceSource;
  Check('перех╕дна ре╓страц╕я очищу╓ чужий Source з вх╕дного запису',
    ActionRegistryRegister(Registry, LegacyAction, Error));
  Check('перех╕дна д╕я явно лиша╓ться без власника',
    not ActionRegistrySourceAt(Registry, Registry.Count - 1, FoundSource));
  Check('старий setter збер╕га╓ сум╕сн╕сть для unowned-д╕й',
    ActionRegistrySetState(Registry, 'legacy.compat', aaDisabled,
      'старий адаптер', False, Error));

  Check('╕дентичний текстовий ID ╕ншого типу джерела дозволений',
    ActionSourceCreate(askApplication, 'network', SameIdOtherKind, Error));
  ConflictingAction := BuildAction('service.network.connect',
    'Команда програми з таким самим ID', 'network', 15, 0, 0, False,
    [acWindow]);
  Check('р╕зн╕ власники можуть мати однаковий текстовий ID',
    ActionRegistryRegisterFromSource(Registry, SameIdOtherKind,
      ConflictingAction, Error) and (Registry.Count = 7));
  Check('пошук за джерелом розр╕зня╓ однаков╕ ID',
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') >= 0) and
    (ActionRegistryFindIdFromSource(Registry, KernelSource,
      'service.network.connect') = -1));
  Check('власник зм╕ню╓ лише свою д╕ю з повторним ID',
    ActionRegistrySetStateFromSource(Registry, SameIdOtherKind,
      'service.network.connect', aaDisabled, 'програма зайнята',
      False, Error) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      SameIdOtherKind, 'service.network.connect')].Availability = aaDisabled) and
    (Registry.Items[ActionRegistryFindIdFromSource(Registry,
      ServiceSource, 'service.network.connect')].Availability = aaEnabled));
  Check('в╕д''╓днання ╕ншого власника прибира╓ лише його повторний ID',
    ActionRegistryRemoveSource(Registry, SameIdOtherKind, Removed, Error) and
    (Removed = 1) and
    (ActionRegistryFindIdFromSource(Registry, SameIdOtherKind,
      'service.network.connect') = -1) and
    (ActionRegistryFindIdFromSource(Registry, ServiceSource,
      'service.network.connect') >= 0));

  Check('в╕д''╓днання драйвера атомарно вилуча╓ обидв╕ його д╕╖',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 2));
  Check('п╕сля в╕д''╓днання д╕╖ драйвера зникають',
    (ActionRegistryFindId(Registry, 'device.gp107.display.reset') = -1) and
    (ActionRegistryFindId(Registry, 'device.gp107.display.mode') = -1));
  Check('д╕╖ ядра, служби, програми та unowned лишаються',
    (Registry.Count = 4) and
    (ActionRegistryFindId(Registry, 'kernel.input.keyboard') >= 0) and
    (ActionRegistryFindId(Registry, 'service.network.connect') >= 0) and
    (ActionRegistryFindId(Registry, 'app.editor.build') >= 0) and
    (ActionRegistryFindId(Registry, 'legacy.compat') >= 0));
  Check('компактац╕я збер╕га╓ джерела решти д╕й',
    ActionRegistrySourceAt(Registry, 1, FoundSource) and
    ActionSourceEqual(FoundSource, ServiceSource));
  Check('повторне в╕д''╓днання ╓ безпечним ╕ н╕чого не вилуча╓',
    ActionRegistryRemoveSource(Registry, DeviceSource, Removed, Error) and
    (Removed = 0));
  Check('невизначене джерело не може вилучати д╕╖',
    not ActionRegistryRemoveSource(Registry, InvalidSource, Removed, Error));

  Action := BuildAction('device.gp107.display.reset', 'Скинути дисплей',
    'display', 10, 0, 0, False, [acWindow]);
  Check('п╕сля в╕д''╓днання джерело може заре╓струватися знову',
    ActionRegistryRegisterFromSource(Registry, DeviceSource, Action, Error));
  Check('повторна ре╓страц╕я в╕дновлю╓ власн╕сть',
    ActionRegistrySourceAt(Registry,
      ActionRegistryFindId(Registry, 'device.gp107.display.reset'),
      FoundSource) and ActionSourceEqual(FoundSource, DeviceSource));

  Check('неправильна д╕я в╕д джерела в╕дхиля╓ться атомарно',
    not ActionRegistryRegisterFromSource(Registry, DeviceSource,
      BuildAction('Bad.ID', 'Погано', 'display', 30, 0, 0, False,
        [acWindow]), Error));
  Check('неправильна д╕я не зб╕льшу╓ л╕чильник',
    Registry.Count = 5);

  WriteLn('vy_actions_source selftest: ', Checks, ' перев╕рок, ',
    Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-SOURCE-SELFTEST-PASS');
  Halt(Failures);
end.