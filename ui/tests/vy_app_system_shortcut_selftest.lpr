{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест переваги системних сполучень (#1699). }
program vy_app_system_shortcut_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Spec, Found: TActionSpec;
  Err: TActionError;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Desk := AppDefine('Ст╕л', 4, 2, @BlankDraw);
  Other := AppDefine('╤нша', 4, 2, @BlankDraw);

  { Системна д╕я з╕ сполученням Alt+F10. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'system.shutdown';
  Spec.Caption := 'Вимкнути';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'system';
  Spec.Contexts := [acDesk];
  Check(AppActionRegister(Desk, Spec, Err), 'системну клав╕шу заре╓стровано у Крон╕');

  { Сп╕льний ре╓стр в╕дхиля╓ повторне сполучення з ╕ншого джерела. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'other.thing';
  Spec.Caption := 'Щось';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'other';
  Spec.Contexts := [acDesk];
  Check(not AppActionRegister(Other, Spec, Err),
    'Крона в╕дхиля╓ повторне сполучення м╕ж програмами');

  { ╤нша програма ма╓ власну комб╕нац╕ю, яка не ╓ системною. }
  Spec.Identifier := 'other.thing';
  Spec.Shortcut.Key := KeyF10 + 1;
  Check(AppActionRegister(Other, Spec, Err),
    '╕нше сполучення ╕ншо╖ програми ре╓стру╓ться у Крон╕');

  { 1. Системне сполучення знаходиться. }
  P := AppSystemShortcut(KeyF10, ModsAlt, I);
  Check(P = Desk, 'системна д╕я знайдена у програм╕ Ст╕л');
  Check(AppActionAt(Desk, I, Found) and
    (Found.Identifier = 'system.shutdown'),
    '╕ це саме вимкнення');

  { 2. Чуже сполучення не вида╓ться за системне. }
  P := AppSystemShortcut(KeyF10, 0, I);
  Check(P < 0, 'та сама клав╕ша без Alt - не системна');

  { 3. Нев╕дома клав╕ша - н╕чого. }
  P := AppSystemShortcut(KeyF10 + 1, ModsAlt, I);
  Check(P < 0, 'нев╕дома клав╕ша -> -1');

  WriteLn('vy_app_system_shortcut selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
