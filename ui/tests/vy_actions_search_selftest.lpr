{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест пошуку дій: набрав слово - знайшов команду (#1703). }
program vy_actions_search_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;
  ActionRegistryInit(R);

  AddAction(R, 'fm.copy', 'Копіювати', True);
  AddAction(R, 'fm.paste', 'Вставити', True);
  AddAction(R, 'fm.move', 'Перемістити', True);
  AddAction(R, 'system.shutdown', 'Вимкнути', True);
  AddAction(R, 'system.reboot', 'Перезавантажити', False);

  { 1. Порожній запит - порожній результат, а не всі дії. }
  S := ActionSearch(R, '');
  Check(S.Count = 0, 'порожній запит -> нічого');
  LongQuery := StringOfChar('x', ActionSearchQueryMax + 1);
  S := ActionSearch(R, LongQuery);
  Check(S.Count = 0, 'запит понад 63 символи відхиляється без обрізання');

  { 2. Точний збіг з підписом. }
  S := ActionSearch(R, 'Копіювати');
  Check(S.Count = 1, 'точний підпис -> одна дія');
  Check(R.Items[S.Hits[0].Index].Identifier = 'fm.copy', 'знайдено fm.copy');

  { 3. Збіг з початку підпису. }
  S := ActionSearch(R, 'Пере');
  Check(S.Count = 2, '"Пере" -> дві дії (Перемістити, Перезавантажити)');

  { 4. Пошук за ідентифікатором. }
  S := ActionSearch(R, 'system.');
  Check(S.Count = 2, '"system." -> обидві системні дії');

  { 5. Регістр ASCII не має значення. }
  S := ActionSearch(R, 'SYSTEM.SHUTDOWN');
  Check(S.Count >= 1, 'великі літери теж знаходять');
  Check(R.Items[S.Hits[0].Index].Identifier = 'system.shutdown', 'знайдено вимкнення');

  { 6. Немає збігу - порожньо. }
  S := ActionSearch(R, 'друкарка');
  Check(S.Count = 0, 'немає збігу -> нічого');

  { 7. Недоступна дія знаходиться, але нижче доступних. }
  S := ActionSearch(R, 'Пере');
  Check(S.Count = 2, 'обидві "Пере" знайдено');
  Check(R.Items[S.Hits[0].Index].Availability = aaEnabled,
    'доступна дія стоїть першою');
  Check(R.Items[S.Hits[1].Index].Availability = aaDisabled,
    'недоступна - другою');

  { 8. Точний збіг кращий за збіг усередині. }
  S := ActionSearch(R, 'Вимкнути');
  Check(S.Count = 1, '"Вимкнути" -> одна дія');
  Check(S.Hits[0].Score > 0, 'оцінка додатна');

  WriteLn('vy_actions_search selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
