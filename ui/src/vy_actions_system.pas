{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Системн╕ д╕╖: "Вимкнути" ╕ "Перезавантажити".

  Оголошення д╕й для глобального меню в╕д джерела ядра kernel.power. Контекст
  показу не визнача╓ власника. Самого виконання тут нема╓ -
  це модель: що показати, чи доступно ╕ чому н╕.

  Коли вимкнути н╕чим (хост-режим без власного ядра), д╕я лиша╓ться
  в меню, але позначена недоступною з причиною. Ховати ╖╖ не можна:
  людина ма╓ бачити, що д╕я ╕сну╓, ╕ розум╕ти, чому вона с╕ра. }

unit vy_actions_system;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_actions;

const
  SystemActionShutdown = 'system.shutdown';
  SystemActionReboot = 'system.reboot';
  SystemActionSourceId = 'power';

  { Причини, чому д╕я недоступна. }
  ReasonHostMode = 'Хост-режим: вимкнути можна лише з власного ядра';
  ReasonNoKernel = 'Ядро не завантажене';

type
  TPowerCapability = record
    CanShutdown: Boolean;
    CanReboot: Boolean;
  end;

  TSystemActionSpecs = array[0..1] of TActionSpec;

{ Причина, чому д╕я недоступна, однакова для обох д╕й.
  Хост-режим (жодно╖ можливост╕) ма╓ власну причину: людина бачить одне
  пояснення, а не два р╕зн╕ для т╕╓╖ само╖ в╕дсутност╕ ядра.
  ReasonNoKernel лиша╓ться для випадку, коли можлив╕сть ╓ частково: тод╕
  причина стосу╓ться саме т╕╓╖ д╕╖, яко╖ ядро не да╓. }
function SystemActionsReason(const Capability: TPowerCapability): TActionReason;
{ Форму╓ два описи без створення повного TActionRegistry на стеку. }
function BuildSystemActionSpecs(const Capability: TPowerCapability;
  out Specs: TSystemActionSpecs; out Error: TActionError): Boolean;

{ Ре╓стру╓ обидв╕ д╕╖. Поверта╓ False, якщо хоч одна не стала. }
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

{ Форму╓ два описи без створення повного TActionRegistry на стеку. }
function BuildSystemActionSpecs(const Capability: TPowerCapability;
  out Specs: TSystemActionSpecs; out Error: TActionError): Boolean;
var
  Reason: TActionReason;
begin
  Error := '';
  Reason := SystemActionsReason(Capability);
  Specs[0] := MakeSystemAction(SystemActionReboot, 'Перезавантажити',
    Capability.CanReboot, Reason, 10);
  Specs[1] := MakeSystemAction(SystemActionShutdown, 'Вимкнути',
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
