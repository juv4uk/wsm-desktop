{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  «Крона» — спільний стан інтерфейсних можливостей системи.

  Один екземпляр об'єднує реєстр дій і реєстр їхніх виконавців, щоб джерело,
  опис дії та шлях виконання не передавалися між підсистемами окремими
  неузгодженими структурами. Програми, ядро, драйвери й служби під'єднуються
  до одного екземпляра через однаковий контракт.

  Крона — статичний об'єкт без динамічної пам'яті. Її внутрішні реєстри
  закриті; читання дії повертає копію, а виконання проходить через
  спільний fail-closed диспетчер. Модуль не залежить від графіки,
  віконного менеджера, ОС чи SysUtils.
}
unit vy_krona;

{$mode objfpc}{$H+}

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

    { Атомарно під'єднує джерело, його дії та єдиного виконавця. }
    function ConnectSource(
      const Source: TActionSource;
      const Specs: array of TActionSpec;
      OwnerContext: LongInt;
      Execute: TActionExecutorProc;
      out Error: TActionError
    ): Boolean;

    { Вилучає всі дії джерела та його виконавця однією операцією. }
    function DisconnectSource(
      const Source: TActionSource;
      out ActionsRemoved: LongInt;
      out ExecutorRemoved: Boolean;
      out Error: TActionError
    ): Boolean;

    { Власник може змінювати доступність лише власних дій. }
    function SetActionState(
      const Source: TActionSource;
      const Identifier: string;
      Availability: TActionAvailability;
      const DisabledReason: string;
      Checked: Boolean;
      out Error: TActionError
    ): Boolean;

    { Усі способи взаємодії викликають цей самий диспетчер. }
    function Dispatch(
      const Source: TActionSource;
      const Identifier: string;
      Context: TActionContext;
      out ActionIndex: LongInt
    ): TActionDispatchResult;

    { Безпечне читання: кількість і копія опису, без mutable-покажчика. }
    function ActionCount: LongInt;
    function ReadAction(Index: LongInt; out Action: TActionSpec): Boolean;
    function FindAction(const Identifier: string): LongInt;
  end;

implementation

procedure TKrona.Init;
begin
  ActionRegistryInit(FActions);
  ActionExecutorRegistryInit(FExecutors);
end;

function TKrona.ConnectSource(
  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;
begin
  Result := ActionSourceConnect(FActions, FExecutors, Source,
    Specs, OwnerContext, Execute, Error);
end;

function TKrona.DisconnectSource(
  const Source: TActionSource;
  out ActionsRemoved: LongInt;
  out ExecutorRemoved: Boolean;
  out Error: TActionError
): Boolean;
begin
  Result := ActionSourceDisconnect(FActions, FExecutors,
    Source, ActionsRemoved, ExecutorRemoved, Error);
end;

function TKrona.SetActionState(
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;
begin
  Result := ActionRegistrySetStateFromSource(FActions, Source,
    Identifier, Availability, DisabledReason, Checked, Error);
end;

function TKrona.Dispatch(
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  out ActionIndex: LongInt
): TActionDispatchResult;
begin
  Result := ActionDispatch(FActions, FExecutors, Source,
    Identifier, Context, ActionIndex);
end;

function TKrona.ActionCount: LongInt;
begin
  Result := -1;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  Result := FActions.Count;
end;

function TKrona.ReadAction(Index: LongInt; out Action: TActionSpec): Boolean;
begin
  Action := Default(TActionSpec);
  Result := False;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) or
     (Index < 0) or (Index >= FActions.Count) then
    Exit;
  Action := FActions.Items[Index];
  Result := True;
end;

function TKrona.FindAction(const Identifier: string): LongInt;
begin
  Result := -1;
  if (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  Result := ActionRegistryFindId(FActions, Identifier);
end;

end.