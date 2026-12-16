{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Міст між декларативною моделлю дій і системною стрічкою меню.
  Система додає power-дії до меню столу та кожної програми через TAppMenu;
  програма не створює власних команд вимкнення чи перезавантаження.

  До появи реального, перевіреного power-backend доступні лише disabled
  записи. Наявність пункту в меню ніколи не означає, що команда виконується.
}
unit vy_actions_menu;

{$mode objfpc}{$H+}

interface

uses
  vy_wm, vy_actions, vy_actions_system;

{ Додає системні power-дії до меню «Файл» конкретної програми.
  Модель зберігає повну DisabledReason; Hint показує коротке пояснення.
  Fail-closed: не дозволяє позначити дію доступною без інтегрованого backend. }
function AppendSystemPowerActions(
  var Wm: TWm;
  App: LongInt;
  const Capability: TPowerCapability;
  out Error: TActionError
): Boolean;

implementation

function ShortReason(const Action: TActionSpec): string;
begin
  if Action.DisabledReason = ReasonNoKernel then
    Result := 'Немає ядра'
  else if Action.DisabledReason = ReasonHostMode then
    Result := 'Потрібне ядро'
  else
    Result := 'Недоступно';
end;

function AppendSystemPowerActions(
  var Wm: TWm;
  App: LongInt;
  const Capability: TPowerCapability;
  out Error: TActionError
): Boolean;
var
  Registry: TActionRegistry;
  I, Required, Existing: LongInt;
  Action: TActionSpec;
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

  { Power-команди ще не мають executor-а. Навіть capability=true не дає
    права показати їх як активні: відмова має бути до будь-якої зміни меню. }
  for I := 0 to Registry.Count - 1 do
    if Registry.Items[I].Availability <> aaDisabled then
    begin
      Error := 'power-backend не підключено; системні дії мають лишатися disabled';
      Exit;
    end;

  Required := Registry.Count;
  if Existing > 0 then
    Inc(Required); { риска перед системною групою }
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
