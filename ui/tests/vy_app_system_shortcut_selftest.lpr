{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест переваги системних сполучень (#1699). }
program vy_app_system_shortcut_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_cells, vy_app;

const
  KeyF10 = 68;
  ModsAlt = 4;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure BlankDraw(var G: TCellGrid); begin end;

var
  Desk, Other, P, I: LongInt;
  Spec: TActionSpec;
  Err: TActionError;
begin
  Failures := 0;

  Desk := AppDefine('Стіл', 4, 2, @BlankDraw);
  Other := AppDefine('Інша', 4, 2, @BlankDraw);

  { Системна дія зі сполученням Alt+F10. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'system.shutdown';
  Spec.Caption := 'Вимкнути';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'system';
  Spec.Contexts := [acDesk];
  ActionRegistryRegister(AppActionRegistry(Desk)^, Spec, Err);

  { Дія іншої програми з тим самим сполученням, але не системна. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'other.thing';
  Spec.Caption := 'Щось';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'other';
  Spec.Contexts := [acDesk];
  ActionRegistryRegister(AppActionRegistry(Other)^, Spec, Err);

  { 1. Системне сполучення знаходиться. }
  P := AppSystemShortcut(KeyF10, ModsAlt, I);
  Check(P = Desk, 'системна дія знайдена у програмі Стіл');
  Check((I >= 0) and (AppActionRegistry(Desk)^.Items[I].Identifier = 'system.shutdown'),
    'і це саме вимкнення');

  { 2. Чуже сполучення не видається за системне. }
  P := AppSystemShortcut(KeyF10, 0, I);
  Check(P < 0, 'та сама клавіша без Alt — не системна');

  { 3. Невідома клавіша — нічого. }
  P := AppSystemShortcut(KeyF10 + 1, ModsAlt, I);
  Check(P < 0, 'невідома клавіша → -1');

  WriteLn('vy_app_system_shortcut selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
