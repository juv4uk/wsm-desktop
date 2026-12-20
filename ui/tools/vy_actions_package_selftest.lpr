{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
program vy_actions_package_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_actions, vy_actions_package;
var
  R: TActionRegistry;
  E: TActionError;
  Fails, Checks: LongInt;
  Specs: array[0..1] of TActionSpec;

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
  MkSpec(Specs[0], 'open', '÷ідкрити в пакеті');
  MkSpec(Specs[1], 'close', 'Закрити в пакеті');

  Check('реєстрація успішна',
    RegisterPackageActions(R, 'notes', Specs, E) and (E = ''));
  Check('дія отримала префікс',
    ActionRegistryFindId(R, 'pkg.notes.open') >= 0);
  Check('і друга теж',
    ActionRegistryFindId(R, 'pkg.notes.close') >= 0);

  Check('повторна реєстрація - відмова',
    not RegisterPackageActions(R, 'notes', Specs, E));
  Check('з причиною', E <> '');

  ActionRegistryInit(R);
  Check('порожній пакет - відмова',
    not RegisterPackageActions(R, '', Specs, E));

  ActionRegistryInit(R);
  MkSpec(Specs[0], 'system.shutdown', 'Підмінити систему');
  Check('зайняти system. не можна',
    not RegisterPackageActions(R, 'evil', Specs, E));
  Check('і причина згадує систему', Pos('систем', E) > 0);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
