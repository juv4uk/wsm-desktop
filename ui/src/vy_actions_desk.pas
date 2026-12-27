{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Стандартні команди стола в моделі дій (#1699).

  Реєстр команд `vy_cmd` уже тримає одну таблицю стандартного набору: назву,
  клавішу, підпис і місце в стрічці. Цей модуль лише проєктує ту саму таблицю
  в модель дій (#1698), щоб Кроня, пошук дій і вуса бачили ті самі команди, що
  й стрічка вікна, - без другої копії підписів і скорочень.

  Модуль свідомо не залежить від vy_wm: нічого не малює й не чіпає вікон. }

unit vy_actions_desk;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_events, vy_actions, vy_cmd;

const
  { Джерело дій стола. Ідентифікатор джерела - ASCII lower-case, як вимагає
    ActionSourceCreate. }
  DeskActionSourceId = 'desk';
  DeskActionPrefix = 'desk.';

{ Дія моделі для одного стандартного запису. False, якщо запис некоректний:
  модель не приймає мовчазно криву декларацію. }
function StandardActionSpec(Index: LongInt;
  var Spec: TActionSpec; var Error: TActionError): Boolean;

{ Реєструє всі стандартні команди джерелом askKernel/'desk'.
  Повертає False на першій відмові, як і решта реєстраторів моделі. }
function RegisterStandardActions(var Registry: TActionRegistry;
  var Error: TActionError): Boolean;

{ Індекс дії моделі за клавішею або -1: та сама клавіша, що в реєстрі команд,
  знаходить ту саму стандартну команду. }
function StandardActionFind(const Registry: TActionRegistry;
  Key, Mods: LongInt): LongInt;

implementation

function StandardActionSpec(Index: LongInt;
  var Spec: TActionSpec; var Error: TActionError): Boolean;
var
  Cmd: TStandardCommand;
  Key, Mods: LongInt;
begin
  Spec := Default(TActionSpec);
  Error := '';
  Cmd := StandardAt(Index);
  if Cmd.Action < 0 then
  begin
    Error := 'невідома стандартна команда';
    StandardActionSpec := False; Exit;
  end;
  Spec.Identifier := DeskActionPrefix + Cmd.Id;
  Spec.Source.Kind := askUnowned;
  Spec.Caption := Cmd.Caption;
  Spec.Shortcut.Present := False;
  Spec.Shortcut.Key := 0;
  Spec.Shortcut.Modifiers := 0;
  if Cmd.Spec <> '' then
  begin
    if not ParseBinding(Cmd.Spec, Key, Mods) then
    begin
      Error := 'некоректна клавіша стандартної команди ' + Cmd.Id + ': ' + Cmd.Spec;
      StandardActionSpec := False; Exit;
    end;
    Spec.Shortcut.Present := True;
    Spec.Shortcut.Key := Key;
    Spec.Shortcut.Modifiers := Mods;
  end;
  Spec.Availability := aaEnabled;
  Spec.DisabledReason := '';
  Spec.Checked := False;
  Spec.Group := 'system';
  Spec.Order := Index;
  Spec.Contexts := [acDesk];
  { Команда, яка має пункт у стрічці вікна, показується і в контексті вікна. }
  if Cmd.RibbonMenu <> '' then
    Spec.Contexts := Spec.Contexts + [acWindow];
  StandardActionSpec := ActionSpecValidate(Spec, Error);
end;

function RegisterStandardActions(var Registry: TActionRegistry;
  var Error: TActionError): Boolean;
var
  I: LongInt;
  Spec: TActionSpec;
  Source: TActionSource;
begin
  Error := '';
  if not ActionSourceCreate(askKernel, DeskActionSourceId, Source, Error) then
    begin RegisterStandardActions := False; Exit; end;
  for I := 0 to StandardCount - 1 do
  begin
    if not StandardActionSpec(I, Spec, Error) then
      begin RegisterStandardActions := False; Exit; end;
    if not ActionRegistryRegisterFromSource(Registry, Source, Spec, Error) then
      begin RegisterStandardActions := False; Exit; end;
  end;
  RegisterStandardActions := True;
end;

function StandardActionFind(const Registry: TActionRegistry;
  Key, Mods: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Registry.Count - 1 do
    if Registry.Items[I].Shortcut.Present and
       (Registry.Items[I].Shortcut.Key = Key) and
       (Registry.Items[I].Shortcut.Modifiers = Mods) and
       (Pos(DeskActionPrefix, Registry.Items[I].Identifier) = 1) then
      begin StandardActionFind := I; Exit; end;
  StandardActionFind := -1;
end;

end.
