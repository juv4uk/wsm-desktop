{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест пошуку д╕й: набрав слово - знайшов команду (#1703). }
program vy_actions_search_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_actions, vy_actions_search;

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

function AddAction(var R: TActionRegistry; const Id, Caption: string;
  Enabled: Boolean): LongInt;
var
  Spec: TActionSpec;
  Err: TActionError;
begin
  Spec.Identifier := Id;
  Spec.Caption := Caption;
  Spec.Shortcut.Present := False;
  Spec.Shortcut.Key := 0;
  Spec.Shortcut.Modifiers := 0;
  if Enabled then
  begin
    Spec.Availability := aaEnabled;
    Spec.DisabledReason := '';
  end
  else
  begin
    Spec.Availability := aaDisabled;
    Spec.DisabledReason := 'недоступно';
  end;
  Spec.Checked := False;
  Spec.Group := 'test';
  Spec.Order := R.Count;
  Spec.Contexts := [acDesk];
  if ActionRegistryRegister(R, Spec, Err) then
    Result := R.Count - 1
  else
    Result := -1;
end;

var
  R: TActionRegistry;
  S: TActionSearchResult;
  LongQuery: string;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  ActionRegistryInit(R);

  AddAction(R, 'fm.copy', 'Коп╕ювати', True);
  AddAction(R, 'fm.paste', 'Вставити', True);
  AddAction(R, 'fm.move', 'Перем╕стити', True);
  AddAction(R, 'system.shutdown', 'Вимкнути', True);
  AddAction(R, 'system.reboot', 'Перезавантажити', False);

  { 1. Порожн╕й запит - порожн╕й результат, а не вс╕ д╕╖. }
  S := ActionSearch(R, '');
  Check(S.Count = 0, 'порожн╕й запит -> н╕чого');
  LongQuery := StringOfChar('x', ActionSearchQueryMax + 1);
  S := ActionSearch(R, LongQuery);
  Check(S.Count = 0, 'запит понад 63 символи в╕дхиля╓ться без обр╕зання');

  { 2. Точний зб╕г з п╕дписом. }
  S := ActionSearch(R, 'Коп╕ювати');
  Check(S.Count = 1, 'точний п╕дпис -> одна д╕я');
  Check(R.Items[S.Hits[0].Index].Identifier = 'fm.copy', 'знайдено fm.copy');

  { 3. Зб╕г з початку п╕дпису. }
  S := ActionSearch(R, 'Пере');
  Check(S.Count = 2, '"Пере" -> дв╕ д╕╖ (Перем╕стити, Перезавантажити)');

  { 4. Пошук за ╕дентиф╕катором. }
  S := ActionSearch(R, 'system.');
  Check(S.Count = 2, '"system." -> обидв╕ системн╕ д╕╖');

  { 5. Рег╕стр ASCII не ма╓ значення. }
  S := ActionSearch(R, 'SYSTEM.SHUTDOWN');
  Check(S.Count >= 1, 'велик╕ л╕тери теж знаходять');
  Check(R.Items[S.Hits[0].Index].Identifier = 'system.shutdown', 'знайдено вимкнення');

  { 6. Нема╓ зб╕гу - порожньо. }
  S := ActionSearch(R, 'друкарка');
  Check(S.Count = 0, 'нема╓ зб╕гу -> н╕чого');

  { 7. Недоступна д╕я знаходиться, але нижче доступних. }
  S := ActionSearch(R, 'Пере');
  Check(S.Count = 2, 'обидв╕ "Пере" знайдено');
  Check(R.Items[S.Hits[0].Index].Availability = aaEnabled,
    'доступна д╕я сто╖ть першою');
  Check(R.Items[S.Hits[1].Index].Availability = aaDisabled,
    'недоступна - другою');

  { 8. Точний зб╕г кращий за зб╕г усередин╕. }
  S := ActionSearch(R, 'Вимкнути');
  Check(S.Count = 1, '"Вимкнути" -> одна д╕я');
  Check(S.Hits[0].Score > 0, 'оц╕нка додатна');

  WriteLn('vy_actions_search selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
