{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Крона" - сп╕льний стан ╕нтерфейсних можливостей системи.

  Один екземпляр об'╓дну╓ ре╓стр д╕й ╕ ре╓стр ╖хн╕х виконавц╕в, щоб джерело,
  опис д╕╖ та шлях виконання не передавалися м╕ж п╕дсистемами окремими
  неузгодженими структурами. Програми, ядро, драйвери й служби п╕д'╓днуються
  до одного екземпляра через однаковий контракт.

  Крона - статичний об'╓кт без динам╕чно╖ пам'ят╕. ╥╖ внутр╕шн╕ ре╓стри
  закрит╕; читання д╕╖ поверта╓ коп╕ю, а виконання проходить через
  сп╕льний fail-closed диспетчер. Модуль не залежить в╕д граф╕ки,
  в╕конного менеджера, ОС чи SysUtils.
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

    { Почина╓ житт╓вий цикл джерела до появи першо╖ д╕╖.
      Потр╕бно для AppDefine/AppAdopt, як╕ оголошують д╕╖ поступово. }
    function RegisterSource(
      const Source: TActionSource;
      OwnerContext: LongInt;
      Execute: TActionExecutorProc;
      out Error: TActionError
    ): Boolean;

    { Дода╓ одну д╕ю вже п╕д'╓днаного джерела до сп╕льного ре╓стру. }
    function RegisterAction(
      const Source: TActionSource;
      const Action: TActionSpec;
      out Error: TActionError
    ): Boolean;

    { Атомарно п╕д'╓дну╓ джерело з готовим пакетом д╕й. }
    function ConnectSource(
      const Source: TActionSource;
      const Specs: array of TActionSpec;
      OwnerContext: LongInt;
      Execute: TActionExecutorProc;
      out Error: TActionError
    ): Boolean;

    { Вилуча╓ вс╕ д╕╖ джерела та його виконавця одн╕╓ю операц╕╓ю. }
    function DisconnectSource(
      const Source: TActionSource;
      out ActionsRemoved: LongInt;
      out ExecutorRemoved: Boolean;
      out Error: TActionError
    ): Boolean;

    { Власник може зм╕нювати доступн╕сть лише власних д╕й. }
    function SetActionState(
      const Source: TActionSource;
      const Identifier: string;
      Availability: TActionAvailability;
      const DisabledReason: string;
      Checked: Boolean;
      out Error: TActionError
    ): Boolean;

    { Ус╕ способи вза╓мод╕╖ викликають цей самий диспетчер. }
    function Dispatch(
      const Source: TActionSource;
      const Identifier: string;
      Context: TActionContext;
      out ActionIndex: LongInt
    ): TActionDispatchResult;

    { Безпечне читання: к╕льк╕сть ╕ коп╕я опису, без mutable-покажчика. }
    function ActionCount: LongInt;
    function ReadAction(Index: LongInt; out Action: TActionSpec): Boolean;
    function FindAction(const Identifier: string): LongInt;

    { Про╓кц╕я м╕стить лише коп╕╖ д╕й заданого джерела у його локальному порядку.
      ╥╖ можна передавати до пошуку/побудови меню, але зм╕на коп╕╖ не зм╕ню╓ Крону. }
    function SourceActionCount(const Source: TActionSource): LongInt;
    function ReadSourceAction(
      const Source: TActionSource;
      SourceIndex: LongInt;
      out Action: TActionSpec;
      out RegistryIndex: LongInt
    ): Boolean;
    function CopySourceActions(
      const Source: TActionSource;
      out Snapshot: TActionRegistry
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
  out Error: TActionError
): Boolean;
begin
  Result := ActionExecutorRegister(FExecutors, Source, OwnerContext,
    Execute, Error);
end;

function TKrona.RegisterAction(
  const Source: TActionSource;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
begin
  Error := '';
  if not ActionExecutorHasSource(FExecutors, Source) then
  begin
    Error := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$C1#$A4' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'';
    Exit(False);
  end;
  Result := ActionRegistryRegisterFromSource(FActions, Source, Action, Error);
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

function TKrona.SourceActionCount(const Source: TActionSource): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if not ActionSourceValid(Source) or
     (FActions.Count < 0) or (FActions.Count > ActionMax) then
    Exit;
  Result := 0;
  for I := 0 to FActions.Count - 1 do
    if ActionSourceEqual(FActions.Items[I].Source, Source) then
      Inc(Result);
end;

function TKrona.ReadSourceAction(
  const Source: TActionSource;
  SourceIndex: LongInt;
  out Action: TActionSpec;
  out RegistryIndex: LongInt
): Boolean;
var
  I, Seen: LongInt;
begin
  Action := Default(TActionSpec);
  RegistryIndex := -1;
  Result := False;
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
  out Snapshot: TActionRegistry
): Boolean;
var
  I: LongInt;
begin
  ActionRegistryInit(Snapshot);
  Result := False;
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
  Result := True;
end;

end.