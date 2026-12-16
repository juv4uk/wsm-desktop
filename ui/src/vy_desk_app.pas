{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  «Стіл»: застосунок, у якому живуть системні дії (#1817).

  Застосунок не малює власного меню й не керує живленням: обидві дії він бере
  з vy_actions_system і показує їх так, як їх бачить людина. У хост-режимі
  (власного ядра немає) дії лишаються в меню, але вимкнені з причиною —
  ховати їх не можна, інакше людина не знатиме, що вони існують.

  Виконавця в ядрі ще немає: натиснута доступна дія лише фіксує намір
  (DeskLastRequest) і показує його у вікні. Саме вимкнення й перезавантаження
  через порт 0x64 та ACPI — окрема робота, не цей модуль.
}
unit vy_desk_app;

{$mode objfpc}{$H+}

interface

uses
  vy_actions, vy_actions_system;

const
  DeskName = 'Стіл';
  DeskMenu = 'Система';

{ Хост-режим: власного ядра немає, тож ні вимкнути, ні перезавантажити не можна. }
function DeskHostCapability: TPowerCapability;

{ Заводить застосунок столу й реєструє в ньому обидві системні дії.
  Повторний виклик нічого не робить і повертає той самий номер.
  -1 означає, що застосунок не став; причина в DeskError. }
function DeskRegister(const Capability: TPowerCapability): LongInt;

{ Переоцінює доступність обох дій, коли можливості живлення стали відомі
  (ядро завантажилось або його немає). Стан у меню оновлюється сам. }
function DeskApplyCapability(const Capability: TPowerCapability): Boolean;

{ Підтвердження небезпечної дії.

  Вимкнути чи перезавантажити одним натисканням — надто легко
  зробити випадково. Тому дія виконується лише тоді, коли її
  попросили ДВІЧІ поспіль ту саму. }

type
  TDeskConfirm = (
    dcNone,        { нічого не просили }
    dcNeedsConfirm,{ перший раз: показати «натисніть ще раз» }
    dcReady        { другий раз поспіль: виконувати }
  );

{ Чиста функція: жодного стану, легко перевірити селфтестом. }
function DeskConfirmStep(PrevRequest, NewRequest: LongInt): TDeskConfirm;

function DeskApp: LongInt;
{ Дії в реєстрі застосунку: обидві системні, вимкнені не зникають. }
function DeskActionCount: LongInt;
function DeskActionIndex(const Id: string): LongInt;
function DeskAction(const Id: string; out Action: TActionSpec): Boolean;
{ Номер останньої доступної дії, яку людина натиснула; -1 якщо жодної. }
function DeskLastRequest: LongInt;

{ Чи дію вже підтверджено другим натисканням. -1 — ні. }
function DeskConfirmedRequest: LongInt;
function DeskError: string;

implementation

uses
  vy_cells, vy_app;

const
  DeskCols = 60;
  DeskRows = 10;

var
  Me: LongInt = -1;
  Err: string[ActionErrorMax] = '';
  LastRequest: LongInt = -1;
  { Дія, підтверджена другим натисканням. -1 — ще не підтверджено. }
  ConfirmedRequest: LongInt = -1;

function DeskHostCapability: TPowerCapability;
begin
  Result.CanShutdown := False;
  Result.CanReboot := False;
end;

function DeskError: string;
begin
  Result := Err;
end;

function DeskApp: LongInt;
begin
  Result := Me;
end;

function DeskLastRequest: LongInt;
begin
  Result := LastRequest;
end;

function DeskConfirmedRequest: LongInt;
begin
  Result := ConfirmedRequest;
end;

function DeskFind(const Id: string): LongInt;
var
  R: PActionRegistry;
begin
  Result := -1;
  R := AppActionRegistry(Me);
  if R = nil then
    Exit;
  Result := ActionRegistryFindId(R^, Id);
end;

function DeskActionIndex(const Id: string): LongInt;
begin
  Result := DeskFind(Id);
end;

function DeskActionCount: LongInt;
var
  R: PActionRegistry;
begin
  Result := 0;
  R := AppActionRegistry(Me);
  if R <> nil then
    Result := R^.Count;
end;

function DeskAction(const Id: string; out Action: TActionSpec): Boolean;
var
  I: LongInt;
  R: PActionRegistry;
begin
  Result := False;
  Action := Default(TActionSpec);
  I := DeskFind(Id);
  R := AppActionRegistry(Me);
  if (I < 0) or (R = nil) then
    Exit;
  Action := R^.Items[I];
  Result := True;
end;

{ Один рядок стану: доступно або недоступно з причиною під ним. }
procedure DrawAction(var G: TCellGrid; Row: LongInt; const Id: string);
var
  I: LongInt;
  R: PActionRegistry;
begin
  I := DeskFind(Id);
  R := AppActionRegistry(Me);
  if (I < 0) or (R = nil) then
  begin
    GridText(G, 2, Row, Id + ': немає в реєстрі', AttrDim);
    Exit;
  end;
  if R^.Items[I].Availability = aaEnabled then
    GridText(G, 2, Row, R^.Items[I].Caption + ': доступно', 0)
  else
  begin
    GridText(G, 2, Row, R^.Items[I].Caption + ': недоступно', AttrDim);
    GridText(G, 4, Row + 1, 'причина: ' + R^.Items[I].DisabledReason, AttrDim);
  end;
end;

procedure Draw(var G: TCellGrid);
var
  R: PActionRegistry;
begin
  GridClear(G);
  R := AppActionRegistry(Me);
  GridText(G, 2, 1, 'Стіл: системні дії', AttrBold);
  DrawAction(G, 3, SystemActionShutdown);
  DrawAction(G, 6, SystemActionReboot);
  if (LastRequest < 0) or (R = nil) or (LastRequest >= R^.Count) then
    GridText(G, 2, 9, 'Намір: —', AttrDim)
  else if ConfirmedRequest = LastRequest then
    { Підтверджено — друга дія поспіль по тій самій команді. }
    GridText(G, 2, 9, 'Намір: ' + R^.Items[LastRequest].Caption +
      ' — підтверджено', 0)
  else
    { Перше натискання: кажемо прямо, що потрібне друге. }
    GridText(G, 2, 9, 'Намір: ' + R^.Items[LastRequest].Caption +
      ' — натисніть ще раз', AttrDim);
end;

{ Обробники лише фіксують намір: виконавця в ядрі ще немає, і вдавати,
  що дія вже виконується, не можна. }
{ Підтвердження — другим натисканням тієї самої дії: перше показує
  «натисніть ще раз», друге ставить ConfirmedRequest. }
procedure RequestConfirmable(Index: LongInt);
begin
  case DeskConfirmStep(LastRequest, Index) of
    dcNone:
      begin
        LastRequest := -1;
        ConfirmedRequest := -1;
      end;
    dcNeedsConfirm:
      begin
        LastRequest := Index;
        ConfirmedRequest := -1;
      end;
    dcReady:
      ConfirmedRequest := Index;
  end;
end;

procedure RequestShutdown;
begin
  RequestConfirmable(DeskFind(SystemActionShutdown));
end;

procedure RequestReboot;
begin
  RequestConfirmable(DeskFind(SystemActionReboot));
end;

function DeskApplyCapability(const Capability: TPowerCapability): Boolean;
begin
  Result := False;
  if Me < 0 then
  begin
    Err := 'застосунок столу не зареєстровано';
    Exit;
  end;
  if not AppEnable(Me, SystemActionShutdown, Capability.CanShutdown,
    SystemActionsReason(Capability)) then
  begin
    Err := AppError;
    Exit;
  end;
  if not AppEnable(Me, SystemActionReboot, Capability.CanReboot,
    SystemActionsReason(Capability)) then
  begin
    Err := AppError;
    Exit;
  end;
  Result := True;
end;

function DeskRegister(const Capability: TPowerCapability): LongInt;
var
  R: PActionRegistry;
  RegErr: TActionError;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine(DeskName, DeskCols, DeskRows, @Draw);
  if Me < 0 then
  begin
    Err := 'каркас не завів застосунок столу: ' + AppError;
    Exit(-1);
  end;
  R := AppActionRegistry(Me);
  if R = nil then
  begin
    Err := 'каркас не дав реєстр дій застосунку';
    Exit(-1);
  end;
  { Реєстр застосунку щойно порожній (AppDefine викликав ActionRegistryInit),
    тому обидві дії стають у нього без повторів. }
  if not RegisterSystemActions(R^, Capability, RegErr) then
  begin
    Err := 'системні дії не стали: ' + RegErr;
    Exit(-1);
  end;
  if not AppActionBind(Me, SystemActionShutdown, DeskMenu, @RequestShutdown) then
  begin
    Err := AppError;
    Exit(-1);
  end;
  if not AppActionBind(Me, SystemActionReboot, DeskMenu, @RequestReboot) then
  begin
    Err := AppError;
    Exit(-1);
  end;
  Result := Me;
end;

function DeskConfirmStep(PrevRequest, NewRequest: LongInt): TDeskConfirm;
begin
  if NewRequest < 0 then
    Exit(dcNone);
  { Та сама дія вдруге поспіль — підтверджено. }
  if (PrevRequest >= 0) and (PrevRequest = NewRequest) then
    Exit(dcReady);
  Result := dcNeedsConfirm;
end;

end.
