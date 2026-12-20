{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест чисто╖ модел╕ д╕й. Збира╓ться ╕ в режим╕ -dWSM_KERNEL. }
{ Трима╓ fail-closed перев╕рки доступност╕: нев╕домий ordinal стану
  в╕дхиля╓ться ╕ п╕д час ре╓страц╕╖, ╕ п╕д час зм╕ни стану, а диспетчер
  не кличе обробник д╕╖, доступн╕сть яко╖ не aaEnabled. }
program vy_actions_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  vy_actions, vy_action_dispatch;

var
  Failures: LongInt;
  Registry: TActionRegistry;
  ActionA, ActionB: TActionSpec;
  DispatchActions: TActionRegistry;
  DispatchExecutors: TActionExecutorRegistry;
  DispatchSpecs: array[0..0] of TActionSpec;
  AppSource: TActionSource;
  Error: TActionError;
  Index, Calls, ActionIndex: LongInt;
  DispatchResult: TActionDispatchResult;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end
  else
    WriteLn('PASS: ', Name);
end;

function BuildAction(
  const Identifier, Caption, Group: string;
  Order, Key, Modifiers: LongInt;
  HasShortcut: Boolean;
  Contexts: TActionContexts
): TActionSpec;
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

function ExecuteDispatch(OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  Result := True;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  Calls := 0;
  ActionRegistryInit(Registry);
  Check(Registry.Count = 0, 'ре╓стр почина╓ться порожн╕м');
  Check(ActionRegistryFindId(Registry, 'editor.build') = -1,
    'пошук у порожньому ре╓стр╕ поверта╓ -1');

  ActionA := BuildAction('editor.build', 'З╕брати', 'editor', 10,
    Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check(ActionRegistryRegister(Registry, ActionA, Error),
    'д╕я з клав╕шею, групою й контекстами ре╓стру╓ться');
  Check(Error = '', 'усп╕шна ре╓страц╕я не поверта╓ помилки');
  Check(Registry.Count = 1, 'ре╓стр зб╕льшився на одну д╕ю');
  Check(ActionRegistryFindId(Registry, 'editor.build') = 0,
    'д╕я знаходиться за стаб╕льним ╕дентиф╕катором');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 0,
    'д╕я знаходиться за парою клав╕ш╕ й модиф╕катор╕в');

  ActionB := BuildAction('editor.run', 'Запустити', 'editor', 20,
    Ord('b'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'повторна клав╕ша в╕дхиля╓ться');
  Check(Error <> '', 'в╕дмова через клав╕шу пояснена');
  Check(Registry.Count = 1, 'п╕сля конфл╕кту клав╕ш╕ ре╓стр не зм╕нився');

  ActionB.Shortcut.Modifiers := ActionModCtrl or ActionModShift;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'та сама клав╕ша з ╕ншою комб╕нац╕╓ю модиф╕катор╕в дозволена');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'),
    ActionModCtrl or ActionModShift) = 1,
    'пошук розр╕зня╓ р╕зн╕ комб╕нац╕╖ модиф╕катор╕в');

  ActionB := BuildAction('editor.build', 'З╕брати ще раз', 'editor', 30,
    Ord('r'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'повторний ╕дентиф╕катор в╕дхиля╓ться нав╕ть з ╕ншою клав╕шею');
  Check(Registry.Count = 2, 'в╕дмова через повторний ID атомарна');

  ActionB := BuildAction('editor.unknown-modifier', 'Нев╕домий модиф╕катор', 'editor', 35,
    Ord('z'), ActionModCtrl or 16, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'нев╕домий б╕т модиф╕катора в╕дхиля╓ться');
  Check(Registry.Count = 2, 'в╕дмова через нев╕домий модиф╕катор атомарна');
  Check(ActionRegistryFindShortcut(Registry, Ord('z'), ActionModCtrl or 16) = -1,
    'пошук не поверта╓ сполучення з нев╕домим модиф╕катором');

  ActionB := BuildAction('editor.stop', 'Зупинити', 'editor', 40,
    0, 0, False, [acWindow, acSelection]);
  ActionB.Checked := True;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'д╕я без клав╕ш╕ дозволена');
  Check(ActionRegistryFindShortcut(Registry, Ord('x'), ActionModCtrl) = -1,
    'д╕я без клав╕ш╕ не займа╓ shortcut');

  ActionB := BuildAction('Editor.invalid', 'Некоректний ID', 'editor', 50,
    0, 0, False, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    '╕дентиф╕катор з великою л╕терою в╕дхиля╓ться');

  ActionB := BuildAction('editor.empty-context', 'Без контексту', 'editor', 50,
    0, 0, False, []);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'д╕я без контексту в╕дхиля╓ться');

  ActionB := BuildAction('editor.disabled', 'Недоступна', 'editor', 60,
    0, 0, False, [acDesk]);
  ActionB.Availability := aaDisabled;
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'вимкнена д╕я без причини в╕дхиля╓ться');
  ActionB.DisabledReason := 'потр╕бен вибраний об''╓кт';
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'вимкнена д╕я з поясненням ре╓стру╓ться');
  Check(not ActionCanRunInContext(ActionB, acDesk),
    'вимкнену д╕ю не можна виконати');

  { Нев╕домий ordinal TActionAvailability не ма╓ потрапити в ре╓стр:
    ActionFieldsValid мусить в╕дхилити такий запис ц╕лком. }
  Index := Ord(aaDisabled) + 1;
  ActionB := BuildAction('editor.invalid-availability', 'Нев╕домий стан',
    'editor', 65, 0, 0, False, [acDesk]);
  ActionB.Availability := TActionAvailability(Index);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'нев╕домий ordinal стану д╕╖ в╕дхиля╓ться');
  Check(Error = 'нев╕домий стан д╕╖',
    'в╕дмова ре╓страц╕╖ поясню╓ нев╕домий ordinal');
  Check(Registry.Count = 4,
    'нев╕домий ordinal стану не зм╕ню╓ ре╓стр');

  Check(ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    'комп╕лятор недоступний', True, Error),
    'стан д╕╖ можна вимкнути з поясненням ╕ позначкою');
  Index := ActionRegistryFindId(Registry, 'editor.build');
  Check((Index = 0) and
    (Registry.Items[Index].Availability = aaDisabled) and
    (Registry.Items[Index].DisabledReason = 'комп╕лятор недоступний') and
    Registry.Items[Index].Checked,
    'оновлення стану не губить пояснення або checked');
  Check(not ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    '', False, Error),
    'вимкнення без причини не прийма╓ться');
  Check(not ActionCanRunInContext(Registry.Items[0], acWindow),
    'вимкнена д╕я лиша╓ться видимою, але не викону╓ться');
  Check(ActionRegistrySetState(Registry, 'editor.build', aaEnabled,
    '', False, Error),
    'д╕ю можна знову ув╕мкнути');
  Check(ActionCanRunInContext(Registry.Items[0], acWindow),
    'ув╕мкнена д╕я доступна у сво╓му контекст╕');

  { В╕дмова на р╕вн╕ SetState теж атомарна: стан д╕╖ лиша╓ться тим,
    що був до виклику, а не частково переписаним. }
  Index := Ord(aaDisabled) + 1;
  Check(not ActionRegistrySetState(Registry, 'editor.build',
    TActionAvailability(Index), '', True, Error),
    'нев╕домий ordinal нового стану в╕дхиля╓ться');
  Check(Error = 'нев╕домий стан д╕╖',
    'в╕дмова зм╕ни стану поясню╓ нев╕домий ordinal');
  Check((Registry.Items[0].Availability = aaEnabled) and
    (Registry.Items[0].DisabledReason = '') and
    (not Registry.Items[0].Checked),
    'в╕дмова в╕д неправильного ordinal атомарна');

  { Трет╕й р╕вень fail-closed: диспетчер перев╕ря╓ доступн╕сть перед
    викликом обробника. Окремий ре╓стр не ч╕па╓ основного. }
  ActionRegistryInit(DispatchActions);
  ActionExecutorRegistryInit(DispatchExecutors);
  Check(ActionSourceCreate(askApplication, 'editor', AppSource, Error),
    'джерело для перев╕рки диспетчера створю╓ться');
  DispatchSpecs[0] := BuildAction('editor.build', 'З╕брати', 'editor', 10,
    0, 0, False, [acWindow]);
  Check(ActionSourceConnect(DispatchActions, DispatchExecutors, AppSource,
    DispatchSpecs, 1, @ExecuteDispatch, Error),
    'джерело з виконавцем п╕д''╓дну╓ться до окремого ре╓стру');
  Calls := 0;
  DispatchResult := ActionDispatch(DispatchActions, DispatchExecutors,
    AppSource, 'editor.build', acWindow, ActionIndex);
  Check((DispatchResult = adrExecuted) and (Calls = 1),
    'доступна д╕я доходить до обробника диспетчера');
  Check(ActionRegistrySetStateFromSource(DispatchActions, AppSource,
    'editor.build', aaDisabled, 'комп╕лятор недоступний', False, Error),
    'вимкнення власно╖ д╕╖ джерела прийма╓ться');
  Calls := 0;
  DispatchResult := ActionDispatch(DispatchActions, DispatchExecutors,
    AppSource, 'editor.build', acWindow, ActionIndex);
  Check(DispatchResult = adrDisabled,
    'диспетчер в╕дхиля╓ д╕ю, доступн╕сть яко╖ не aaEnabled');
  Check(Calls = 0,
    'обробник вимкнено╖ д╕╖ не виклика╓ться');
  Check(not ActionCanRunInContext(Registry.Items[0], acDesk),
    'ув╕мкнена д╕я не виходить за меж╕ свого контексту');

  Check(ActionRegistryContextCount(Registry, acWindow) = 3,
    'контекстне перерахування включа╓ й вимкнен╕ д╕╖');
  Check(ActionRegistryContextAt(Registry, acWindow, 0, Index) and (Index = 0),
    'контекст поверта╓ ╕ндекс першо╖ д╕╖');
  Check(not ActionRegistryContextAt(Registry, acDesk, 1, Index),
    'вих╕д за меж╕ перел╕ку контексту в╕дхиля╓ться');
  Check(ActionRegistryContextCount(Registry, acIcon) = 0,
    'контекст без д╕й ма╓ нульову к╕льк╕сть');

  ActionA := Registry.Items[0];
  ActionB := Registry.Items[1];
  Check(ActionCompareOrder(ActionA, ActionB) < 0,
    'сортування визнача╓ться порядком у груп╕');

  WriteLn('vy_actions selftest: ', Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-MODEL-SELFTEST-PASS');
  Halt(Failures);
end.
