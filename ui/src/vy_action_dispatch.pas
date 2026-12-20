{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сп╕льна диспетчеризац╕я д╕й до виконавц╕в ╖хн╕х джерел.

  Ре╓стр д╕й залиша╓ться ╓диним джерелом опису, стану, контекст╕в ╕ клав╕ш.
  Цей модуль збер╕га╓ лише зв'язок "джерело -> виконавець"; в╕н не коп╕ю╓
  д╕╖ й не залежить в╕д в╕конного менеджера, граф╕ки, ОС чи SysUtils.

  Джерело ма╓ той самий обл╕ковий сенс, що й у vy_actions: воно не ╓
  криптограф╕чним посв╕дченням коду, який виклика╓ диспетчер.
}
unit vy_action_dispatch;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_actions;

type
  TActionExecutorProc = function(OwnerContext, ActionIndex: LongInt): Boolean;

  TActionExecutorEntry = record
    Source: TActionSource;
    OwnerContext: LongInt;
    Execute: TActionExecutorProc;
  end;

  TActionExecutorRegistry = record
    Count: LongInt;
    Items: array[0..ActionMax - 1] of TActionExecutorEntry;
  end;

  TActionDispatchResult = (
    adrExecuted,
    adrRejected,
    adrInvalidSource,
    adrInvalidRegistry,
    adrUnknownAction,
    adrWrongOwner,
    adrWrongContext,
    adrDisabled,
    adrNoExecutor
  );

procedure ActionExecutorRegistryInit(var Registry: TActionExecutorRegistry);

{ Одне джерело ре╓стру╓ один виконавець для вс╕х сво╖х д╕й. }
function ActionExecutorRegister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;

{ Атомарно ре╓стру╓ наб╕р д╕й ╕ одного виконавця джерела.
  При будь-як╕й помилц╕ обидва початков╕ ре╓стри лишаються незм╕нними. }
{ Перев╕ря╓, чи п╕д'╓днано виконавця конкретного джерела. }
function ActionExecutorHasSource(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource
): Boolean;

function ActionSourceConnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;

{ В╕д'╓днання джерела прибира╓ його виконавець. }
function ActionExecutorUnregister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  out Removed: Boolean;
  out Error: TActionError
): Boolean;

{ ╢дина операц╕я в╕д'╓днання прибира╓ ╕ д╕╖ джерела, ╕ його виконавця. }
function ActionSourceDisconnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  out ActionsRemoved: LongInt;
  out ExecutorRemoved: Boolean;
  out Error: TActionError
): Boolean;

{ ╢диний шлях доставки команди: перев╕рка джерела, контексту й доступност╕,
  п╕сля чого виклика╓ться виконавець, заре╓стрований саме цим джерелом. }
function ActionDispatch(
  const Actions: TActionRegistry;
  const Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  out ActionIndex: LongInt
): TActionDispatchResult;

implementation

procedure ActionExecutorRegistryInit(var Registry: TActionExecutorRegistry);
begin
  Registry.Count := 0;
end;

function ActionExecutorFind(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource
): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     not ActionSourceValid(Source) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if ActionSourceEqual(Registry.Items[I].Source, Source) then
      Exit(I);
end;

function ActionExecutorRegistryValidate(
  const Registry: TActionExecutorRegistry;
  out Error: TActionError
): Boolean;
var
  I, J: LongInt;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений л╕чильник виконавц╕в';
    Exit(False);
  end;
  for I := 0 to Registry.Count - 1 do
  begin
    if not ActionSourceValid(Registry.Items[I].Source) then
    begin
      Error := 'ре╓стр м╕стить некоректне джерело виконавця';
      Exit(False);
    end;
    if Registry.Items[I].OwnerContext < 0 then
    begin
      Error := 'ре╓стр м╕стить в╕д''╓мний контекст власника';
      Exit(False);
    end;
    if not Assigned(Registry.Items[I].Execute) then
    begin
      Error := 'ре╓стр м╕стить порожнього виконавця';
      Exit(False);
    end;
    for J := 0 to I - 1 do
      if ActionSourceEqual(Registry.Items[J].Source,
        Registry.Items[I].Source) then
      begin
        Error := 'ре╓стр м╕стить повторне джерело виконавця';
        Exit(False);
      end;
  end;
  Result := True;
end;

function ActionExecutorValidate(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело виконавця';
    Exit(False);
  end;
  if OwnerContext < 0 then
  begin
    Error := 'контекст власника не може бути в╕д''╓мним';
    Exit(False);
  end;
  if not Assigned(Execute) then
  begin
    Error := 'виконавцю потр╕бна процедура';
    Exit(False);
  end;
  if not ActionExecutorRegistryValidate(Registry, Error) then
    Exit(False);
  if ActionExecutorFind(Registry, Source) >= 0 then
  begin
    Error := 'джерело вже ма╓ виконавця';
    Exit(False);
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := 'ре╓стр виконавц╕в заповнений';
    Exit(False);
  end;
  Result := True;
end;

function ActionExecutorRegister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;
begin
  if not ActionExecutorValidate(Registry, Source, OwnerContext, Execute, Error) then
    Exit(False);
  Registry.Items[Registry.Count] := Default(TActionExecutorEntry);
  Registry.Items[Registry.Count].Source := Source;
  Registry.Items[Registry.Count].OwnerContext := OwnerContext;
  Registry.Items[Registry.Count].Execute := Execute;
  Inc(Registry.Count);
  Result := True;
end;

function ActionExecutorHasSource(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource
): Boolean;
var
  Error: TActionError;
begin
  Result := ActionSourceValid(Source) and
    ActionExecutorRegistryValidate(Registry, Error) and
    (ActionExecutorFind(Registry, Source) >= 0);
end;

function ActionSourceConnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Specs: array of TActionSpec;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  out Error: TActionError
): Boolean;
var
  Candidate: TActionSpec;
  I, J: LongInt;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело для п╕д''╓днання';
    Exit(False);
  end;
  if Length(Specs) = 0 then
  begin
    Error := 'джерело ма╓ оголосити хоча б одну д╕ю';
    Exit(False);
  end;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) or
     (Executors.Count < 0) or (Executors.Count > ActionMax) then
  begin
    Error := 'пошкоджений ре╓стр п╕д час п╕д''╓днання джерела';
    Exit(False);
  end;
  if Length(Specs) > ActionMax - Actions.Count then
  begin
    Error := 'для набору д╕й браку╓ м╕сця в ре╓стр╕';
    Exit(False);
  end;
  if not ActionExecutorValidate(Executors, Source, OwnerContext, Execute, Error) then
    Exit(False);

  { Спочатку перев╕ря╓мо весь наб╕р без зм╕ни жодного ре╓стру. }
  for I := 0 to High(Specs) do
  begin
    Candidate := Specs[I];
    Candidate.Source := Source;
    if not ActionSpecValidate(Candidate, Error) then
      Exit(False);
    if ActionRegistryFindIdFromSource(Actions, Source, Candidate.Identifier) >= 0 then
    begin
      Error := 'повторний ╕дентиф╕катор д╕╖: ' + Candidate.Identifier;
      Exit(False);
    end;
    if Candidate.Shortcut.Present and
       (ActionRegistryFindShortcut(Actions, Candidate.Shortcut.Key,
         Candidate.Shortcut.Modifiers) >= 0) then
    begin
      Error := 'клав╕ша вже належить ╕нш╕й д╕╖: ' + Candidate.Identifier;
      Exit(False);
    end;

    for J := 0 to I - 1 do
    begin
      if Specs[J].Identifier = Candidate.Identifier then
      begin
        Error := 'повторний ╕дентиф╕катор у набор╕: ' + Candidate.Identifier;
        Exit(False);
      end;
      if Candidate.Shortcut.Present and Specs[J].Shortcut.Present and
         (Candidate.Shortcut.Key = Specs[J].Shortcut.Key) and
         (Candidate.Shortcut.Modifiers = Specs[J].Shortcut.Modifiers) then
      begin
        Error := 'повторне клав╕шне сполучення в набор╕: ' + Candidate.Identifier;
        Exit(False);
      end;
    end;
  end;

  { П╕сля повно╖ перев╕рки записи додаються без виклик╕в коду джерела
    й без вид╕лення великих тимчасових коп╕й ре╓стр╕в у стеку. }
  for I := 0 to High(Specs) do
  begin
    Candidate := Specs[I];
    Candidate.Source := Source;
    Actions.Items[Actions.Count] := Candidate;
    Inc(Actions.Count);
  end;
  Executors.Items[Executors.Count] := Default(TActionExecutorEntry);
  Executors.Items[Executors.Count].Source := Source;
  Executors.Items[Executors.Count].OwnerContext := OwnerContext;
  Executors.Items[Executors.Count].Execute := Execute;
  Inc(Executors.Count);
  Result := True;
end;
function ActionExecutorUnregister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  out Removed: Boolean;
  out Error: TActionError
): Boolean;
var
  I, WriteIndex: LongInt;
begin
  Removed := False;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело виконавця';
    Exit(False);
  end;
  if not ActionExecutorRegistryValidate(Registry, Error) then
    Exit(False);

  I := ActionExecutorFind(Registry, Source);
  if I < 0 then
  begin
    Result := True;
    Exit;
  end;

  WriteIndex := I;
  while WriteIndex < Registry.Count - 1 do
  begin
    Registry.Items[WriteIndex] := Registry.Items[WriteIndex + 1];
    Inc(WriteIndex);
  end;
  Registry.Items[Registry.Count - 1] := Default(TActionExecutorEntry);
  Dec(Registry.Count);
  Removed := True;
  Result := True;
end;

function ActionSourceDisconnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  out ActionsRemoved: LongInt;
  out ExecutorRemoved: Boolean;
  out Error: TActionError
): Boolean;
begin
  ActionsRemoved := 0;
  ExecutorRemoved := False;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело для в╕д''╓днання';
    Exit(False);
  end;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) then
  begin
    Error := 'пошкоджений ре╓стр п╕д час в╕д''╓днання джерела';
    Exit(False);
  end;
  if not ActionExecutorRegistryValidate(Executors, Error) then
    Exit(False);

  { П╕сля попередньо╖ перев╕рки обидв╕ операц╕╖ не можуть в╕дмовити:
    модуль не виклика╓ стороннього коду м╕ж двома зм╕нами ре╓стр╕в. }
  if not ActionRegistryRemoveSource(Actions, Source, ActionsRemoved, Error) then
    Exit(False);
  if not ActionExecutorUnregister(Executors, Source, ExecutorRemoved, Error) then
    Exit(False);
  Result := True;
end;

function ActionDispatch(
  const Actions: TActionRegistry;
  const Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  out ActionIndex: LongInt
): TActionDispatchResult;
var
  ExecutorIndex, I, AnyIndex: LongInt;
  Error: TActionError;
begin
  ActionIndex := -1;
  Result := adrInvalidSource;
  if not ActionSourceValid(Source) then
    Exit;

  Result := adrInvalidRegistry;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) then
    Exit;
  if not ActionExecutorRegistryValidate(Executors, Error) then
  begin
    Result := adrInvalidRegistry;
    Exit;
  end;

  { ╤дентиф╕катор може повторюватися в р╕зних типах джерел.
    Спершу шука╓мо пару "власник + ID", а лише пот╕м пов╕домля╓мо,
    що такий текстовий ID належить ╕ншому джерелу. }
  ActionIndex := -1;
  AnyIndex := -1;
  for I := 0 to Actions.Count - 1 do
    if Actions.Items[I].Identifier = Identifier then
    begin
      if AnyIndex < 0 then
        AnyIndex := I;
      if ActionSourceEqual(Actions.Items[I].Source, Source) then
      begin
        ActionIndex := I;
        Break;
      end;
    end;
  if ActionIndex < 0 then
  begin
    if AnyIndex >= 0 then
      Result := adrWrongOwner
    else
      Result := adrUnknownAction;
    Exit;
  end;

  Result := adrWrongContext;
  if not ActionHasContext(Actions.Items[ActionIndex], Context) then
    Exit;

  Result := adrDisabled;
  if not ActionCanRunInContext(Actions.Items[ActionIndex], Context) then
    Exit;

  ExecutorIndex := ActionExecutorFind(Executors, Source);
  Result := adrNoExecutor;
  if ExecutorIndex < 0 then
    Exit;
  if not Assigned(Executors.Items[ExecutorIndex].Execute) then
    Exit;

  if Executors.Items[ExecutorIndex].Execute(
    Executors.Items[ExecutorIndex].OwnerContext, ActionIndex) then
    Result := adrExecuted
  else
    Result := adrRejected;
end;

end.