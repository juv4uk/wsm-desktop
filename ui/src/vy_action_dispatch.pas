{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільна диспетчеризація дій до виконавців їхніх джерел.

  Реєстр дій залишається єдиним джерелом опису, стану, контекстів і клавіш.
  Цей модуль зберігає лише зв'язок "джерело -> виконавець"; він не копіює
  дії й не залежить від віконного менеджера, графіки, ОС чи SysUtils.

  Джерело має той самий обліковий сенс, що й у vy_actions: воно не є
  криптографічним посвідченням коду, який викликає диспетчер.
}
unit vy_action_dispatch;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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

{ Одне джерело реєструє один виконавець для всіх своїх дій. }
function ActionExecutorRegister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;

{ Атомарно реєструє набір дій і одного виконавця джерела.
  При будь-якій помилці обидва початкові реєстри лишаються незмінними. }
{ Перевіряє, чи під'єднано виконавця конкретного джерела. }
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
  var Error: TActionError
): Boolean;

{ Від'єднання джерела прибирає його виконавець. }
function ActionExecutorUnregister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  var Removed: Boolean;
  var Error: TActionError
): Boolean;

{ Єдина операція від'єднання прибирає і дії джерела, і його виконавця. }
function ActionSourceDisconnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  var ActionsRemoved: LongInt;
  var ExecutorRemoved: Boolean;
  var Error: TActionError
): Boolean;

{ Єдиний шлях доставки команди: перевірка джерела, контексту й доступності,
  після чого викликається виконавець, зареєстрований саме цим джерелом. }
function ActionDispatch(
  const Actions: TActionRegistry;
  const Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  var ActionIndex: LongInt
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
  ActionExecutorFind := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     not ActionSourceValid(Source) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if ActionSourceEqual(Registry.Items[I].Source, Source) then
      begin ActionExecutorFind := I; Exit; end;
end;

function ActionExecutorRegistryValidate(
  const Registry: TActionExecutorRegistry;
  var Error: TActionError
): Boolean;
var
  I, J: LongInt;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений лічильник виконавців';
    ActionExecutorRegistryValidate := False; Exit;
  end;
  for I := 0 to Registry.Count - 1 do
  begin
    if not ActionSourceValid(Registry.Items[I].Source) then
    begin
      Error := 'реєстр містить некоректне джерело виконавця';
      ActionExecutorRegistryValidate := False; Exit;
    end;
    if Registry.Items[I].OwnerContext < 0 then
    begin
      Error := 'реєстр містить від''ємний контекст власника';
      ActionExecutorRegistryValidate := False; Exit;
    end;
    if not Assigned(Registry.Items[I].Execute) then
    begin
      Error := 'реєстр містить порожнього виконавця';
      ActionExecutorRegistryValidate := False; Exit;
    end;
    for J := 0 to I - 1 do
      if ActionSourceEqual(Registry.Items[J].Source,
        Registry.Items[I].Source) then
      begin
        Error := 'реєстр містить повторне джерело виконавця';
        ActionExecutorRegistryValidate := False; Exit;
      end;
  end;
  ActionExecutorRegistryValidate := True;
end;

function ActionExecutorValidate(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело виконавця';
    ActionExecutorValidate := False; Exit;
  end;
  if OwnerContext < 0 then
  begin
    Error := 'контекст власника не може бути від''ємним';
    ActionExecutorValidate := False; Exit;
  end;
  if not Assigned(Execute) then
  begin
    Error := 'виконавцю потрібна процедура';
    ActionExecutorValidate := False; Exit;
  end;
  if not ActionExecutorRegistryValidate(Registry, Error) then
    begin ActionExecutorValidate := False; Exit; end;
  if ActionExecutorFind(Registry, Source) >= 0 then
  begin
    Error := 'джерело вже має виконавця';
    ActionExecutorValidate := False; Exit;
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := 'реєстр виконавців заповнений';
    ActionExecutorValidate := False; Exit;
  end;
  ActionExecutorValidate := True;
end;

function ActionExecutorRegister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  OwnerContext: LongInt;
  Execute: TActionExecutorProc;
  var Error: TActionError
): Boolean;
begin
  if not ActionExecutorValidate(Registry, Source, OwnerContext, Execute, Error) then
    begin ActionExecutorRegister := False; Exit; end;
  Registry.Items[Registry.Count] := Default(TActionExecutorEntry);
  Registry.Items[Registry.Count].Source := Source;
  Registry.Items[Registry.Count].OwnerContext := OwnerContext;
  Registry.Items[Registry.Count].Execute := Execute;
  Inc(Registry.Count);
  ActionExecutorRegister := True;
end;

function ActionExecutorHasSource(
  const Registry: TActionExecutorRegistry;
  const Source: TActionSource
): Boolean;
var
  Error: TActionError;
begin
  ActionExecutorHasSource := ActionSourceValid(Source) and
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
  var Error: TActionError
): Boolean;
var
  Candidate: TActionSpec;
  I, J: LongInt;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело для під''єднання';
    ActionSourceConnect := False; Exit;
  end;
  if Length(Specs) = 0 then
  begin
    Error := 'джерело має оголосити хоча б одну дію';
    ActionSourceConnect := False; Exit;
  end;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) or
     (Executors.Count < 0) or (Executors.Count > ActionMax) then
  begin
    Error := 'пошкоджений реєстр під час під''єднання джерела';
    ActionSourceConnect := False; Exit;
  end;
  if Length(Specs) > ActionMax - Actions.Count then
  begin
    Error := 'для набору дій бракує місця в реєстрі';
    ActionSourceConnect := False; Exit;
  end;
  if not ActionExecutorValidate(Executors, Source, OwnerContext, Execute, Error) then
    begin ActionSourceConnect := False; Exit; end;

  { Спочатку перевіряємо весь набір без зміни жодного реєстру. }
  for I := 0 to High(Specs) do
  begin
    Candidate := Specs[I];
    Candidate.Source := Source;
    if not ActionSpecValidate(Candidate, Error) then
      begin ActionSourceConnect := False; Exit; end;
    if ActionRegistryFindIdFromSource(Actions, Source, Candidate.Identifier) >= 0 then
    begin
      Error := 'повторний ідентифікатор дії: ';
      Error := Error + Candidate.Identifier;
      ActionSourceConnect := False; Exit;
    end;
    if Candidate.Shortcut.Present and
       (ActionRegistryFindShortcut(Actions, Candidate.Shortcut.Key,
         Candidate.Shortcut.Modifiers) >= 0) then
    begin
      Error := 'клавіша вже належить іншій дії: ';
      Error := Error + Candidate.Identifier;
      ActionSourceConnect := False; Exit;
    end;

    for J := 0 to I - 1 do
    begin
      if Specs[J].Identifier = Candidate.Identifier then
      begin
        Error := 'повторний ідентифікатор у наборі: ';
        Error := Error + Candidate.Identifier;
        ActionSourceConnect := False; Exit;
      end;
      if Candidate.Shortcut.Present and Specs[J].Shortcut.Present and
         (Candidate.Shortcut.Key = Specs[J].Shortcut.Key) and
         (Candidate.Shortcut.Modifiers = Specs[J].Shortcut.Modifiers) then
      begin
        Error := 'повторне клавішне сполучення в наборі: ';
        Error := Error + Candidate.Identifier;
        ActionSourceConnect := False; Exit;
      end;
    end;
  end;

  { Після повної перевірки записи додаються без викликів коду джерела
    й без виділення великих тимчасових копій реєстрів у стеку. }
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
  ActionSourceConnect := True;
end;
function ActionExecutorUnregister(
  var Registry: TActionExecutorRegistry;
  const Source: TActionSource;
  var Removed: Boolean;
  var Error: TActionError
): Boolean;
var
  I, WriteIndex: LongInt;
begin
  Removed := False;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело виконавця';
    ActionExecutorUnregister := False; Exit;
  end;
  if not ActionExecutorRegistryValidate(Registry, Error) then
    begin ActionExecutorUnregister := False; Exit; end;

  I := ActionExecutorFind(Registry, Source);
  if I < 0 then
  begin
    ActionExecutorUnregister := True;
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
  ActionExecutorUnregister := True;
end;

function ActionSourceDisconnect(
  var Actions: TActionRegistry;
  var Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  var ActionsRemoved: LongInt;
  var ExecutorRemoved: Boolean;
  var Error: TActionError
): Boolean;
begin
  ActionsRemoved := 0;
  ExecutorRemoved := False;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело для від''єднання';
    ActionSourceDisconnect := False; Exit;
  end;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) then
  begin
    Error := 'пошкоджений реєстр під час від''єднання джерела';
    ActionSourceDisconnect := False; Exit;
  end;
  if not ActionExecutorRegistryValidate(Executors, Error) then
    begin ActionSourceDisconnect := False; Exit; end;

  { Після попередньої перевірки обидві операції не можуть відмовити:
    модуль не викликає стороннього коду між двома змінами реєстрів. }
  if not ActionRegistryRemoveSource(Actions, Source, ActionsRemoved, Error) then
    begin ActionSourceDisconnect := False; Exit; end;
  if not ActionExecutorUnregister(Executors, Source, ExecutorRemoved, Error) then
    begin ActionSourceDisconnect := False; Exit; end;
  ActionSourceDisconnect := True;
end;

function ActionDispatch(
  const Actions: TActionRegistry;
  const Executors: TActionExecutorRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Context: TActionContext;
  var ActionIndex: LongInt
): TActionDispatchResult;
var
  ExecutorIndex, I, AnyIndex: LongInt;
  Error: TActionError;
begin
  ActionIndex := -1;
  ActionDispatch := adrInvalidSource;
  if not ActionSourceValid(Source) then
    Exit;

  ActionDispatch := adrInvalidRegistry;
  if (Actions.Count < 0) or (Actions.Count > ActionMax) then
    Exit;
  if not ActionExecutorRegistryValidate(Executors, Error) then
  begin
    ActionDispatch := adrInvalidRegistry;
    Exit;
  end;

  { Ідентифікатор може повторюватися в різних типах джерел.
    Спершу шукаємо пару "власник + ID", а лише потім повідомляємо,
    що такий текстовий ID належить іншому джерелу. }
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
      ActionDispatch := adrWrongOwner
    else
      ActionDispatch := adrUnknownAction;
    Exit;
  end;

  ActionDispatch := adrWrongContext;
  if not ActionHasContext(Actions.Items[ActionIndex], Context) then
    Exit;

  ActionDispatch := adrDisabled;
  if not ActionCanRunInContext(Actions.Items[ActionIndex], Context) then
    Exit;

  ExecutorIndex := ActionExecutorFind(Executors, Source);
  ActionDispatch := adrNoExecutor;
  if ExecutorIndex < 0 then
    Exit;
  if not Assigned(Executors.Items[ExecutorIndex].Execute) then
    Exit;

  if Executors.Items[ExecutorIndex].Execute(
    Executors.Items[ExecutorIndex].OwnerContext, ActionIndex) then
    ActionDispatch := adrExecuted
  else
    ActionDispatch := adrRejected;
end;

end.