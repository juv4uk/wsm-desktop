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

{$mode objfpc}{$H+}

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
    Error := #$C4#$A6#$D1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$C9' '#$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CF#$CD#$D5' '#$C4#$D6#$C5#$D2#$C5#$CC#$D5'';
    Exit(False);
  end;
  if (Length(Identifier) = 0) or (Length(Identifier) > ActionSourceIdentifierMax) or
     not ValidToken(Identifier) then
  begin
    Error := #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' ASCII lower-case token '#$C4#$CF' 31 '#$D3#$C9#$CD#$D7#$CF#$CC#$D5'';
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
    Error := #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' ASCII lower-case token';
    Exit(False);
  end;
  if Length(Action.Caption) = 0 then
  begin
    Error := #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$C4#$A6#$A7'';
    Exit(False);
  end;
  if not ValidToken(Action.Group) then
  begin
    Error := #$C7#$D2#$D5#$D0#$C1' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' ASCII lower-case token';
    Exit(False);
  end;
  if Action.Order < 0 then
  begin
    Error := #$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$C4#$A6#$A7' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$C2#$D5#$D4#$C9' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CD'';
    Exit(False);
  end;
  if Action.Contexts = [] then
  begin
    Error := #$C4#$A6#$D1' '#$CD#$C1#$A4' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$C9' '#$C8#$CF#$DE#$C1' '#$C2' '#$CF#$C4#$CE#$CF#$CD#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$D5'';
    Exit(False);
  end;
  case Action.Availability of
    aaEnabled:
      if Action.DisabledReason <> '' then
      begin
        Error := #$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$CD#$C1#$D4#$C9' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1'';
        Exit(False);
      end;
    aaDisabled:
      if Action.DisabledReason = '' then
      begin
        Error := #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1'';
        Exit(False);
      end;
  else
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$C4#$A6#$A7'';
    Exit(False);
  end;
  if Action.Shortcut.Present then
  begin
    if (Action.Shortcut.Key <= 0) or (Action.Shortcut.Modifiers < 0) then
    begin
      Error := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$D0#$C1#$D2#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'';
      Exit(False);
    end;
    if (Action.Shortcut.Modifiers and not ActionModifierMask) <> 0 then
    begin
      Error := #$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$A6' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9'';
      Exit(False);
    end;
  end
  else if (Action.Shortcut.Key <> 0) or (Action.Shortcut.Modifiers <> 0) then
  begin
    Error := #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$CD#$C1#$A4' '#$CD#$C1#$D4#$C9' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6' Key '#$A6' Modifiers';
    Exit(False);
  end;
  if (Action.Source.Kind = askUnowned) and (Action.Source.Identifier <> '') then
  begin
    Error := #$CE#$C5#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$CD#$C1#$D4#$C9' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'';
    Exit(False);
  end;
  if (Action.Source.Kind <> askUnowned) and not ActionSourceValid(Action.Source) then
  begin
    Error := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$C4#$A6#$A7'';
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
    Error := #$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5' '#$C4#$A6#$CA'';
    Exit(False);
  end;
  if not ActionFieldsValid(Action, Error) then
    Exit(False);
  if FindActionBySource(Registry, Action.Source, Action.Identifier) >= 0 then
  begin
    Error := #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$A6#$A7' '#$D5' '#$C4#$D6#$C5#$D2#$C5#$CC#$A6': ' + Action.Identifier;
    Exit(False);
  end;
  if Action.Shortcut.Present and
     (ActionRegistryFindShortcut(Registry, Action.Shortcut.Key, Action.Shortcut.Modifiers) >= 0) then
  begin
    Error := #$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$D6#$C5' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$A6#$CE#$DB#$A6#$CA' '#$C4#$A6#$A7': ' + Action.Identifier;
    Exit(False);
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := #$D2#$C5#$A4#$D3#$D4#$D2' '#$C4#$A6#$CA' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C9#$CA'';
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
    Error := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$A6#$A7'';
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
    Error := #$A6#$CE#$C4#$C5#$CB#$D3' '#$C4#$A6#$A7' '#$D0#$CF#$DA#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$CD'';
    Exit(False);
  end;
  case Availability of
    aaEnabled:
      if DisabledReason <> '' then
      begin
        Error := #$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$CD#$C1#$D4#$C9' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1'';
        Exit(False);
      end;
    aaDisabled:
      if DisabledReason = '' then
      begin
        Error := #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1'';
        Exit(False);
      end;
  else
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$C4#$A6#$A7'';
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
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1': ' + Identifier;
    Exit(False);
  end;
  if Registry.Items[I].Source.Kind <> askUnowned then
  begin
    Error := #$C4#$CC#$D1' '#$C4#$A6#$A7' '#$DA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$CF#$CD' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'';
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
    Error := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$A6#$A7'';
    Exit(False);
  end;
  I := ActionRegistryFindIdFromSource(Registry, Source, Identifier);
  if I < 0 then
  begin
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$C4#$A6#$D1' '#$C3#$D8#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1': ' + Identifier;
    Exit(False);
  end;
  if not ActionSourceEqual(Registry.Items[I].Source, Source) then
  begin
    Error := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$D7#$CF#$CC#$CF#$C4#$A6#$A4' '#$C4#$A6#$A4#$C0': ' + Identifier;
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
    Error := #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$A6#$A7'';
    Exit(False);
  end;
  if (Registry.Count < 0) or (Registry.Count > ActionMax) then
  begin
    Error := #$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5' '#$C4#$A6#$CA'';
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
