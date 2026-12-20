{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Системні дії: "÷имкнути" і "Перезавантажити".

  Оголошення дій для глобального меню від джерела ядра kernel.power. Контекст
  показу не визначає власника. Самого виконання тут немає -
  це модель: що показати, чи доступно і чому ні.

  Коли вимкнути нічим (хост-режим без власного ядра), дія лишається
  в меню, але позначена недоступною з причиною. Ховати її не можна:
  людина має бачити, що дія існує, і розуміти, чому вона сіра. }

unit vy_actions_system;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_actions;

const
  SystemActionShutdown = 'system.shutdown';
  SystemActionReboot = 'system.reboot';
  SystemActionSourceId = 'power';

  { Причини, чому дія недоступна. }
  ReasonHostMode = 'Хост-режим: вимкнути можна лише з власного ядра';
  ReasonNoKernel = 'Ядро не завантажене';

type
  TPowerCapability = record
    CanShutdown: Boolean;
    CanReboot: Boolean;
  end;

  TSystemActionSpecs = array[0..1] of TActionSpec;

{ Причина, чому дія недоступна, однакова для обох дій.
  Хост-режим (жодної можливості) має власну причину: людина бачить одне
  пояснення, а не два різні для тієї самої відсутності ядра.
  ReasonNoKernel лишається для випадку, коли можливість є частково: тоді
  причина стосується саме тієї дії, якої ядро не дає. }
function SystemActionsReason(const Capability: TPowerCapability): TActionReason;
{ Формує два описи без створення повного TActionRegistry на стеку. }
function BuildSystemActionSpecs(const Capability: TPowerCapability;
  out Specs: TSystemActionSpecs; out Error: TActionError): Boolean;

{ Реєструє обидві дії. Повертає False, якщо хоч одна не стала. }
function RegisterSystemActions(var Registry: TActionRegistry;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;

implementation

function MakeSystemAction(const Id: TActionIdentifier; const Caption: TActionCaption;
  Available: Boolean; const Reason: TActionReason; Order: LongInt): TActionSpec;
begin
  Result := Default(TActionSpec);
  Result.Identifier := Id;
  Result.Caption := Caption;
  Result.Shortcut.Present := False;
  Result.Shortcut.Key := 0;
  Result.Shortcut.Modifiers := 0;
  if Available then
  begin
    Result.Availability := aaEnabled;
    Result.DisabledReason := '';
  end
  else
  begin
    Result.Availability := aaDisabled;
    Result.DisabledReason := Reason;
  end;
  Result.Checked := False;
  Result.Group := 'system';
  Result.Order := Order;
  Result.Contexts := [acDesk, acWindow];
end;

function SystemActionsReason(const Capability: TPowerCapability): TActionReason;
begin
  if (not Capability.CanShutdown) and (not Capability.CanReboot) then
    Result := ReasonHostMode
  else
    Result := ReasonNoKernel;
end;

{ Формує два описи без створення повного TActionRegistry на стеку. }
function BuildSystemActionSpecs(const Capability: TPowerCapability;
  out Specs: TSystemActionSpecs; out Error: TActionError): Boolean;
var
  Reason: TActionReason;
begin
  Error := '';
  Reason := SystemActionsReason(Capability);
  Specs[0] := MakeSystemAction(SystemActionReboot, 'Перезавантажити',
    Capability.CanReboot, Reason, 10);
  Specs[1] := MakeSystemAction(SystemActionShutdown, '÷имкнути',
    Capability.CanShutdown, Reason, 20);
  Result := ActionSpecValidate(Specs[0], Error) and
    ActionSpecValidate(Specs[1], Error);
end;
function RegisterSystemActions(var Registry: TActionRegistry;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;
var
  Specs: TSystemActionSpecs;
  Source: TActionSource;
  I: LongInt;
begin
  Error := '';
  if not BuildSystemActionSpecs(Capability, Specs, Error) then
    Exit(False);
  if not ActionSourceCreate(askKernel, SystemActionSourceId, Source, Error) then
    Exit(False);
  for I := Low(Specs) to High(Specs) do
    if not ActionRegistryRegisterFromSource(Registry, Source, Specs[I], Error) then
      Exit(False);
  Result := True;
end;

end.
