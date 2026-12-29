{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Чиста модель дій: одне оголошення для меню, клавіш і контекстних входів.

  Модуль навмисно не залежить від vy_wm, vy_star, vy_events, графіки,
  файлової системи чи SysUtils. Key і Modifiers - числові коди події;
  адаптери UI зіставляють їх із TEvent. Реєстр фіксований, без heap,
  щоб цей самий модуль збирався в ядрі.
  Source описує власника (застосунок/ядро/драйвер/служба), Contexts - лише місце показу.
  Ідентичність джерела є обліковою межею реєстру, а не криптографічною авторизацією коду в процесі.
  Джерело може змінити тільки власні дії; під час від'єднання його дії вилучаються.
}
unit vy_actions;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  ActionMax = 128;
  ActionIdentifierMax = 63;
  ActionSourceIdentifierMax = 31;
  ActionCaptionMax = 95;
  ActionGroupMax = 31;
  ActionReasonMax = 95;
  ActionErrorMax = 127;

  ActionModShift = 1;
  ActionModCtrl = 2;
  ActionModAlt = 4;
  ActionModSuper = 8;

type
  { Bounded text types keep the shared action model heap-free. }
  TActionIdentifier = string[ActionIdentifierMax];
  TActionCaption = string[ActionCaptionMax];
  TActionGroup = string[ActionGroupMax];
  TActionReason = string[ActionReasonMax];
  TActionShortcutText = ShortString;

  TActionContext = (acDesk, acWindow, acIcon, acSelection);
  TActionContexts = set of TActionContext;

  { Походження дії не залежить від поверхні, на якій її показано. }
  TActionSourceKind = (askUnowned, askApplication, askKernel, askDevice, askService);
  TActionSourceId = string[ActionSourceIdentifierMax];

  TActionSource = record
    Kind: TActionSourceKind;
    Identifier: TActionSourceId;
  end;

  TActionAvailability = (aaEnabled, aaDisabled);

  TActionShortcut = record
    Present: Boolean;
    Key: LongInt;
    Modifiers: LongInt;
  end;

  TActionSpec = record
    Identifier: TActionIdentifier;
    Source: TActionSource;
    Caption: TActionCaption;
    Shortcut: TActionShortcut;
    Availability: TActionAvailability;
    DisabledReason: TActionReason;
    Checked: Boolean;
    Group: TActionGroup;
    Order: LongInt;
    Contexts: TActionContexts;
  end;

  TActionRegistry = record
    Count: LongInt;
    Items: array[0..ActionMax - 1] of TActionSpec;
  end;

  TActionError = string[ActionErrorMax];

{ Повна перевірка декларації дії без зміни реєстру. }
function ActionSpecValidate(const Action: TActionSpec;
  var Error: TActionError): Boolean;

{ Джерело має сталий тип та ASCII lower-case ідентифікатор. }
function ActionSourceCreate(
  Kind: TActionSourceKind;
  const Identifier: string;
  var Source: TActionSource;
  var Error: TActionError
): Boolean;

function ActionSourceValid(const Source: TActionSource): Boolean;
function ActionSourceEqual(const Left, Right: TActionSource): Boolean;

procedure ActionRegistryInit(var Registry: TActionRegistry);

{ Сумісна реєстрація дій без власника (перехідний шлях старих адаптерів).
  Source у вхідному записі ігнорується й очищується. }
function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;

{ Реєстрація дії від імені конкретного застосунку/ядра/драйвера/служби. }
function ActionRegistryRegisterFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;

{ Повертає походження дії; False для невідомої або перехідної unowned-дії. }
function ActionRegistrySourceAt(
  const Registry: TActionRegistry;
  ActionIndex: LongInt;
  var Source: TActionSource
): Boolean;

{ Повертає перший збіг ID; коли відомий власник, використовуйте пошук нижче. }
function ActionRegistryFindId(
  const Registry: TActionRegistry;
  const Identifier: string
): LongInt;
{ Пошук у межах власника; різні джерела можуть мати однакові текстові ID. }
function ActionRegistryFindIdFromSource(
  const Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string
): LongInt;

{ Пошук враховує всю пару Key/Modifiers, а не лише клавішу. }
function ActionRegistryFindShortcut(
  const Registry: TActionRegistry;
  Key, Modifiers: LongInt
): LongInt;

function ActionHasContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;

{ Контекстний перелік містить і вимкнені дії, щоб UI міг показати причину. }
function ActionRegistryContextCount(
  const Registry: TActionRegistry;
  Context: TActionContext
): LongInt;

{ VisibleIndex - індекс серед дій заданого контексту; ActionIndex - індекс у реєстрі. }
function ActionRegistryContextAt(
  const Registry: TActionRegistry;
  Context: TActionContext;
  VisibleIndex: LongInt;
  var ActionIndex: LongInt
): Boolean;

function ActionCanRunInContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;

{ Група, порядок, потім Identifier дають стабільне сортування без залежності від UI. }
function ActionCompareOrder(
  const Left, Right: TActionSpec
): LongInt;

{ Зміна стану не змінює ідентифікатор, клавішу, групу, порядок або контексти. }
{ Звичайний setter працює лише з перехідними діями без власника. }
function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;

{ Власник може змінити тільки власну дію. }
function ActionRegistrySetStateFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;

{ Від'єднання драйвера/служби атомарно вилучає всі його дії. }
function ActionRegistryRemoveSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  var Removed: LongInt;
  var Error: TActionError
): Boolean;

implementation

const
  { Перенесено з interface (#3390, менша видима поверхня): вживаються лише тут. }
  ActionModifierMask = ActionModShift or ActionModCtrl or ActionModAlt or ActionModSuper;
function IsAsciiAlphaNumeric(C: Char): Boolean;
begin
  IsAsciiAlphaNumeric := ((C >= 'a') and (C <= 'z')) or
            ((C >= '0') and (C <= '9'));
end;

function ActionIdentifierEqual(const Stored: TActionIdentifier;
  const Candidate: string): Boolean;
var
  I: LongInt;
begin
  ActionIdentifierEqual := False;
  if Length(Stored) <> Length(Candidate) then
    Exit;
  for I := 1 to Length(Stored) do
    if Stored[I] <> Candidate[I] then
      Exit;
  ActionIdentifierEqual := True;
end;

function ValidToken(const Value: string): Boolean;
var
  I: LongInt;
  C: Char;
begin
  ValidToken := False;
  if Length(Value) = 0 then
    Exit;
  if not IsAsciiAlphaNumeric(Value[1]) or
     not IsAsciiAlphaNumeric(Value[Length(Value)]) then
    Exit;
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    if IsAsciiAlphaNumeric(C) or (C = '.') or (C = '-') or (C = '_') then
    begin
      if (I > 1) and (C in ['.', '-', '_']) and
         (Value[I - 1] in ['.', '-', '_']) then
        Exit;
    end
    else
      Exit;
  end;
  ValidToken := True;
end;

procedure AppendActionIdentifier(var Error: TActionError;
  const Identifier: string);
var
  I: LongInt;
begin
  if (Length(Identifier) > ActionIdentifierMax) or
     not ValidToken(Identifier) then
    Exit;
  for I := 1 to Length(Identifier) do
  begin
    if Length(Error) >= ActionErrorMax then
      Exit;
    SetLength(Error, Length(Error) + 1);
    Error[Length(Error)] := Identifier[I];
  end;
end;

function ActionSourceValid(const Source: TActionSource): Boolean;
begin
  if (Ord(Source.Kind) < Ord(askUnowned)) or
     (Ord(Source.Kind) > Ord(askService)) then
    Exit(False);
  case Source.Kind of
    askApplication, askKernel, askDevice, askService:
      ActionSourceValid := ValidToken(Source.Identifier);
    askUnowned:
      ActionSourceValid := False;
  end;
end;

function ActionSourceCreate(
  Kind: TActionSourceKind;
  const Identifier: string;
  var Source: TActionSource;
  var Error: TActionError
): Boolean;
begin
  Source.Kind := askUnowned;
  Source.Identifier := '';
  Error := '';
  if (Ord(Kind) < Ord(askApplication)) or (Ord(Kind) > Ord(askService)) then
  begin
    Error := 'дія не може належати невизначеному джерелу';
    Exit(False);
  end;
  if (Length(Identifier) = 0) or (Length(Identifier) > ActionSourceIdentifierMax) or
     not ValidToken(Identifier) then
  begin
    Error := 'ідентифікатор джерела має бути ASCII lower-case token до 31 символу';
    Exit(False);
  end;
  Source.Kind := Kind;
  Source.Identifier := Identifier;
  ActionSourceCreate := True;
end;

function ActionSourceEqual(const Left, Right: TActionSource): Boolean;
begin
  ActionSourceEqual := ActionSourceValid(Left) and ActionSourceValid(Right) and
    (Left.Kind = Right.Kind) and (Left.Identifier = Right.Identifier);
end;

function ActionFieldsValid(
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if not ValidToken(Action.Identifier) then
  begin
    Error := 'ідентифікатор має бути ASCII lower-case token';
    Exit(False);
  end;
  if Length(Action.Caption) = 0 then
  begin
    Error := 'порожній підпис дії';
    Exit(False);
  end;
  if not ValidToken(Action.Group) then
  begin
    Error := 'група має бути ASCII lower-case token';
    Exit(False);
  end;
  if Action.Order < 0 then
  begin
    Error := 'порядок дії не може бути від''ємним';
    Exit(False);
  end;
  if Action.Contexts = [] then
  begin
    Error := 'дія має належати хоча б одному контексту';
    Exit(False);
  end;
  if (Ord(Action.Availability) < Ord(aaEnabled)) or
     (Ord(Action.Availability) > Ord(aaDisabled)) then
  begin
    Error := 'невідомий стан дії';
    Exit(False);
  end;
  case Action.Availability of
    aaEnabled:
      if Action.DisabledReason <> '' then
      begin
        Error := 'доступна дія не може мати причину вимкнення';
        Exit(False);
      end;
    aaDisabled:
      if Action.DisabledReason = '' then
      begin
        Error := 'вимкнена дія потребує пояснення';
        Exit(False);
      end;
  end;
  if Action.Shortcut.Present then
  begin
    if (Action.Shortcut.Key <= 0) or (Action.Shortcut.Modifiers < 0) then
    begin
      Error := 'некоректна пара клавіші й модифікаторів';
      Exit(False);
    end;
    if (Action.Shortcut.Modifiers and not ActionModifierMask) <> 0 then
    begin
      Error := 'сполучення містить невідомі модифікатори';
      Exit(False);
    end;
  end
  else if (Action.Shortcut.Key <> 0) or (Action.Shortcut.Modifiers <> 0) then
  begin
    Error := 'відсутня клавіша має мати нульові Key і Modifiers';
    Exit(False);
  end;
  if (Action.Source.Kind = askUnowned) and (Action.Source.Identifier <> '') then
  begin
    Error := 'невизначене джерело не може мати ідентифікатор';
    Exit(False);
  end;
  if (Action.Source.Kind <> askUnowned) and not ActionSourceValid(Action.Source) then
  begin
    Error := 'некоректне походження дії';
    Exit(False);
  end;
  ActionFieldsValid := True;
end;

function ActionSpecValidate(
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
begin
  ActionSpecValidate := ActionFieldsValid(Action, Error);
end;
procedure ActionRegistryInit(var Registry: TActionRegistry);
begin
  Registry.Count := 0;
end;

function ActionRegistryFindId(
  const Registry: TActionRegistry;
  const Identifier: string
): LongInt;
var
  I: LongInt;
begin
  ActionRegistryFindId := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if ActionIdentifierEqual(Registry.Items[I].Identifier, Identifier) then
      Exit(I);
end;

function FindActionBySource(
  const Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string
): LongInt;
var
  I: LongInt;
begin
  FindActionBySource := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if (ActionIdentifierEqual(Registry.Items[I].Identifier, Identifier)) and
       (((Source.Kind = askUnowned) and
         (Registry.Items[I].Source.Kind = askUnowned) and
         (Source.Identifier = '') and
         (Registry.Items[I].Source.Identifier = '')) or
        ActionSourceEqual(Registry.Items[I].Source, Source)) then
      Exit(I);
end;

function ActionRegistryFindIdFromSource(
  const Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string
): LongInt;
begin
  ActionRegistryFindIdFromSource := -1;
  if not ActionSourceValid(Source) then
    Exit;
  ActionRegistryFindIdFromSource := FindActionBySource(Registry, Source, Identifier);
end;
function ActionRegistryFindShortcut(
  const Registry: TActionRegistry;
  Key, Modifiers: LongInt
): LongInt;
var
  I: LongInt;
begin
  ActionRegistryFindShortcut := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or (Key <= 0) or
     (Modifiers < 0) or ((Modifiers and not ActionModifierMask) <> 0) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if Registry.Items[I].Shortcut.Present and
       (Registry.Items[I].Shortcut.Key = Key) and
       (Registry.Items[I].Shortcut.Modifiers = Modifiers) then
      Exit(I);
end;

function ActionRegistryRegisterCore(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений лічильник реєстру дій';
    Exit(False);
  end;
  if not ActionFieldsValid(Action, Error) then
    Exit(False);
  if FindActionBySource(Registry, Action.Source, Action.Identifier) >= 0 then
  begin
    Error := 'повторний ідентифікатор дії у джерелі: ';
    Error := Error + Action.Identifier;
    Exit(False);
  end;
  if Action.Shortcut.Present and
     (ActionRegistryFindShortcut(Registry, Action.Shortcut.Key, Action.Shortcut.Modifiers) >= 0) then
  begin
    Error := 'клавіша вже належить іншій дії: ';
    Error := Error + Action.Identifier;
    Exit(False);
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := 'реєстр дій заповнений';
    Exit(False);
  end;
  Registry.Items[Registry.Count] := Action;
  Inc(Registry.Count);
  ActionRegistryRegisterCore := True;
end;

function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
var
  UnownedAction: TActionSpec;
begin
  UnownedAction := Action;
  UnownedAction.Source.Kind := askUnowned;
  UnownedAction.Source.Identifier := '';
  ActionRegistryRegister := ActionRegistryRegisterCore(Registry, UnownedAction, Error);
end;

function ActionRegistryRegisterFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Action: TActionSpec;
  var Error: TActionError
): Boolean;
var
  OwnedAction: TActionSpec;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело дії';
    Exit(False);
  end;
  OwnedAction := Action;
  OwnedAction.Source := Source;
  ActionRegistryRegisterFromSource := ActionRegistryRegisterCore(Registry, OwnedAction, Error);
end;

function ActionRegistrySourceAt(
  const Registry: TActionRegistry;
  ActionIndex: LongInt;
  var Source: TActionSource
): Boolean;
begin
  Source.Kind := askUnowned;
  Source.Identifier := '';
  ActionRegistrySourceAt := False;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     (ActionIndex < 0) or (ActionIndex >= Registry.Count) then
    Exit;
  if not ActionSourceValid(Registry.Items[ActionIndex].Source) then
    Exit;
  Source := Registry.Items[ActionIndex].Source;
  ActionRegistrySourceAt := True;
end;

function ActionHasContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;
begin
  ActionHasContext := Context in Action.Contexts;
end;

function ActionRegistryContextCount(
  const Registry: TActionRegistry;
  Context: TActionContext
): LongInt;
var
  I: LongInt;
begin
  ActionRegistryContextCount := 0;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if ActionHasContext(Registry.Items[I], Context) then
      Inc(ActionRegistryContextCount);
end;

function ActionRegistryContextAt(
  const Registry: TActionRegistry;
  Context: TActionContext;
  VisibleIndex: LongInt;
  var ActionIndex: LongInt
): Boolean;
var
  I, Seen: LongInt;
begin
  ActionRegistryContextAt := False;
  ActionIndex := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or (VisibleIndex < 0) then
    Exit;
  Seen := 0;
  for I := 0 to Registry.Count - 1 do
    if ActionHasContext(Registry.Items[I], Context) then
    begin
      if Seen = VisibleIndex then
      begin
        ActionIndex := I;
        Exit(True);
      end;
      Inc(Seen);
    end;
end;

function ActionCanRunInContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;
begin
  ActionCanRunInContext := (Action.Availability = aaEnabled) and ActionHasContext(Action, Context);
end;

function ActionCompareOrder(
  const Left, Right: TActionSpec
): LongInt;
begin
  if Left.Group < Right.Group then
    Exit(-1);
  if Left.Group > Right.Group then
    Exit(1);
  if Left.Order < Right.Order then
    Exit(-1);
  if Left.Order > Right.Order then
    Exit(1);
  if Left.Identifier < Right.Identifier then
    Exit(-1);
  if Left.Identifier > Right.Identifier then
    Exit(1);
  ActionCompareOrder := 0;
end;

function ActionRegistrySetStateAt(
  var Registry: TActionRegistry;
  Index: LongInt;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     (Index < 0) or (Index >= Registry.Count) then
  begin
    Error := 'індекс дії поза реєстром';
    Exit(False);
  end;
  if (Ord(Availability) < Ord(aaEnabled)) or
     (Ord(Availability) > Ord(aaDisabled)) then
  begin
    Error := 'невідомий стан дії';
    Exit(False);
  end;
  case Availability of
    aaEnabled:
      if DisabledReason <> '' then
      begin
        Error := 'доступна дія не може мати причину вимкнення';
        Exit(False);
      end;
    aaDisabled:
      if DisabledReason = '' then
      begin
        Error := 'вимкнена дія потребує пояснення';
        Exit(False);
      end;
  end;
  Registry.Items[Index].Availability := Availability;
  Registry.Items[Index].DisabledReason := DisabledReason;
  Registry.Items[Index].Checked := Checked;
  ActionRegistrySetStateAt := True;
end;

function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;
var
  I, K: LongInt;
begin
  Error := '';
  { Значення змінної циклу після for не визначене, тож знайдене - окремо. }
  I := -1;
  if (Registry.Count >= 0) and (Registry.Count <= ActionMax) then
    for K := 0 to Registry.Count - 1 do
      if (ActionIdentifierEqual(Registry.Items[K].Identifier, Identifier)) and
         (Registry.Items[K].Source.Kind = askUnowned) then
      begin
        I := K;
        Break;
      end;
  if I < 0 then
  begin
    Error := 'невідома дія без власника: ';
    AppendActionIdentifier(Error, Identifier);
    Exit(False);
  end;
  if Registry.Items[I].Source.Kind <> askUnowned then
  begin
    Error := 'для дії з власником потрібне оновлення від джерела';
    Exit(False);
  end;
  ActionRegistrySetState := ActionRegistrySetStateAt(Registry, I, Availability,
    DisabledReason, Checked, Error);
end;

function ActionRegistrySetStateFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  var Error: TActionError
): Boolean;
var
  I: LongInt;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело дії';
    Exit(False);
  end;
  I := ActionRegistryFindIdFromSource(Registry, Source, Identifier);
  if I < 0 then
  begin
    Error := 'невідома дія цього джерела: ';
    AppendActionIdentifier(Error, Identifier);
    Exit(False);
  end;
  if not ActionSourceEqual(Registry.Items[I].Source, Source) then
  begin
    Error := 'джерело не володіє дією: ';
    AppendActionIdentifier(Error, Identifier);
    Exit(False);
  end;
  ActionRegistrySetStateFromSource := ActionRegistrySetStateAt(Registry, I, Availability,
    DisabledReason, Checked, Error);
end;

function ActionRegistryRemoveSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  var Removed: LongInt;
  var Error: TActionError
): Boolean;
var
  ReadIndex, WriteIndex, I: LongInt;
begin
  Removed := 0;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело дії';
    Exit(False);
  end;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений лічильник реєстру дій';
    Exit(False);
  end;

  WriteIndex := 0;
  for ReadIndex := 0 to Registry.Count - 1 do
    if ActionSourceEqual(Registry.Items[ReadIndex].Source, Source) then
      Inc(Removed)
    else
    begin
      if WriteIndex <> ReadIndex then
        Registry.Items[WriteIndex] := Registry.Items[ReadIndex];
      Inc(WriteIndex);
    end;

  for I := WriteIndex to Registry.Count - 1 do
    Registry.Items[I] := Default(TActionSpec);
  Registry.Count := WriteIndex;
  ActionRegistryRemoveSource := True;
end;

end.
