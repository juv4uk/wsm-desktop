{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Чиста модель д╕й: одне оголошення для меню, клав╕ш ╕ контекстних вход╕в.

  Модуль навмисно не залежить в╕д vy_wm, vy_star, vy_events, граф╕ки,
  файлово╖ системи чи SysUtils. Key ╕ Modifiers - числов╕ коди под╕╖;
  адаптери UI з╕ставляють ╖х ╕з TEvent. Ре╓стр ф╕ксований, без heap,
  щоб цей самий модуль збирався в ядр╕.
  Source опису╓ власника (застосунок/ядро/драйвер/служба), Contexts - лише м╕сце показу.
  ╤дентичн╕сть джерела ╓ обл╕ковою межею ре╓стру, а не криптограф╕чною авторизац╕╓ю коду в процес╕.
  Джерело може зм╕нити т╕льки власн╕ д╕╖; п╕д час в╕д'╓днання його д╕╖ вилучаються.
}
unit vy_actions;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  ActionModifierMask = ActionModShift or ActionModCtrl or ActionModAlt or ActionModSuper;

type
  { Bounded text types keep the shared action model heap-free. }
  TActionIdentifier = string[ActionIdentifierMax];
  TActionCaption = string[ActionCaptionMax];
  TActionGroup = string[ActionGroupMax];
  TActionReason = string[ActionReasonMax];
  TActionShortcutText = ShortString;

  TActionContext = (acDesk, acWindow, acIcon, acSelection);
  TActionContexts = set of TActionContext;

  { Походження д╕╖ не залежить в╕д поверхн╕, на як╕й ╖╖ показано. }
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

{ Повна перев╕рка декларац╕╖ д╕╖ без зм╕ни ре╓стру. }
function ActionSpecValidate(const Action: TActionSpec;
  out Error: TActionError): Boolean;

{ Джерело ма╓ сталий тип та ASCII lower-case ╕дентиф╕катор. }
function ActionSourceCreate(
  Kind: TActionSourceKind;
  const Identifier: string;
  out Source: TActionSource;
  out Error: TActionError
): Boolean;

function ActionSourceValid(const Source: TActionSource): Boolean;
function ActionSourceEqual(const Left, Right: TActionSource): Boolean;

procedure ActionRegistryInit(var Registry: TActionRegistry);

{ Сум╕сна ре╓страц╕я д╕й без власника (перех╕дний шлях старих адаптер╕в).
  Source у вх╕дному запис╕ ╕гнору╓ться й очищу╓ться. }
function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;

{ Ре╓страц╕я д╕╖ в╕д ╕мен╕ конкретного застосунку/ядра/драйвера/служби. }
function ActionRegistryRegisterFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;

{ Поверта╓ походження д╕╖; False для нев╕домо╖ або перех╕дно╖ unowned-д╕╖. }
function ActionRegistrySourceAt(
  const Registry: TActionRegistry;
  ActionIndex: LongInt;
  out Source: TActionSource
): Boolean;

{ Поверта╓ перший зб╕г ID; коли в╕домий власник, використовуйте пошук нижче. }
function ActionRegistryFindId(
  const Registry: TActionRegistry;
  const Identifier: string
): LongInt;
{ Пошук у межах власника; р╕зн╕ джерела можуть мати однаков╕ текстов╕ ID. }
function ActionRegistryFindIdFromSource(
  const Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string
): LongInt;

{ Пошук врахову╓ всю пару Key/Modifiers, а не лише клав╕шу. }
function ActionRegistryFindShortcut(
  const Registry: TActionRegistry;
  Key, Modifiers: LongInt
): LongInt;

function ActionHasContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;

{ Контекстний перел╕к м╕стить ╕ вимкнен╕ д╕╖, щоб UI м╕г показати причину. }
function ActionRegistryContextCount(
  const Registry: TActionRegistry;
  Context: TActionContext
): LongInt;

{ VisibleIndex - ╕ндекс серед д╕й заданого контексту; ActionIndex - ╕ндекс у ре╓стр╕. }
function ActionRegistryContextAt(
  const Registry: TActionRegistry;
  Context: TActionContext;
  VisibleIndex: LongInt;
  out ActionIndex: LongInt
): Boolean;

function ActionCanRunInContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;

{ Група, порядок, пот╕м Identifier дають стаб╕льне сортування без залежност╕ в╕д UI. }
function ActionCompareOrder(
  const Left, Right: TActionSpec
): LongInt;

{ Зм╕на стану не зм╕ню╓ ╕дентиф╕катор, клав╕шу, групу, порядок або контексти. }
{ Звичайний setter працю╓ лише з перех╕дними д╕ями без власника. }
function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;

{ Власник може зм╕нити т╕льки власну д╕ю. }
function ActionRegistrySetStateFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;

{ В╕д'╓днання драйвера/служби атомарно вилуча╓ вс╕ його д╕╖. }
function ActionRegistryRemoveSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  out Removed: LongInt;
  out Error: TActionError
): Boolean;

implementation
function IsAsciiAlphaNumeric(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or
            ((C >= '0') and (C <= '9'));
end;

function ValidToken(const Value: string): Boolean;
var
  I: LongInt;
  C: Char;
begin
  Result := False;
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
  Result := True;
end;

function ActionSourceValid(const Source: TActionSource): Boolean;
begin
  case Source.Kind of
    askApplication, askKernel, askDevice, askService:
      Result := ValidToken(Source.Identifier);
    askUnowned:
      Result := False;
  else
    Result := False;
  end;
end;

function ActionSourceCreate(
  Kind: TActionSourceKind;
  const Identifier: string;
  out Source: TActionSource;
  out Error: TActionError
): Boolean;
begin
  Source.Kind := askUnowned;
  Source.Identifier := '';
  Error := '';
  if (Ord(Kind) < Ord(askApplication)) or (Ord(Kind) > Ord(askService)) then
  begin
    Error := 'д╕я не може належати невизначеному джерелу';
    Exit(False);
  end;
  if (Length(Identifier) = 0) or (Length(Identifier) > ActionSourceIdentifierMax) or
     not ValidToken(Identifier) then
  begin
    Error := '╕дентиф╕катор джерела ма╓ бути ASCII lower-case token до 31 символу';
    Exit(False);
  end;
  Source.Kind := Kind;
  Source.Identifier := Identifier;
  Result := True;
end;

function ActionSourceEqual(const Left, Right: TActionSource): Boolean;
begin
  Result := ActionSourceValid(Left) and ActionSourceValid(Right) and
    (Left.Kind = Right.Kind) and (Left.Identifier = Right.Identifier);
end;

function ActionFieldsValid(
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
begin
  Error := '';
  if not ValidToken(Action.Identifier) then
  begin
    Error := '╕дентиф╕катор ма╓ бути ASCII lower-case token';
    Exit(False);
  end;
  if Length(Action.Caption) = 0 then
  begin
    Error := 'порожн╕й п╕дпис д╕╖';
    Exit(False);
  end;
  if not ValidToken(Action.Group) then
  begin
    Error := 'група ма╓ бути ASCII lower-case token';
    Exit(False);
  end;
  if Action.Order < 0 then
  begin
    Error := 'порядок д╕╖ не може бути в╕д''╓мним';
    Exit(False);
  end;
  if Action.Contexts = [] then
  begin
    Error := 'д╕я ма╓ належати хоча б одному контексту';
    Exit(False);
  end;
  case Action.Availability of
    aaEnabled:
      if Action.DisabledReason <> '' then
      begin
        Error := 'доступна д╕я не може мати причину вимкнення';
        Exit(False);
      end;
    aaDisabled:
      if Action.DisabledReason = '' then
      begin
        Error := 'вимкнена д╕я потребу╓ пояснення';
        Exit(False);
      end;
  else
    Error := 'нев╕домий стан д╕╖';
    Exit(False);
  end;
  if Action.Shortcut.Present then
  begin
    if (Action.Shortcut.Key <= 0) or (Action.Shortcut.Modifiers < 0) then
    begin
      Error := 'некоректна пара клав╕ш╕ й модиф╕катор╕в';
      Exit(False);
    end;
    if (Action.Shortcut.Modifiers and not ActionModifierMask) <> 0 then
    begin
      Error := 'сполучення м╕стить нев╕дом╕ модиф╕катори';
      Exit(False);
    end;
  end
  else if (Action.Shortcut.Key <> 0) or (Action.Shortcut.Modifiers <> 0) then
  begin
    Error := 'в╕дсутня клав╕ша ма╓ мати нульов╕ Key ╕ Modifiers';
    Exit(False);
  end;
  if (Action.Source.Kind = askUnowned) and (Action.Source.Identifier <> '') then
  begin
    Error := 'невизначене джерело не може мати ╕дентиф╕катор';
    Exit(False);
  end;
  if (Action.Source.Kind <> askUnowned) and not ActionSourceValid(Action.Source) then
  begin
    Error := 'некоректне походження д╕╖';
    Exit(False);
  end;
  Result := True;
end;

function ActionSpecValidate(
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
begin
  Result := ActionFieldsValid(Action, Error);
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
  Result := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if Registry.Items[I].Identifier = Identifier then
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
  Result := -1;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if (Registry.Items[I].Identifier = Identifier) and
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
  Result := -1;
  if not ActionSourceValid(Source) then
    Exit;
  Result := FindActionBySource(Registry, Source, Identifier);
end;
function ActionRegistryFindShortcut(
  const Registry: TActionRegistry;
  Key, Modifiers: LongInt
): LongInt;
var
  I: LongInt;
begin
  Result := -1;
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
  out Error: TActionError
): Boolean;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений л╕чильник ре╓стру д╕й';
    Exit(False);
  end;
  if not ActionFieldsValid(Action, Error) then
    Exit(False);
  if FindActionBySource(Registry, Action.Source, Action.Identifier) >= 0 then
  begin
    Error := 'повторний ╕дентиф╕катор д╕╖ у джерел╕: ' + Action.Identifier;
    Exit(False);
  end;
  if Action.Shortcut.Present and
     (ActionRegistryFindShortcut(Registry, Action.Shortcut.Key, Action.Shortcut.Modifiers) >= 0) then
  begin
    Error := 'клав╕ша вже належить ╕нш╕й д╕╖: ' + Action.Identifier;
    Exit(False);
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := 'ре╓стр д╕й заповнений';
    Exit(False);
  end;
  Registry.Items[Registry.Count] := Action;
  Inc(Registry.Count);
  Result := True;
end;

function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
var
  UnownedAction: TActionSpec;
begin
  UnownedAction := Action;
  UnownedAction.Source.Kind := askUnowned;
  UnownedAction.Source.Identifier := '';
  Result := ActionRegistryRegisterCore(Registry, UnownedAction, Error);
end;

function ActionRegistryRegisterFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
var
  OwnedAction: TActionSpec;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело д╕╖';
    Exit(False);
  end;
  OwnedAction := Action;
  OwnedAction.Source := Source;
  Result := ActionRegistryRegisterCore(Registry, OwnedAction, Error);
end;

function ActionRegistrySourceAt(
  const Registry: TActionRegistry;
  ActionIndex: LongInt;
  out Source: TActionSource
): Boolean;
begin
  Source.Kind := askUnowned;
  Source.Identifier := '';
  Result := False;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     (ActionIndex < 0) or (ActionIndex >= Registry.Count) then
    Exit;
  if not ActionSourceValid(Registry.Items[ActionIndex].Source) then
    Exit;
  Source := Registry.Items[ActionIndex].Source;
  Result := True;
end;

function ActionHasContext(
  const Action: TActionSpec;
  Context: TActionContext
): Boolean;
begin
  Result := Context in Action.Contexts;
end;

function ActionRegistryContextCount(
  const Registry: TActionRegistry;
  Context: TActionContext
): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
    if ActionHasContext(Registry.Items[I], Context) then
      Inc(Result);
end;

function ActionRegistryContextAt(
  const Registry: TActionRegistry;
  Context: TActionContext;
  VisibleIndex: LongInt;
  out ActionIndex: LongInt
): Boolean;
var
  I, Seen: LongInt;
begin
  Result := False;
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
  Result := (Action.Availability = aaEnabled) and ActionHasContext(Action, Context);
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
  Result := 0;
end;

function ActionRegistrySetStateAt(
  var Registry: TActionRegistry;
  Index: LongInt;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;
begin
  Error := '';
  if (Registry.Count < 0) or (Registry.Count > ActionMax) or
     (Index < 0) or (Index >= Registry.Count) then
  begin
    Error := '╕ндекс д╕╖ поза ре╓стром';
    Exit(False);
  end;
  case Availability of
    aaEnabled:
      if DisabledReason <> '' then
      begin
        Error := 'доступна д╕я не може мати причину вимкнення';
        Exit(False);
      end;
    aaDisabled:
      if DisabledReason = '' then
      begin
        Error := 'вимкнена д╕я потребу╓ пояснення';
        Exit(False);
      end;
  else
    Error := 'нев╕домий стан д╕╖';
    Exit(False);
  end;
  Registry.Items[Index].Availability := Availability;
  Registry.Items[Index].DisabledReason := DisabledReason;
  Registry.Items[Index].Checked := Checked;
  Result := True;
end;

function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;
var
  I: LongInt;
begin
  Error := '';
  I := -1;
  if (Registry.Count >= 0) and (Registry.Count <= ActionMax) then
    for I := 0 to Registry.Count - 1 do
      if (Registry.Items[I].Identifier = Identifier) and
         (Registry.Items[I].Source.Kind = askUnowned) then
        Break;
  if (I < 0) or (I >= Registry.Count) then
  begin
    Error := 'нев╕дома д╕я без власника: ' + Identifier;
    Exit(False);
  end;
  if Registry.Items[I].Source.Kind <> askUnowned then
  begin
    Error := 'для д╕╖ з власником потр╕бне оновлення в╕д джерела';
    Exit(False);
  end;
  Result := ActionRegistrySetStateAt(Registry, I, Availability,
    DisabledReason, Checked, Error);
end;

function ActionRegistrySetStateFromSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;
var
  I: LongInt;
begin
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело д╕╖';
    Exit(False);
  end;
  I := ActionRegistryFindIdFromSource(Registry, Source, Identifier);
  if I < 0 then
  begin
    Error := 'нев╕дома д╕я цього джерела: ' + Identifier;
    Exit(False);
  end;
  if not ActionSourceEqual(Registry.Items[I].Source, Source) then
  begin
    Error := 'джерело не волод╕╓ д╕╓ю: ' + Identifier;
    Exit(False);
  end;
  Result := ActionRegistrySetStateAt(Registry, I, Availability,
    DisabledReason, Checked, Error);
end;

function ActionRegistryRemoveSource(
  var Registry: TActionRegistry;
  const Source: TActionSource;
  out Removed: LongInt;
  out Error: TActionError
): Boolean;
var
  ReadIndex, WriteIndex, I: LongInt;
begin
  Removed := 0;
  Error := '';
  if not ActionSourceValid(Source) then
  begin
    Error := 'некоректне джерело д╕╖';
    Exit(False);
  end;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := 'пошкоджений л╕чильник ре╓стру д╕й';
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
  Result := True;
end;

end.
