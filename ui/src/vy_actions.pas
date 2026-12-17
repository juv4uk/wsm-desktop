{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Чиста модель дій: одне оголошення для меню, клавіш і контекстних входів.

  Модуль навмисно не залежить від vy_wm, vy_star, vy_events, графіки,
  файлової системи чи SysUtils. Key і Modifiers — числові коди події;
  адаптери UI зіставляють їх із TEvent. Реєстр фіксований, без heap,
  щоб цей самий модуль збирався в ядрі.
}
unit vy_actions;

{$mode objfpc}{$H+}

interface

const
  ActionMax = 128;
  ActionIdentifierMax = 63;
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

  TActionAvailability = (aaEnabled, aaDisabled);

  TActionShortcut = record
    Present: Boolean;
    Key: LongInt;
    Modifiers: LongInt;
  end;

  TActionSpec = record
    Identifier: TActionIdentifier;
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

procedure ActionRegistryInit(var Registry: TActionRegistry);

{ Реєстрація атомарна: при відмові реєстр не змінюється. }
function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;

function ActionRegistryFindId(
  const Registry: TActionRegistry;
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

{ VisibleIndex — індекс серед дій заданого контексту; ActionIndex — індекс у реєстрі. }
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

{ Група, порядок, потім Identifier дають стабільне сортування без залежності від UI. }
function ActionCompareOrder(
  const Left, Right: TActionSpec
): LongInt;

{ Зміна стану не змінює ідентифікатор, клавішу, групу, порядок або контексти. }
function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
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

function ActionFieldsValid(
  const Action: TActionSpec;
  out Error: TActionError
): Boolean;
var
  AvailabilityCode: LongInt;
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
    Error := 'порядок дії не може бути від’ємним';
    Exit(False);
  end;
  if Action.Contexts = [] then
  begin
    Error := 'дія має належати хоча б одному контексту';
    Exit(False);
  end;
  AvailabilityCode := Ord(Action.Availability);
  case AvailabilityCode of
    Ord(aaEnabled):
      if Action.DisabledReason <> '' then
      begin
        Error := 'доступна дія не може мати причину вимкнення';
        Exit(False);
      end;
    Ord(aaDisabled):
      if Action.DisabledReason = '' then
      begin
        Error := 'вимкнена дія потребує пояснення';
        Exit(False);
      end;
  else
    Error := 'невідомий стан дії';
    Exit(False);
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
  Result := True;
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

function ActionRegistryRegister(
  var Registry: TActionRegistry;
  const Action: TActionSpec;
  out Error: TActionError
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
  if ActionRegistryFindId(Registry, Action.Identifier) >= 0 then
  begin
    Error := 'повторний ідентифікатор дії: ' + Action.Identifier;
    Exit(False);
  end;
  if Action.Shortcut.Present and
     (ActionRegistryFindShortcut(Registry, Action.Shortcut.Key, Action.Shortcut.Modifiers) >= 0) then
  begin
    Error := 'клавіша вже належить іншій дії: ' + Action.Identifier;
    Exit(False);
  end;
  if Registry.Count >= ActionMax then
  begin
    Error := 'реєстр дій заповнений';
    Exit(False);
  end;
  Registry.Items[Registry.Count] := Action;
  Inc(Registry.Count);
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

function ActionRegistrySetState(
  var Registry: TActionRegistry;
  const Identifier: string;
  Availability: TActionAvailability;
  const DisabledReason: string;
  Checked: Boolean;
  out Error: TActionError
): Boolean;
var
  I, AvailabilityCode: LongInt;
begin
  Error := '';
  I := ActionRegistryFindId(Registry, Identifier);
  if I < 0 then
  begin
    Error := 'невідома дія: ' + Identifier;
    Exit(False);
  end;
  AvailabilityCode := Ord(Availability);
  case AvailabilityCode of
    Ord(aaEnabled):
      if DisabledReason <> '' then
      begin
        Error := 'доступна дія не може мати причину вимкнення';
        Exit(False);
      end;
    Ord(aaDisabled):
      if DisabledReason = '' then
      begin
        Error := 'вимкнена дія потребує пояснення';
        Exit(False);
      end;
  else
    Error := 'невідомий стан дії';
    Exit(False);
  end;
  Registry.Items[I].Availability := Availability;
  Registry.Items[I].DisabledReason := DisabledReason;
  Registry.Items[I].Checked := Checked;
  Result := True;
end;

end.
