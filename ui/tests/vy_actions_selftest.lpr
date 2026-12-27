{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест чистої моделі дій. Збирається і в режимі -dWSM_KERNEL. }
{ Тримає fail-closed перевірки доступності: невідомий ordinal стану
  відхиляється і під час реєстрації, і під час зміни стану, а диспетчер
  не кличе обробник дії, доступність якої не aaEnabled. }
program vy_actions_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  LongId: string;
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

function ExecuteDispatch(OwnerContext, Index: LongInt): Boolean;
begin
  Inc(Calls);
  ExecuteDispatch := True;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;
  Calls := 0;
  ActionRegistryInit(Registry);
  Check(Registry.Count = 0, 'реєстр починається порожнім');
  Index := Ord(askService) + 1;
  AppSource.Kind := TActionSourceKind(Index);
  AppSource.Identifier := 'editor';
  Check(not ActionSourceValid(AppSource),
    'невідомий ordinal типу джерела відхиляється');
  Check(ActionRegistryFindId(Registry, 'editor.build') = -1,
    'пошук у порожньому реєстрі повертає -1');

  ActionA := BuildAction('editor.build', 'Зібрати', 'editor', 10,
    Ord('b'), ActionModCtrl, True, [acWindow, acSelection]);
  Check(ActionRegistryRegister(Registry, ActionA, Error),
    'дія з клавішею, групою й контекстами реєструється');
  Check(Error = '', 'успішна реєстрація не повертає помилки');
  Check(Registry.Count = 1, 'реєстр збільшився на одну дію');
  Check(ActionRegistryFindId(Registry, 'editor.build') = 0,
    'дія знаходиться за стабільним ідентифікатором');
  LongId := 'editor.build';
  while Length(LongId) <= ActionIdentifierMax do
    LongId := LongId + 'x';
  Check(ActionRegistryFindId(Registry, LongId) = -1,
    'ідентифікатор із довгим суфіксом не збігається з коротшим');
  Check(not ActionRegistrySetState(Registry, LongId, aaDisabled,
    'невідомий ідентифікатор', False, Error) and
    (Registry.Items[0].Availability = aaEnabled),
    'довгий ідентифікатор не може змінити коротшу дію');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'), ActionModCtrl) = 0,
    'дія знаходиться за парою клавіші й модифікаторів');

  ActionB := BuildAction('editor.run', 'Запустити', 'editor', 20,
    Ord('b'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'повторна клавіша відхиляється');
  Check(Error <> '', 'відмова через клавішу пояснена');
  Check(Registry.Count = 1, 'після конфлікту клавіші реєстр не змінився');

  ActionB.Shortcut.Modifiers := ActionModCtrl or ActionModShift;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'та сама клавіша з іншою комбінацією модифікаторів дозволена');
  Check(ActionRegistryFindShortcut(Registry, Ord('b'),
    ActionModCtrl or ActionModShift) = 1,
    'пошук розрізняє різні комбінації модифікаторів');

  ActionB := BuildAction('editor.build', 'Зібрати ще раз', 'editor', 30,
    Ord('r'), ActionModCtrl, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'повторний ідентифікатор відхиляється навіть з іншою клавішею');
  Check(UnicodeString(Error) =
    'повторний ідентифікатор дії у джерелі: editor.build',
    'помилка повторного ID зберігає ідентифікатор');
  Check(Registry.Count = 2, 'відмова через повторний ID атомарна');

  ActionB := BuildAction('editor.unknown-modifier', 'Невідомий модифікатор', 'editor', 35,
    Ord('z'), ActionModCtrl or 16, True, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'невідомий біт модифікатора відхиляється');
  Check(Registry.Count = 2, 'відмова через невідомий модифікатор атомарна');
  Check(ActionRegistryFindShortcut(Registry, Ord('z'), ActionModCtrl or 16) = -1,
    'пошук не повертає сполучення з невідомим модифікатором');

  ActionB := BuildAction('editor.stop', 'Зупинити', 'editor', 40,
    0, 0, False, [acWindow, acSelection]);
  ActionB.Checked := True;
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'дія без клавіші дозволена');
  Check(ActionRegistryFindShortcut(Registry, Ord('x'), ActionModCtrl) = -1,
    'дія без клавіші не займає shortcut');

  ActionB := BuildAction('Editor.invalid', 'Некоректний ID', 'editor', 50,
    0, 0, False, [acWindow]);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'ідентифікатор з великою літерою відхиляється');

  ActionB := BuildAction('editor.empty-context', 'Без контексту', 'editor', 50,
    0, 0, False, []);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'дія без контексту відхиляється');

  ActionB := BuildAction('editor.disabled', 'Недоступна', 'editor', 60,
    0, 0, False, [acDesk]);
  ActionB.Availability := aaDisabled;
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'вимкнена дія без причини відхиляється');
  ActionB.DisabledReason := 'потрібен вибраний об''єкт';
  Check(ActionRegistryRegister(Registry, ActionB, Error),
    'вимкнена дія з поясненням реєструється');
  Check(not ActionCanRunInContext(ActionB, acDesk),
    'вимкнену дію не можна виконати');

  { Невідомий ordinal TActionAvailability не має потрапити в реєстр:
    ActionFieldsValid мусить відхилити такий запис цілком. }
  Index := Ord(aaDisabled) + 1;
  ActionB := BuildAction('editor.invalid-availability', 'Невідомий стан',
    'editor', 65, 0, 0, False, [acDesk]);
  ActionB.Availability := TActionAvailability(Index);
  Check(not ActionRegistryRegister(Registry, ActionB, Error),
    'невідомий ordinal стану дії відхиляється');
  Check(UnicodeString(Error) = 'невідомий стан дії',
    'відмова реєстрації пояснює невідомий ordinal');
  Check(Registry.Count = 4,
    'невідомий ordinal стану не змінює реєстр');

  Check(ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    'компілятор недоступний', True, Error),
    'стан дії можна вимкнути з поясненням і позначкою');
  Index := ActionRegistryFindId(Registry, 'editor.build');
  Check((Index = 0) and
    (Registry.Items[Index].Availability = aaDisabled) and
    (UnicodeString(Registry.Items[Index].DisabledReason) =
      'компілятор недоступний') and
    Registry.Items[Index].Checked,
    'оновлення стану не губить пояснення або checked');
  Check(not ActionRegistrySetState(Registry, 'editor.build', aaDisabled,
    '', False, Error),
    'вимкнення без причини не приймається');
  Check(not ActionCanRunInContext(Registry.Items[0], acWindow),
    'вимкнена дія лишається видимою, але не виконується');
  Check(ActionRegistrySetState(Registry, 'editor.build', aaEnabled,
    '', False, Error),
    'дію можна знову увімкнути');
  Check(ActionCanRunInContext(Registry.Items[0], acWindow),
    'увімкнена дія доступна у своєму контексті');

  { Відмова на рівні SetState теж атомарна: стан дії лишається тим,
    що був до виклику, а не частково переписаним. }
  Index := Ord(aaDisabled) + 1;
  Check(not ActionRegistrySetState(Registry, 'editor.build',
    TActionAvailability(Index), '', True, Error),
    'невідомий ordinal нового стану відхиляється');
  Check(UnicodeString(Error) = 'невідомий стан дії',
    'відмова зміни стану пояснює невідомий ordinal');
  Check((Registry.Items[0].Availability = aaEnabled) and
    (Registry.Items[0].DisabledReason = '') and
    (not Registry.Items[0].Checked),
    'відмова від неправильного ordinal атомарна');

  { Третій рівень fail-closed: диспетчер перевіряє доступність перед
    викликом обробника. Окремий реєстр не чіпає основного. }
  ActionRegistryInit(DispatchActions);
  ActionExecutorRegistryInit(DispatchExecutors);
  Check(ActionSourceCreate(askApplication, 'editor', AppSource, Error),
    'джерело для перевірки диспетчера створюється');
  DispatchSpecs[0] := BuildAction('editor.build', 'Зібрати', 'editor', 10,
    0, 0, False, [acWindow]);
  Check(ActionSourceConnect(DispatchActions, DispatchExecutors, AppSource,
    DispatchSpecs, 1, @ExecuteDispatch, Error),
    'джерело з виконавцем під''єднується до окремого реєстру');
  Calls := 0;
  DispatchResult := ActionDispatch(DispatchActions, DispatchExecutors,
    AppSource, 'editor.build', acWindow, ActionIndex);
  Check((DispatchResult = adrExecuted) and (Calls = 1),
    'доступна дія доходить до обробника диспетчера');
  Check(ActionRegistrySetStateFromSource(DispatchActions, AppSource,
    'editor.build', aaDisabled, 'компілятор недоступний', False, Error),
    'вимкнення власної дії джерела приймається');
  Calls := 0;
  DispatchResult := ActionDispatch(DispatchActions, DispatchExecutors,
    AppSource, 'editor.build', acWindow, ActionIndex);
  Check(DispatchResult = adrDisabled,
    'диспетчер відхиляє дію, доступність якої не aaEnabled');
  Check(Calls = 0,
    'обробник вимкненої дії не викликається');
  Check(not ActionCanRunInContext(Registry.Items[0], acDesk),
    'увімкнена дія не виходить за межі свого контексту');

  Check(ActionRegistryContextCount(Registry, acWindow) = 3,
    'контекстне перерахування включає й вимкнені дії');
  Check(ActionRegistryContextAt(Registry, acWindow, 0, Index) and (Index = 0),
    'контекст повертає індекс першої дії');
  Check(not ActionRegistryContextAt(Registry, acDesk, 1, Index),
    'вихід за межі переліку контексту відхиляється');
  Check(ActionRegistryContextCount(Registry, acIcon) = 0,
    'контекст без дій має нульову кількість');

  ActionA := Registry.Items[0];
  ActionB := Registry.Items[1];
  Check(ActionCompareOrder(ActionA, ActionB) < 0,
    'сортування визначається порядком у групі');

  WriteLn('vy_actions selftest: ', Failures, ' помилок');
  if Failures = 0 then
    WriteLn('ACTION-MODEL-SELFTEST-PASS');
  Halt(Failures);
end.
