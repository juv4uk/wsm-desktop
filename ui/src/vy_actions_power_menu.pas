{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільна power-група для вікон, які ще не мають власної системної секції.
  Це лише подання моделі vy_actions_system: до реального power-backend
  обидва пункти видимі, але disabled. Ніякого другого меню чи executor-а.
}
unit vy_actions_power_menu;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_wm, vy_actions, vy_actions_system, vy_wm_menu;

{ Додає системні пункти в "Файл". Спочатку перевіряє всю місткість і модель,
  тому при відмові меню залишається незміненим. }
function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; var Error: TActionError): Boolean;

implementation

function ShortReason(const Action: TActionSpec): TActionReason;
begin
  if Action.DisabledReason = ReasonNoKernel then
    ShortReason := 'Немає ядра'
  else
    ShortReason := 'Потрібне ядро';
end;

function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; var Error: TActionError): Boolean;
var
  Specs: TSystemActionSpecs;
  Action: TActionSpec;
  I, Existing, Required: LongInt;
begin
  AppendSystemPowerActions := False;
  Error := '';

  if (App < 0) or (App >= AppMax) then
  begin
    Error := 'невідомий AppId для системного меню';
    Exit;
  end;

  Existing := Wm.Apps[App].MenuCount[0];
  if (Existing < 0) or (Existing > MenuItemMax) then
  begin
    Error := 'пошкоджена кількість пунктів меню "Файл"';
    Exit;
  end;

  if not BuildSystemActionSpecs(Capability, Specs, Error) then
    Exit;

  { До реального виконавця не можна показати жодну power-дію активною. }
  for I := Low(Specs) to High(Specs) do
    if Specs[I].Availability <> aaDisabled then
    begin
      Error := 'power-backend не підключено; системні дії мають лишатися disabled';
      Exit;
    end;

  Required := Length(Specs);
  if Existing > 0 then
    Inc(Required);
  if Existing > MenuItemMax - Required then
  begin
    Error := 'у меню "Файл" немає місця для системних power-дій';
    Exit;
  end;

  if (Existing > 0) and
     not WmAppAddItem(Wm, App, 0, '-', '', MiSeparator) then
  begin
    Error := 'не вдалося додати розділювач системних дій';
    Exit;
  end;

  for I := Low(Specs) to High(Specs) do
  begin
    Action := Specs[I];
    if not WmAppAddItem(Wm, App, 0, Action.Caption,
      ShortReason(Action), MiDisabled) then
    begin
      Error := 'не вдалося додати системну дію: ' + Action.Identifier;
      Exit;
    end;
  end;

  AppendSystemPowerActions := True;
end;
end.
