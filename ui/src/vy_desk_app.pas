{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Ст╕л": застосунок, у якому живуть системн╕ д╕╖ (#1817).

  Застосунок не малю╓ власного меню й не керу╓ живленням: обидв╕ д╕╖ в╕н бере
  з vy_actions_system ╕ показу╓ ╖х так, як ╖х бачить людина. У хост-режим╕
  (власного ядра нема╓) д╕╖ лишаються в меню, але вимкнен╕ з причиною -
  ховати ╖х не можна, ╕накше людина не знатиме, що вони ╕снують.

  Виконавця в ядр╕ ще нема╓: натиснута доступна д╕я лише ф╕ксу╓ нам╕р
  (DeskLastRequest) ╕ показу╓ його у в╕кн╕. Саме вимкнення й перезавантаження
  через порт 0x64 та ACPI - окрема робота, не цей модуль.
}
unit vy_desk_app;

{$mode objfpc}{$H+}

interface

uses
  vy_actions, vy_actions_system;

const
  DeskName = #$F3#$D4#$A6#$CC'';
  DeskMenu = #$F3#$C9#$D3#$D4#$C5#$CD#$C1'';

{ Хост-режим: власного ядра нема╓, тож н╕ вимкнути, н╕ перезавантажити не можна. }
function DeskHostCapability: TPowerCapability;

{ Заводить застосунок столу й ре╓стру╓ в ньому обидв╕ системн╕ д╕╖.
  Повторний виклик н╕чого не робить ╕ поверта╓ той самий номер.
  -1 означа╓, що застосунок не став; причина в DeskError. }
function DeskRegister(const Capability: TPowerCapability): LongInt;

{ Переоц╕ню╓ доступн╕сть обох д╕й, коли можливост╕ живлення стали в╕дом╕
  (ядро завантажилось або його нема╓). Стан у меню оновлю╓ться сам. }
function DeskApplyCapability(const Capability: TPowerCapability): Boolean;

function DeskApp: LongInt;
{ Д╕╖ в ре╓стр╕ застосунку: обидв╕ системн╕, вимкнен╕ не зникають. }
function DeskActionCount: LongInt;
function DeskActionIndex(const Id: string): LongInt;
function DeskAction(const Id: string; out Action: TActionSpec): Boolean;
{ Номер останньо╖ доступно╖ д╕╖, яку людина натиснула; -1 якщо жодно╖. }
function DeskLastRequest: LongInt;
function DeskError: string;

implementation

uses
  vy_cells, vy_app, vy_layout;

const
  DeskCols = 60;
  DeskRows = 10;
  KeyboardSourceId = 'input.keyboard';
  KeyboardActionNextLayout = 'keyboard.layout.next';

var
  Me: LongInt = -1;
  Err: string[ActionErrorMax] = '';
  LastRequest: LongInt = -1;
  PowerSource: TActionSource;
  PowerSourceReady: Boolean = False;
  KeyboardSource: TActionSource;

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

function DeskFind(const Id: string): LongInt;
begin
  Result := AppActionFind(Me, Id);
end;

function DeskActionIndex(const Id: string): LongInt;
begin
  Result := DeskFind(Id);
end;

function DeskActionCount: LongInt;
begin
  Result := AppActionCount(Me);
  if Result < 0 then
    Result := 0;
end;

function DeskAction(const Id: string; out Action: TActionSpec): Boolean;
var
  I: LongInt;
begin
  Action := Default(TActionSpec);
  I := DeskFind(Id);
  Result := AppActionAt(Me, I, Action);
end;

{ Один рядок стану: доступно або недоступно з причиною п╕д ним. }
procedure DrawAction(var G: TCellGrid; Row: LongInt; const Id: string);
var
  Action: TActionSpec;
  I: LongInt;
begin
  I := DeskFind(Id);
  if (I < 0) or not AppActionAt(Me, I, Action) then
  begin
    GridText(G, 2, Row, Id + ': '#$CE#$C5#$CD#$C1#$A4' '#$D7' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'', AttrDim);
    Exit;
  end;
  if Action.Availability = aaEnabled then
    GridText(G, 2, Row, Action.Caption + ': '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF'', 0)
  else
  begin
    GridText(G, 2, Row, Action.Caption + ': '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF'', AttrDim);
    GridText(G, 4, Row + 1, #$D0#$D2#$C9#$DE#$C9#$CE#$C1': ' + Action.DisabledReason, AttrDim);
  end;
end;

procedure Draw(var G: TCellGrid);
var
  Action: TActionSpec;
begin
  GridClear(G);
  GridText(G, 2, 1, #$F3#$D4#$A6#$CC': '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7'', AttrBold);
  GridText(G, 2, 2, #$F2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9': ' + LayoutName(LayoutCur), AttrDim);
  DrawAction(G, 3, SystemActionShutdown);
  DrawAction(G, 6, SystemActionReboot);
  if (LastRequest < 0) or not AppActionAt(Me, LastRequest, Action) then
    GridText(G, 2, 9, #$EE#$C1#$CD#$A6#$D2': -', AttrDim)
  else
    GridText(G, 2, 9, #$EE#$C1#$CD#$A6#$D2': ' + Action.Caption, AttrDim);
end;

{ Обробники лише ф╕ксують нам╕р: виконавця в ядр╕ ще нема╓, ╕ вдавати,
  що д╕я вже викону╓ться, не можна. }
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
  Result := False;
  if Me < 0 then
  begin
    Err := #$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CF#$CB' '#$D3#$D4#$CF#$CC#$D5' '#$CE#$C5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF'';
    Exit;
  end;
  if not PowerSourceReady then
  begin
    Err := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' kernel.power '#$CE#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CF'';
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
    Err := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$CF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1': ' + Error;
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
    Err := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$CF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$D1': ' + Error;
    Exit;
  end;
  Result := True;
end;

function ExecuteDeskPower(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  LocalIndex: LongInt;
begin
  Result := False;
  if (OwnerContext <> Me) or not AppKronaReadAction(ActionIndex, Action) or
     not ActionSourceEqual(Action.Source, PowerSource) then
    Exit;
  LocalIndex := AppActionFind(Me, Action.Identifier);
  if LocalIndex < 0 then
    Exit;
  LastRequest := LocalIndex;
  Result := True;
end;

function ExecuteKeyboardAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  Result := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     not ActionSourceEqual(Action.Source, KeyboardSource) or
     (Action.Identifier <> KeyboardActionNextLayout) then
    Exit;
  LayoutToggle;
  Result := True;
end;

function RegisterKeyboardSource: Boolean;
var
  Spec: TActionSpec;
  Source: TActionSource;
  RegErr: TActionError;
begin
  Result := False;
  if not ActionSourceCreate(askDevice, KeyboardSourceId, Source, RegErr) then
  begin
    Err := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5': ' + RegErr;
    Exit;
  end;
  Spec := Default(TActionSpec);
  Spec.Identifier := KeyboardActionNextLayout;
  Spec.Caption := #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'';
  Spec.Availability := aaEnabled;
  Spec.Group := 'input';
  Spec.Order := 10;
  Spec.Contexts := [acDesk, acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteKeyboardAction, RegErr) then
  begin
    Err := #$C4#$A6#$C0' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9' '#$CE#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CE#$CF' '#$C4#$CF' '#$EB#$D2#$CF#$CE#$C9': ' + RegErr;
    Exit;
  end;
  KeyboardSource := Source;
  if not AppAddSource(Me, KeyboardSource) then
  begin
    Err := #$C4#$A6#$C0' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$CE#$CF' '#$C4#$CF' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$F3#$D4#$CF#$CC#$D5'';
    Exit;
  end;
  if not AppActionBind(Me, KeyboardActionNextLayout, #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'', nil) then
  begin
    Err := AppError;
    Exit;
  end;
  Result := True;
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
    Err := #$CB#$C1#$D2#$CB#$C1#$D3' '#$CE#$C5' '#$DA#$C1#$D7#$A6#$D7' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CF#$CB' '#$D3#$D4#$CF#$CC#$D5': ' + AppError;
    Exit(-1);
  end;
  if not ActionSourceCreate(askKernel, SystemActionSourceId, Source, RegErr) then
  begin
    Err := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D6#$C9#$D7#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5': ' + RegErr;
    Exit(-1);
  end;
  if not BuildSystemActionSpecs(Capability, Specs, RegErr) then
  begin
    Err := #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' '#$CE#$C5' '#$D3#$D4#$C1#$CC#$C9': ' + RegErr;
    Exit(-1);
  end;
  if not AppKronaConnectSource(Source, Specs, Me, @ExecuteDeskPower, RegErr) then
  begin
    Err := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' kernel.power '#$CE#$C5' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$CC#$CF#$D3#$D1' '#$C4#$CF' '#$EB#$D2#$CF#$CE#$C9': ' + RegErr;
    Exit(-1);
  end;
  PowerSource := Source;
  PowerSourceReady := True;
  if not AppAddSource(Me, PowerSource) then
  begin
    Err := #$C4#$A6#$A7' kernel.power '#$CE#$C5' '#$C4#$CF#$C4#$C1#$CC#$C9#$D3#$D1' '#$C4#$CF' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$F3#$D4#$CF#$CC#$D5'';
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
  Result := Me;
end;

end.
