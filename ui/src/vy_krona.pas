{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Крона" - спільний стан інтерфейсних можливостей системи.

  Один екземпляр об'єднує реєстр дій і реєстр їхніх виконавців, щоб джерело,
  опис дії та шлях виконання не передавалися між підсистемами окремими
  неузгодженими структурами. Програми, ядро, драйвери й служби під'єднуються
  до одного екземпляра через однаковий контракт.

  Крона - статичний об'єкт без динамічної пам'яті. Її внутрішні реєстри
  закриті; читання дії повертає копію, а виконання проходить через
  спільний fail-closed диспетчер. Модуль не залежить від графіки,
  віконного менеджера, ОС чи SysUtils.
}
unit vy_krona;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions,
  vy_action_dispatch;

type
  { Крона - запис, а не object: у Кісточці object немає, а поведінка та сама.
    Внутрішні реєстри читає лише цей модуль; виклики йдуть через Krona*. }
  TKrona = record
    FActions: TActionRegistry;
    FExecutors: TActionExecutorRegistry;
  end;

{ Починає життєвий цикл джерела до появи першої дії.
  Потрібно для AppDefine/AppAdopt, які оголошують дії поступово. }
procedure KronaInit(var K: TKrona);

function KronaRegisterSource(
  var K: TKrona;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;

{ Додає одну дію вже під'єднаного джерела до спільного реєстру. }
function KronaRegisterAction(
  var K: TKrona;
  const Source: TActionSource;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;

{ Атомарно під'єднує джерело з готовим пакетом дій. }
function KronaConnectSource(
  var K: TKrona;
  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;

{ Вилучає всі дії джерела та його виконавця однією операцією. }
function KronaDisconnectSource(
  var K: TKrona;
  const Source: TActionSource;
  var ActionsRemoved: LongInt;
  var ExecutorRemoved: Boolean;
  var Error: TActionError
): Boolean;

{ Власник може змінювати доступність лише власних дій. }
function KronaSetActionState(
  var K: TKrona;
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;

{ Усі способи взаємодії викликають цей самий диспетчер. }
function KronaDispatch(
  var K: TKrona;
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  var ActionIndex: LongInt
): TActionDispatchResult;

{ Безпечне читання: кількість і копія опису, без mutable-покажчика. }
function KronaActionCount(var K: TKrona): LongInt;
function KronaReadAction(var K: TKrona; Index: LongInt; var Action: TActionSpec): Boolean;
function KronaFindAction(var K: TKrona; const Identifier: string): LongInt;

{ Проєкція містить лише копії дій заданого джерела у його локальному порядку.
  Її можна передавати до пошуку/побудови меню, але зміна копії не змінює Крону. }
function KronaSourceActionCount(var K: TKrona; const Source: TActionSource): LongInt;
function KronaReadSourceAction(
  var K: TKrona;
  const Source: TActionSource;
  SourceIndex: LongInt;
  var Action: TActionSpec;
  var RegistryIndex: LongInt
): Boolean;
function KronaCopySourceActions(
  var K: TKrona;
  const Source: TActionSource;
  var Snapshot: TActionRegistry
): Boolean;

implementation

procedure KronaInit(var K: TKrona);
begin
  ActionRegistryInit(K.FActions);
  ActionExecutorRegistryInit(K.FExecutors);
end;

function KronaRegisterSource(
  var K: TKrona;

  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  KronaRegisterSource := ActionExecutorRegister(K.FExecutors, Source, OwnerContext,
    Execute, Error);
end;

function KronaRegisterAction(
  var K: TKrona;

  const Source: TActionSource;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if not ActionExecutorHasSource(K.FExecutors, Source) then
  begin
    Error := 'джерело не має зареєстрованого виконавця';
    Exit(False);
  end;
  KronaRegisterAction := ActionRegistryRegisterFromSource(K.FActions, Source, Action, Error);
end;

function KronaConnectSource(
  var K: TKrona;

  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  KronaConnectSource := ActionSourceConnect(K.FActions, K.FExecutors, Source,
    Specs, OwnerContext, Execute, Error);
end;

function KronaDisconnectSource(
  var K: TKrona;

  const Source: TActionSource;
  var ActionsRemoved: LongInt;
  var ExecutorRemoved: Boolean;
  var Error: TActionError
): Boolean;
begin
  KronaDisconnectSource := ActionSourceDisconnect(K.FActions, K.FExecutors,
    Source, ActionsRemoved, ExecutorRemoved, Error);
end;

function KronaSetActionState(
  var K: TKrona;

  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;
begin
  KronaSetActionState := ActionRegistrySetStateFromSource(K.FActions, Source,
    Identifier, Availability, DisabledReason, Checked, Error);
end;

function KronaDispatch(
  var K: TKrona;

  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  var ActionIndex: LongInt
): TActionDispatchResult;
begin
  KronaDispatch := ActionDispatch(K.FActions, K.FExecutors, Source,
    Identifier, Context, ActionIndex);
end;

function KronaActionCount(var K: TKrona): LongInt;
begin
  KronaActionCount := -1;
  if (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) then
    Exit;
  KronaActionCount := K.FActions.Count;
end;

function KronaReadAction(
  var K: TKrona;
  Index: LongInt; var Action: TActionSpec): Boolean;
begin
  Action := Default(TActionSpec);
  KronaReadAction := False;
  if (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) or
     (Index < 0) or (Index >= K.FActions.Count) then
    Exit;
  Action := K.FActions.Items[Index];
  KronaReadAction := True;
end;

function KronaFindAction(
  var K: TKrona;
  const Identifier: string): LongInt;
begin
  KronaFindAction := -1;
  if (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) then
    Exit;
  KronaFindAction := ActionRegistryFindId(K.FActions, Identifier);
end;

function KronaSourceActionCount(
  var K: TKrona;
  const Source: TActionSource): LongInt;
var
  I, N: LongInt;
begin
  N := -1;
  if not ActionSourceValid(Source) or
     (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) then
  begin
    KronaSourceActionCount := N;
    Exit;
  end;
  N := 0;
  for I := 0 to K.FActions.Count - 1 do
    if ActionSourceEqual(K.FActions.Items[I].Source, Source) then
      Inc(N);
  KronaSourceActionCount := N;
end;

function KronaReadSourceAction(
  var K: TKrona;

  const Source: TActionSource;
  SourceIndex: LongInt;
  var Action: TActionSpec;
  var RegistryIndex: LongInt
): Boolean;
var
  I, Seen: LongInt;
begin
  Action := Default(TActionSpec);
  RegistryIndex := -1;
  KronaReadSourceAction := False;
  if not ActionSourceValid(Source) or (SourceIndex < 0) or
     (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) then
    Exit;
  Seen := 0;
  for I := 0 to K.FActions.Count - 1 do
    if ActionSourceEqual(K.FActions.Items[I].Source, Source) then
    begin
      if Seen = SourceIndex then
      begin
        Action := K.FActions.Items[I];
        RegistryIndex := I;
        Exit(True);
      end;
      Inc(Seen);
    end;
end;

function KronaCopySourceActions(
  var K: TKrona;

  const Source: TActionSource;
  var Snapshot: TActionRegistry
): Boolean;
var
  I: LongInt;
begin
  ActionRegistryInit(Snapshot);
  KronaCopySourceActions := False;
  if not ActionSourceValid(Source) or
     (K.FActions.Count < 0) or (K.FActions.Count > ActionMax) then
    Exit;
  for I := 0 to K.FActions.Count - 1 do
    if ActionSourceEqual(K.FActions.Items[I].Source, Source) then
    begin
      if Snapshot.Count >= ActionMax then
        Exit(False);
      Snapshot.Items[Snapshot.Count] := K.FActions.Items[I];
      Inc(Snapshot.Count);
    end;
  KronaCopySourceActions := True;
end;

end.