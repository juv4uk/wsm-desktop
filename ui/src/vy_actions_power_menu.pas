{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сп╕льна power-група для в╕кон, як╕ ще не мають власно╖ системно╖ секц╕╖.
  Це лише подання модел╕ vy_actions_system: до реального power-backend
  обидва пункти видим╕, але disabled. Н╕якого другого меню чи executor-а.
}
unit vy_actions_power_menu;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_wm, vy_actions, vy_actions_system;

{ Дода╓ системн╕ пункти в "Файл". Спочатку перев╕ря╓ всю м╕стк╕сть ╕ модель,
  тому при в╕дмов╕ меню залиша╓ться незм╕неним. }
function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;

implementation

function ShortReason(const Action: TActionSpec): TActionReason;
begin
  if Action.DisabledReason = ReasonNoKernel then
    Result := 'Нема╓ ядра'
  else
    Result := 'Потр╕бне ядро';
end;

function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;
var
  Specs: TSystemActionSpecs;
  Action: TActionSpec;
  I, Existing, Required: LongInt;
begin
  Result := False;
  Error := '';

  if (App < 0) or (App >= AppMax) then
  begin
    Error := 'нев╕домий AppId для системного меню';
    Exit;
  end;

  Existing := Wm.Apps[App].MenuCount[0];
  if (Existing < 0) or (Existing > MenuItemMax) then
  begin
    Error := 'пошкоджена к╕льк╕сть пункт╕в меню "Файл"';
    Exit;
  end;

  if not BuildSystemActionSpecs(Capability, Specs, Error) then
    Exit;

  { До реального виконавця не можна показати жодну power-д╕ю активною. }
  for I := Low(Specs) to High(Specs) do
    if Specs[I].Availability <> aaDisabled then
    begin
      Error := 'power-backend не п╕дключено; системн╕ д╕╖ мають лишатися disabled';
      Exit;
    end;

  Required := Length(Specs);
  if Existing > 0 then
    Inc(Required);
  if Existing > MenuItemMax - Required then
  begin
    Error := 'у меню "Файл" нема╓ м╕сця для системних power-д╕й';
    Exit;
  end;

  if (Existing > 0) and
     not WmAppAddItem(Wm, App, 0, '-', '', MiSeparator) then
  begin
    Error := 'не вдалося додати розд╕лювач системних д╕й';
    Exit;
  end;

  for I := Low(Specs) to High(Specs) do
  begin
    Action := Specs[I];
    if not WmAppAddItem(Wm, App, 0, Action.Caption,
      ShortReason(Action), MiDisabled) then
    begin
      Error := 'не вдалося додати системну д╕ю: ' + Action.Identifier;
      Exit;
    end;
  end;

  Result := True;
end;
end.
