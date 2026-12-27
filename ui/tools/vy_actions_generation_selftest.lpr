{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_actions_generation: дії поколінь Базара в Кроні й причини відмови.
  Ім'я програми мусить збігатися з іменем файла - цього вимагає wsm_pascal_sources. }

program vy_actions_generation_selftest;
{$mode fpc}{$H+}{$CODEPAGE UTF8}
uses SysUtils, vy_actions, vy_actions_generation, cwstring;
var
  R: TActionRegistry;
  E: TActionError;
  Cap: TGenerationCapability;
  Fails, Checks: LongInt;
  A: TActionSpec;
  Ok: Boolean;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Дії поколінь ==');

  ActionRegistryInit(R);
  Cap.HasGeneration := True; Cap.HasPrevious := True;
  Ok := RegisterGenerationActions(R, Cap, E);
  Check('обидві дії зареєстровано', Ok and (E = ''));
  Check('Перемкнути покоління знайдено',
    ActionRegistryFindId(R, GenerationActionSwitch) >= 0);
  Check('Відкатися знайдено',
    ActionRegistryFindId(R, GenerationActionRollback) >= 0);
  Check('обидві дії доступні',
    (R.Items[ActionRegistryFindId(R, GenerationActionSwitch)].Availability = aaEnabled) and
    (R.Items[ActionRegistryFindId(R, GenerationActionRollback)].Availability = aaEnabled));

  ActionRegistryInit(R);
  Cap.HasGeneration := True; Cap.HasPrevious := False;
  RegisterGenerationActions(R, Cap, E);
  A := R.Items[ActionRegistryFindId(R, GenerationActionRollback)];
  Check('перше покоління: Відкатися недоступна', A.Availability = aaDisabled);
  Check('і має причину про перше покоління', A.DisabledReason = ReasonNoPrevious);
  Check('Перемкнути покоління при цьому доступна',
    R.Items[ActionRegistryFindId(R, GenerationActionSwitch)].Availability = aaEnabled);

  ActionRegistryInit(R);
  Cap.HasGeneration := False; Cap.HasPrevious := False;
  RegisterGenerationActions(R, Cap, E);
  Check('без поколінь обидві дії сірі з причиною',
    (R.Count = 2) and
    (R.Items[ActionRegistryFindId(R, GenerationActionSwitch)].Availability = aaDisabled) and
    (R.Items[ActionRegistryFindId(R, GenerationActionRollback)].Availability = aaDisabled) and
    (R.Items[ActionRegistryFindId(R, GenerationActionSwitch)].DisabledReason = ReasonNoGenerations));
  Check('причина збігається з GenerationActionsReason',
    GenerationActionsReason(Cap) = ReasonNoGenerations);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
