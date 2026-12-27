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
  TKrona = object
  private
    FActions: TActionRegistry;
    FExecutors: TActionExecutorRegistry;
  public
    procedure Init;

    { Починає життєвий цикл джерела до появи першої дії.
      Потрібно для AppDefine/AppAdopt, які оголошують дії поступово. }
    function RegisterSource(
      const Source: TActionSource;
      OwnerContext: LongInt;
      Execute: TActionExecutorProc;
      var Error: TActionError
    ): Boolean;

    { Додає одну дію вже під'єднаного джерела до спільного реєстру. }
    function RegisterAction(
      const Source: TActionSource;
      const Action: TActionSpec;
      var Error: TActionError
    ): Boolean;

    { Атомарно під'єднує джерело з готовим пакетом дій. }
    function ConnectSource(
      const Source: TActionSource;
      const Specs: array of TActionSpec;
      OwnerContext: LongInt;
      Execute: TActionExecutorProc;
      var Error: TActionError
    ): Boolean;

    { Вилучає всі дії джерела та його виконавця однією операцією. }
    function DisconnectSource(
      const Source: TActionSource;
      var ActionsRemoved: LongInt;
      var ExecutorRemoved: Boolean;
      var Error: TActionError
    ): Boolean;

    { Власник може змінювати доступність лише власних дій. }
    function SetActionState(
      const Source: TActionSource;
      const Identifier: string;
      Availability: TActionAvailability;
      const DisabledReason: string;
      Checked: Boolean;
      var Error: TActionError
    ): Boolean;

    { Усі способи взаємодії викликають цей самий диспетчер. }
    function Dispatch(
      const Source: TActionSource;
      const Identifier: string;
      Context: TActionContext;
      var ActionIndex: LongInt
    ): TActionDispatchResult;

    { Безпечне читання: кількість і копія опису, без mutable-покажчика. }
    function ActionCount: LongInt;
    function ReadAction(Index: LongInt; var Action: TActionSpec): Boolean;
    function FindAction(const Identifier: string): LongInt;

    { Проєкція містить лише копії дій заданого джерела у його локальному порядку.
      Її можна передавати до пошуку/побудови меню, але зміна копії не змінює Крону. }
    function SourceActionCount(const Source: TActionSource): LongInt;
    function ReadSourceAction(
      const Source: TActionSource;
      SourceIndex: LongInt;
      var Action: TActionSpec;
      var RegistryIndex: LongInt
    ): Boolean;
    function CopySourceActions(
      const Source: TActionSource;
      var Snapshot: TActionRegistry
    ): Boolean;
  end;

implementation

procedure TKrona.Init;
begin
  ActionRegistryInit(FActions);
  ActionExecutorRegistryInit(FExecutors);
end;

function TKrona.RegisterSource(
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  RegisterSource := ActionExecutorRegister(FExecutors, Source, OwnerContext,
    Execute, Error);
end;

function TKrona.RegisterAction(
  const Source: TActionSource;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if not ActionExecutorHasSource(FExecutors, Source) then
  begin
    Error := 'джерело не має зареєстрованого виконавця';
    Exit(False);
  end;
  RegisterAction := ActionRegistryRegisterFromSource(FActions, Source, Action, Error);
end;

function TKrona.ConnectSource(
  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  ConnectSource := ActionSourceConnect(FActions, FExecutors, Source,
    Specs, OwnerContext, Execute, Error);
end;

function TKrona.DisconnectSource(
  const Source: TActionSource;
  var ActionsRemoved: LongInt;
  var ExecutorRemoved: Boolean;
  var Error: TActionError
): Boolean;
begin
  DisconnectSource := ActionSourceDisconnect(FActions, FExecutors,
    Source, ActionsRemoved, ExecutorRemoved, Error);
end;

function TKrona.SetActionState(
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;
begin
  SetActionState := ActionRegistrySetStateFromSource(FActions, Source,
    Identifier, Availability, DisabledReason, Checked, Error);
end;

function TKrona.Dispatch(
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  var ActionIndex: LongInt
): TActionDispatchResult;
begin
  Dispatch := ActionDispatch(FActions, FExecutors, Source,
    Identifier, Context, ActionIndex);
end;

function TKrona.ActionCount: LongInt;
begin
  ActionCount := -1;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  ActionCount := FActions.Count;
end;

function TKrona.ReadAction(Index: LongInt; var Action: TActionSpec): Boolean;
begin
  Action := Default(TActionSpec);
  ReadAction := False;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) or
     (Index < 0) or (Index >= FActions.Count) then
    Exit;
  Action := FActions.Items[Index];
  ReadAction := True;
end;

function TKrona.FindAction(const Identifier: string): LongInt;
begin
  FindAction := -1;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  FindAction := ActionRegistryFindId(FActions, Identifier);
end;

function TKrona.SourceActionCount(const Source: TActionSource): LongInt;
var
  I, N: LongInt;
begin
  N := -1;
  if not ActionSourceValid(Source) or
     (FActions.Count < 0) or (FActions.Count > ActionMax) then
  begin
    SourceActionCount := N;
    Exit;
  end;
  N := 0;
  for I := 0 to FActions.Count - 1 do
    if ActionSourceEqual(FActions.Items[I].Source, Source) then
      Inc(N);
  SourceActionCount := N;
end;

function TKrona.ReadSourceAction(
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
  ReadSourceAction := False;
  if not ActionSourceValid(Source) or (SourceIndex < 0) or
     (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  Seen := 0;
  for I := 0 to FActions.Count - 1 do
    if ActionSourceEqual(FActions.Items[I].Source, Source) then
    begin
      if Seen = SourceIndex then
      begin
        Action := FActions.Items[I];
        RegistryIndex := I;
        Exit(True);
      end;
      Inc(Seen);
    end;
end;

function TKrona.CopySourceActions(
  const Source: TActionSource;
  var Snapshot: TActionRegistry
): Boolean;
var
  I: LongInt;
begin
  ActionRegistryInit(Snapshot);
  CopySourceActions := False;
  if not ActionSourceValid(Source) or
     (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  for I := 0 to FActions.Count - 1 do
    if ActionSourceEqual(FActions.Items[I].Source, Source) then
    begin
      if Snapshot.Count >= ActionMax then
        Exit(False);
      Snapshot.Items[Snapshot.Count] := FActions.Items[I];
      Inc(Snapshot.Count);
    end;
  CopySourceActions := True;
end;

end.