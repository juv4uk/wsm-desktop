{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільна power-група для вікон, які ще не мають власної системної секції.
  Це лише подання моделі vy_actions_system: до реального power-backend
  обидва пункти видимі, але disabled. Ніякого другого меню чи executor-а.
}
unit vy_actions_power_menu;

{$mode objfpc}{$H+}

interface

uses
  vy_wm, vy_actions, vy_actions_system;

{ Додає системні пункти в «Файл». Спочатку перевіряє всю місткість і модель,
  тому при відмові меню залишається незміненим. }
function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;

implementation

function ShortReason(const Action: TActionSpec): TActionReason;
begin
  if Action.DisabledReason = ReasonNoKernel then
    Result := 'Немає ядра'
  else
    Result := 'Потрібне ядро';
end;

function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;
var
  Registry: TActionRegistry;
  Action: TActionSpec;
  I, Existing, Required: LongInt;
begin
  Result := False;
  Error := '';

  if (App < 0) or (App >= AppMax) then
  begin
    Error := 'невідомий AppId для системного меню';
    Exit;
  end;

  Existing := Wm.Apps[App].MenuCount[0];
  if (Existing < 0) or (Existing > MenuItemMax) then
  begin
    Error := 'пошкоджена кількість пунктів меню «Файл»';
    Exit;
  end;

  ActionRegistryInit(Registry);
  if not RegisterSystemActions(Registry, Capability, Error) then
    Exit;
  if Registry.Count <> 2 then
  begin
    Error := 'модель системних дій має містити рівно дві power-дії';
    Exit;
  end;

  { До реального виконавця не можна показати жодну power-дію активною. }
  for I := 0 to Registry.Count - 1 do
    if Registry.Items[I].Availability <> aaDisabled then
    begin
      Error := 'power-backend не підключено; системні дії мають лишатися disabled';
      Exit;
    end;

  Required := Registry.Count;
  if Existing > 0 then
    Inc(Required); { відділяємо системну групу від команд програми }
  if Existing > MenuItemMax - Required then
  begin
    Error := 'у меню «Файл» немає місця для системних power-дій';
    Exit;
  end;

  if (Existing > 0) and
     not WmAppAddItem(Wm, App, 0, '-', '', MiSeparator) then
  begin
    Error := 'не вдалося додати розділювач системних дій';
    Exit;
  end;

  for I := 0 to Registry.Count - 1 do
  begin
    Action := Registry.Items[I];
    if not WmAppAddItem(Wm, App, 0, Action.Caption,
      ShortReason(Action), MiDisabled) then
    begin
      Error := 'не вдалося додати системну дію: ' + Action.Identifier;
      Exit;
    end;
  end;

  Result := True;
end;

end.
