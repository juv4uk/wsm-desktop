{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Дії поколінь Базара в Кроні: перемкнути покоління й відкатитися.

  Це модель, а не виконання: що показати в меню, чи доступно і чому ні.
  Саме керування поколіннями — внутрішній рушій Базара (bazar_system_generation),
  а людина бачить його лише як дії Крони й стан у вікні «Система» (ADR 0050, п.7:
  консолі у Вишні немає й не буде).

  Коли поколінь ще немає (система не збиралася), обидві дії лишаються в меню,
  але сірі з причиною: людина має бачити, що дія існує, і розуміти, чому вона
  недоступна. }

unit vy_actions_generation;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions;

const
  GenerationActionSwitch = 'system.generation.switch';
  GenerationActionRollback = 'system.generation.rollback';
  GenerationActionSourceId = 'bazar';

  ReasonNoGenerations = 'Немає поколінь Базара: система ще не збиралася';
  ReasonNoPrevious = 'Відкату немає: активне покоління перше';

type
  { Що є на диску: активне покоління і його попереднє. }
  TGenerationCapability = record
    HasGeneration: Boolean;
    HasPrevious: Boolean;
  end;

  TGenerationActionSpecs = array[0..1] of TActionSpec;

{ Причина, чому дії недоступні: спільна, коли поколінь немає взагалі,
  і окрема для відкату, коли активне покоління перше. }
function GenerationActionsReason(const Capability: TGenerationCapability): TActionReason;
{ Формує два описи без створення повного TActionRegistry на стеку. }
function BuildGenerationActionSpecs(const Capability: TGenerationCapability;
  var Specs: TGenerationActionSpecs; var Error: TActionError): Boolean;
{ Реєструє обидві дії від джерела bazar. Повертає False, якщо хоч одна не стала. }
function RegisterGenerationActions(var Registry: TActionRegistry;
  const Capability: TGenerationCapability; var Error: TActionError): Boolean;

implementation

function MakeGenerationAction(const Id: TActionIdentifier;
  const Caption: TActionCaption; Available: Boolean; const Reason: TActionReason;
  Order: LongInt): TActionSpec;
begin
  MakeGenerationAction := Default(TActionSpec);
  MakeGenerationAction.Identifier := Id;
  MakeGenerationAction.Caption := Caption;
  MakeGenerationAction.Shortcut.Present := False;
  MakeGenerationAction.Shortcut.Key := 0;
  MakeGenerationAction.Shortcut.Modifiers := 0;
  if Available then
  begin
    MakeGenerationAction.Availability := aaEnabled;
    MakeGenerationAction.DisabledReason := '';
  end
  else
  begin
    MakeGenerationAction.Availability := aaDisabled;
    MakeGenerationAction.DisabledReason := Reason;
  end;
  MakeGenerationAction.Checked := False;
  MakeGenerationAction.Group := 'system';
  MakeGenerationAction.Order := Order;
  MakeGenerationAction.Contexts := [acDesk, acWindow];
end;

function GenerationActionsReason(const Capability: TGenerationCapability): TActionReason;
begin
  if not Capability.HasGeneration then
    GenerationActionsReason := ReasonNoGenerations
  else
    GenerationActionsReason := ReasonNoPrevious;
end;

function BuildGenerationActionSpecs(const Capability: TGenerationCapability;
  var Specs: TGenerationActionSpecs; var Error: TActionError): Boolean;
var
  Reason: TActionReason;
begin
  Error := '';
  Reason := GenerationActionsReason(Capability);
  Specs[0] := MakeGenerationAction(GenerationActionSwitch, 'Перемкнути покоління',
    Capability.HasGeneration, Reason, 30);
  Specs[1] := MakeGenerationAction(GenerationActionRollback, 'Відкатися',
    Capability.HasPrevious, Reason, 40);
  BuildGenerationActionSpecs := ActionSpecValidate(Specs[0], Error) and
    ActionSpecValidate(Specs[1], Error);
end;

function RegisterGenerationActions(var Registry: TActionRegistry;
  const Capability: TGenerationCapability; var Error: TActionError): Boolean;
var
  Specs: TGenerationActionSpecs;
  Source: TActionSource;
  I: LongInt;
begin
  Error := '';
  if not BuildGenerationActionSpecs(Capability, Specs, Error) then
    begin RegisterGenerationActions := False; Exit; end;
  if not ActionSourceCreate(askService, GenerationActionSourceId, Source, Error) then
    begin RegisterGenerationActions := False; Exit; end;
  for I := Low(Specs) to High(Specs) do
    if not ActionRegistryRegisterFromSource(Registry, Source, Specs[I], Error) then
      begin RegisterGenerationActions := False; Exit; end;
  RegisterGenerationActions := True;
end;

end.
