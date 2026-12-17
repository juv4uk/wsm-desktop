{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
program vy_actions_package_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_package;
var
  R, Specs: TActionRegistry;
  E: TActionError;
  Fails, Checks: LongInt;
  Spec: TActionSpec;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure MkSpec(var S: TActionSpec; const Id, Cap: string);
begin
  S.Identifier := Id; S.Caption := Cap;
  S.Shortcut.Present := False;
  S.Availability := aaEnabled; S.DisabledReason := '';
  S.Checked := False; S.Group := 'pkg'; S.Order := 0;
  S.Contexts := [acWindow];
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Дії пакета ==');

  ActionRegistryInit(R);
  ActionRegistryInit(Specs);
  MkSpec(Spec, 'open', 'Відкрити в пакеті');
  Check('перша специфікація входить у фіксований перелік',
    ActionRegistryRegister(Specs, Spec, E));
  MkSpec(Spec, 'close', 'Закрити в пакеті');
  Check('друга специфікація входить у фіксований перелік',
    ActionRegistryRegister(Specs, Spec, E));

  Check('реєстрація успішна',
    RegisterPackageActions(R, 'notes', Specs, E) and (E = ''));
  Check('дія отримала префікс',
    ActionRegistryFindId(R, 'pkg.notes.open') >= 0);
  Check('і друга теж',
    ActionRegistryFindId(R, 'pkg.notes.close') >= 0);

  Check('повторна реєстрація — відмова',
    not RegisterPackageActions(R, 'notes', Specs, E));
  Check('з причиною', E <> '');

  ActionRegistryInit(R);
  Check('порожній пакет — відмова',
    not RegisterPackageActions(R, '', Specs, E));

  ActionRegistryInit(Specs);
  MkSpec(Spec, 'system.shutdown', 'Підмінити систему');
  Check('зарезервовану специфікацію можна зібрати',
    ActionRegistryRegister(Specs, Spec, E));
  ActionRegistryInit(R);
  Check('зайняти system. не можна',
    not RegisterPackageActions(R, 'evil', Specs, E));
  Check('і причина згадує систему', Pos('систем', E) > 0);

  ActionRegistryInit(Specs);
  Specs.Count := -1;
  ActionRegistryInit(R);
  Check('від’ємний лічильник специфікацій відхиляється без запису',
    (not RegisterPackageActions(R, 'notes', Specs, E)) and
    (E <> '') and (R.Count = 0));

  ActionRegistryInit(Specs);
  Specs.Count := ActionMax + 1;
  ActionRegistryInit(R);
  Check('лічильник понад місткість відхиляється без запису',
    (not RegisterPackageActions(R, 'notes', Specs, E)) and
    (E <> '') and (R.Count = 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
