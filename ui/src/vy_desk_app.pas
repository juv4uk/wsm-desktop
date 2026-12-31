{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Стіл": застосунок, у якому живуть системні дії (#1817).

  Застосунок не малює власного меню й не керує живленням: обидві дії він бере
  з vy_actions_system і показує їх так, як їх бачить людина. У хост-режимі
  (власного ядра немає) дії лишаються в меню, але вимкнені з причиною -
  ховати їх не можна, інакше людина не знатиме, що вони існують.

  Виконавець живлення належить шару vy_os: доступна дія фіксує намір
  (DeskLastRequest), делегує команду OsPowerExecute і показує збережену
  відповідь у вікні. Саме вимкнення й перезавантаження через порт 0x64 та
  ACPI - відповідальність ядрового hook, не цього модуля.
}
unit vy_desk_app;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions, vy_actions_system;

const
  DeskName = 'Стіл';
  DeskMenu = 'Система';

{ Capability надходить із уже встановленого OS boundary; без hook це нулі. }
function DeskHostCapability: TPowerCapability;

{ Заводить застосунок столу й реєструє в ньому обидві системні дії.
  Повторний виклик нічого не робить і повертає той самий номер.
  -1 означає, що застосунок не став; причина в DeskError. }
function DeskRegister(const Capability: TPowerCapability): LongInt;

{ Переоцінює доступність обох дій, коли можливості живлення стали відомі
  (ядро завантажилось або його немає). Стан у меню оновлюється сам. }
function DeskApplyCapability(const Capability: TPowerCapability): Boolean;

function DeskApp: LongInt;
{ Дії в реєстрі застосунку: обидві системні, вимкнені не зникають. }
function DeskActionCount: LongInt;
function DeskActionIndex(const Id: string): LongInt;
function DeskAction(const Id: string; var Action: TActionSpec): Boolean;
{ Номер останньої доступної дії, яку людина натиснула; -1 якщо жодної. }
function DeskLastRequest: LongInt;
{ Повідомлення останньої спроби живлення, включно з відмовою виконавця. }
function DeskLastPowerMessage: string;
function DeskError: string;

implementation

uses
  vy_cells, vy_app, vy_layout, vy_os;

const
  DeskCols = 60;
  DeskRows = 10;
  KeyboardSourceId = 'input.keyboard';
  KeyboardActionNextLayout = 'keyboard.layout.next';

var
  Me: LongInt = -1;
  Err: string[ActionErrorMax] = '';
  LastRequest: LongInt = -1;
  LastPowerMessage: string[ActionErrorMax] = '';
  PowerSource: TActionSource;
  PowerSourceReady: Boolean = False;
  KeyboardSource: TActionSource;

function DeskHostCapability: TPowerCapability;
var
  OsCapability: TOsPowerCapability;
begin
  OsCapability := OsPowerCapability;
  DeskHostCapability.CanShutdown := OsCapability.CanShutdown;
  DeskHostCapability.CanReboot := OsCapability.CanReboot;
end;

function DeskError: string;
begin
  DeskError := Err;
end;

function DeskApp: LongInt;
begin
  DeskApp := Me;
end;

function DeskLastRequest: LongInt;
begin
  DeskLastRequest := LastRequest;
end;

function DeskLastPowerMessage: string;
begin
  DeskLastPowerMessage := LastPowerMessage;
end;

function DeskFind(const Id: string): LongInt;
begin
  DeskFind := AppActionFind(Me, Id);
end;

function DeskActionIndex(const Id: string): LongInt;
begin
  DeskActionIndex := DeskFind(Id);
end;

function DeskActionCount: LongInt;
begin
  DeskActionCount := AppActionCount(Me);
  if DeskActionCount < 0 then
    DeskActionCount := 0;
end;

function DeskAction(const Id: string; var Action: TActionSpec): Boolean;
var
  I: LongInt;
begin
  Action := Default(TActionSpec);
  I := DeskFind(Id);
  DeskAction := AppActionAt(Me, I, Action);
end;

{ Один рядок стану: доступно або недоступно з причиною під ним. }
procedure DrawAction(var G: TCellGrid; Row: LongInt; const Id: string);
var
  Action: TActionSpec;
  I: LongInt;
begin
  I := DeskFind(Id);
  if (I < 0) or not AppActionAt(Me, I, Action) then
  begin
    GridText(G, 2, Row, Id + ': немає в реєстрі', AttrDim);
    Exit;
  end;
  if Action.Availability = aaEnabled then
    GridText(G, 2, Row, Action.Caption + ': доступно', 0)
  else
  begin
    GridText(G, 2, Row, Action.Caption + ': недоступно', AttrDim);
    GridText(G, 4, Row + 1, 'причина: ' + Action.DisabledReason, AttrDim);
  end;
end;

procedure Draw(var G: TCellGrid);
var
  Action: TActionSpec;
begin
  GridClear(G);
  GridText(G, 2, 1, 'Стіл: системні дії', AttrBold);
  GridText(G, 2, 2, 'Розкладка клавіатури: ' + LayoutName(LayoutCur), AttrDim);
  DrawAction(G, 3, SystemActionShutdown);
  DrawAction(G, 6, SystemActionReboot);
  if LastPowerMessage <> '' then
    GridText(G, 2, 9, 'Живлення: ' + LastPowerMessage, AttrDim)
  else if (LastRequest < 0) or not AppActionAt(Me, LastRequest, Action) then
    GridText(G, 2, 9, 'Намір: -', AttrDim)
  else
    GridText(G, 2, 9, 'Намір: ' + Action.Caption, AttrDim);
end;

{ Обробники лише фіксують намір: виконавця в ядрі ще немає, і вдавати,
  що дія вже виконується, не можна. }
procedure RequestShutdown;
begin
  LastRequest := DeskFind(SystemActionShutdown);
end;

procedure RequestReboot;
begin
  LastRequest := DeskFind(SystemActionReboot);
end;

function DeskApplyCapability(const Capability: TPowerCapability): Boolean;
var
  Action: TActionAvailability;
  RegErr: TActionReason;
  Error: TActionError;
begin
  DeskApplyCapability := False;
  if Me < 0 then
  begin
    Err := 'застосунок столу не зареєстровано';
    Exit;
  end;
  if not PowerSourceReady then
  begin
    Err := 'джерело kernel.power не під''єднано';
    Exit;
  end;
  if Capability.CanShutdown then
    RegErr := ''
  else
    RegErr := SystemActionsReason(Capability);
  if Capability.CanShutdown then
    Action := aaEnabled
  else
    Action := aaDisabled;
  if not AppKronaSetActionState(PowerSource, SystemActionShutdown,
    Action, RegErr, False, Error) then
  begin
    Err := 'не вдалося оновити стан вимкнення: ' + Error;
    Exit;
  end;
  if Capability.CanReboot then
    Action := aaEnabled
  else
    Action := aaDisabled;
  if Capability.CanReboot then
    RegErr := ''
  else
    RegErr := SystemActionsReason(Capability);
  if not AppKronaSetActionState(PowerSource, SystemActionReboot,
    Action, RegErr, False, Error) then
  begin
    Err := 'не вдалося оновити стан перезавантаження: ' + Error;
    Exit;
  end;
  DeskApplyCapability := True;
end;

function ExecuteDeskPower(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  LocalIndex: LongInt;
  PowerAction: TOsPowerAction;
  Message: string;
begin
  ExecuteDeskPower := False;
  if (OwnerContext <> Me) or not AppKronaReadAction(ActionIndex, Action) or
     not ActionSourceEqual(Action.Source, PowerSource) then
    Exit;
  LocalIndex := AppActionFind(Me, Action.Identifier);
  if LocalIndex < 0 then
    Exit;
  if Action.Availability <> aaEnabled then
    Exit;
  if Action.Identifier = SystemActionShutdown then
    PowerAction := osPowerShutdown
  else if Action.Identifier = SystemActionReboot then
    PowerAction := osPowerReboot
  else
    Exit;
  LastRequest := LocalIndex;
  ExecuteDeskPower := OsPowerExecute(PowerAction, Message);
  LastPowerMessage := Message;
end;

function ExecuteKeyboardAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  ExecuteKeyboardAction := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     not ActionSourceEqual(Action.Source, KeyboardSource) or
     (Action.Identifier <> KeyboardActionNextLayout) then
    Exit;
  LayoutToggle;
  ExecuteKeyboardAction := True;
end;

function RegisterKeyboardSource: Boolean;
var
  Spec: TActionSpec;
  Source: TActionSource;
  RegErr: TActionError;
begin
  RegisterKeyboardSource := False;
  if not ActionSourceCreate(askDevice, KeyboardSourceId, Source, RegErr) then
  begin
    Err := 'джерело клавіатури некоректне: ' + RegErr;
    Exit;
  end;
  Spec := Default(TActionSpec);
  Spec.Identifier := KeyboardActionNextLayout;
  Spec.Caption := 'Наступна розкладка';
  Spec.Availability := aaEnabled;
  Spec.Group := 'input';
  Spec.Order := 10;
  Spec.Contexts := [acDesk, acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteKeyboardAction, RegErr) then
  begin
    Err := 'дію клавіатури не під''єднано до Крони: ' + RegErr;
    Exit;
  end;
  KeyboardSource := Source;
  if not AppAddSource(Me, KeyboardSource) then
  begin
    Err := 'дію клавіатури не додано до проєкції Столу';
    Exit;
  end;
  if not AppActionBind(Me, KeyboardActionNextLayout, 'Клавіатура', nil) then
  begin
    Err := AppError;
    Exit;
  end;
  RegisterKeyboardSource := True;
end;

function DeskRegister(const Capability: TPowerCapability): LongInt;
var
  Specs: TSystemActionSpecs;
  Source: TActionSource;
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
  if not ActionSourceCreate(askKernel, SystemActionSourceId, Source, RegErr) then
  begin
    Err := 'джерело живлення некоректне: ' + RegErr;
    Exit(-1);
  end;
  if not BuildSystemActionSpecs(Capability, Specs, RegErr) then
  begin
    Err := 'системні дії не стали: ' + RegErr;
    Exit(-1);
  end;
  if not AppKronaConnectSource(Source, Specs, Me, @ExecuteDeskPower, RegErr) then
  begin
    Err := 'джерело kernel.power не під''єдналося до Крони: ' + RegErr;
    Exit(-1);
  end;
  PowerSource := Source;
  PowerSourceReady := True;
  if not AppAddSource(Me, PowerSource) then
  begin
    Err := 'дії kernel.power не додалися до проєкції Столу';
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
  if not RegisterKeyboardSource then
    Exit(-1);
  DeskRegister := Me;
end;

end.
