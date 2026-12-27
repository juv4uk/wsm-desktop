{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест пошуку дій у всіх програмах каркаса. }
program vy_app_search_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_actions, vy_app, vy_cells;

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

{ TAppDraw = procedure(var G: TCellGrid) - сигнатура мусить збігатися
  з vy_app.pas:43, інакше компілятор не візьме @BlankDraw. }
procedure BlankDraw(var G: TCellGrid); begin end;
procedure NoOp; begin end;

var
  A, B, C, D, E, F, I: LongInt;
  R: TAppSearchResult;
  Registry: TActionRegistry;
  HiddenSpec, FoundSpec: TActionSpec;
  Error: TActionError;
  Legacy: PActionRegistry;
  ProgramName: ShortString;
  CommandId: LongInt;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  A := AppDefine('Перша', 4, 2, @BlankDraw);
  B := AppDefine('Друга', 4, 2, @BlankDraw);
  Check((A > 0) and (B > 0), 'обидві програми оголошено');
  C := AppAdopt('System', 2, 0);
  Check(C = 2, 'наявну програму прийнято у системний слот');
  Check(AppActionSnapshot(C, Registry) and (Registry.Count = 0),
    'системна AppAdopt-програма читає порожню проєкцію Крони');

  { AppAction вимагає справжній обробник: nil тут перевіряв би лише відмову. }
  Check(AppAction(A, 'one.copy', 'Файл', 'Копіювати', '', @NoOp),
    'перша дія першої програми зареєстрована');
  Check(AppAction(A, 'one.paste', 'Файл', 'Вставити', '', @NoOp),
    'друга дія першої програми зареєстрована');
  Check(AppAction(B, 'two.copy', 'Файл', 'Копіювати', '', @NoOp),
    'дія другої програми зареєстрована');
  Check(AppCommand(C, 'system.copy', 'Файл', 'Копіювати', '', 42),
    'команду AppAdopt-програми зареєстровано');
  Check(AppCommandDispatch(C, 42),
    'AppAdopt-команда доходить до виконавця через Крону');
  Check(not AppCommandDispatch(C, 43),
    'невідома AppAdopt-команда не виконується');
  Check(not AppCommandDispatch(A, 42),
    'AppDefine-команда не обходить власний шлях виконання');
  Check(AppEnable(C, 'system.copy', False, 'система тимчасово зайнята'),
    'системну AppAdopt-команду вимкнено');
  Check(not AppCommandDispatch(C, 42),
    'вимкнена AppAdopt-команда блокується до системного обробника');
  Check(AppEnable(C, 'system.copy', True, ''),
    'системну AppAdopt-команду знову ввімкнено');
  Check(AppEnable(B, 'two.copy', False, 'недоступно в цій програмі'),
    'дію другої програми вимкнено');

  { 1. Порожній запит - нічого. }
  R := AppSearchActions('');
  Check(R.Count = 0, 'порожній запит -> нічого');

  { Неопублікована дія у зовнішньому реєстрі не повинна з'явитися в UI-пошуку. }
  Check(AppActionSnapshot(A, Registry),
    'проєкція дій користувацької програми доступна');
  HiddenSpec := Default(TActionSpec);
  HiddenSpec.Identifier := 'one.hidden';
  HiddenSpec.Caption := 'Прихована';
  HiddenSpec.Availability := aaEnabled;
  HiddenSpec.Group := 'app';
  HiddenSpec.Order := 2;
  HiddenSpec.Contexts := [acWindow];
  Check(AppActionRegister(A, HiddenSpec, Error),
    'неприв''язану дію додано безпосередньо до Крони');
  Legacy := AppActionRegistry(A);
  Check(Legacy <> nil, 'застарілий читач отримує лише проєкцію Крони');
  if Legacy <> nil then
    Legacy^.Items[0].Caption := 'Підмінений локальний підпис';
  Check(AppActionAt(A, 0, FoundSpec) and (FoundSpec.Caption = 'Копіювати'),
    'зміна legacy-проєкції не змінює канонічну дію Крони');
  R := AppSearchActions('Прихована');
  Check(R.Count = 0, 'неприв''язана дія прихована від пошуку');

  { 2. "Копіювати" є у двох AppDefine і одній AppAdopt-програмі. }
  R := AppSearchActions('Копіювати');
  Check(R.Count = 3, '"Копіювати" знайдено в усіх трьох програмах');
  Check((R.Hits[0].App = C) and (R.Hits[1].App = A) and
    (R.Hits[2].App = B), 'системні й користувацькі слоти мають стабільний порядок');
  Check((R.Hits[0].Score = R.Hits[1].Score) and
    (R.Hits[1].Score = R.Hits[2].Score + 1),
    'вимкнена дія опускається рівно на один бал у спільному ранжуванні');

  { 3. Результат можна безпечно розкрити без доступу до mutable registry. }
  Check(AppSearchActionInfo(R.Hits[0], ProgramName, FoundSpec, CommandId),
    'знайдений результат відкриває інформацію про дію');
  Check((ProgramName = 'System') and (FoundSpec.Identifier = 'system.copy') and
    (FoundSpec.Caption = 'Копіювати') and (CommandId = 42),
    'результат містить назву програми, підпис і виконувану команду');

  { Пошук за ідентифікатором проходить той самий глобальний маршрут. }
  R := AppSearchActions('system.copy');
  Check((R.Count = 1) and (R.Hits[0].App = C),
    'ідентифікатор знаходить команду системної AppAdopt-програми');

  R := AppSearchActions('Копіювати');
  Check(AppSearchActionInfo(R.Hits[2], ProgramName, FoundSpec, CommandId),
    'вимкнений результат теж розкривається');
  Check((ProgramName = 'Друга') and (FoundSpec.Availability = aaDisabled) and
    (FoundSpec.DisabledReason = 'недоступно в цій програмі') and (CommandId >= 0),
    'UI одержує точну причину недоступності, не виконуючи команду');

  { 4. Унікальна дія знаходиться одна. }
  R := AppSearchActions('Вставити');
  Check(R.Count = 1, '"Вставити" -> одна дія');
  Check(R.Hits[0].App = A, 'і саме в першій програмі');

  { 5. Немає збігу - нічого. }
  R := AppSearchActions('нічого такого');
  Check(R.Count = 0, 'немає збігу -> нічого');

  { Top-64: пізніший точний збіг має витіснити ранні слабші збіги. }
  D := AppDefine('Насичена перша', 4, 2, @BlankDraw);
  E := AppDefine('Насичена друга', 4, 2, @BlankDraw);
  F := AppDefine('Точний збіг', 4, 2, @BlankDraw);
  Check((D >= 0) and (E >= 0) and (F >= 0),
    'програми для перевірки місткості пошуку створено');
  for I := 1 to 16 do
  begin
    Check(AppAction(D, 'bulk.d.a' + IntToStr(I), 'Перше', 'Команда find action', '', @NoOp),
      'перша програма: група A ' + IntToStr(I));
    Check(AppAction(D, 'bulk.d.b' + IntToStr(I), 'Друге', 'Команда find action', '', @NoOp),
      'перша програма: група B ' + IntToStr(I));
    Check(AppAction(E, 'bulk.e.a' + IntToStr(I), 'Перше', 'Команда find action', '', @NoOp),
      'друга програма: група A ' + IntToStr(I));
    Check(AppAction(E, 'bulk.e.b' + IntToStr(I), 'Друге', 'Команда find action', '', @NoOp),
      'друга програма: група B ' + IntToStr(I));
  end;
  Check(AppAction(F, 'best.find', 'Файл', 'find', '', @NoOp),
    'пізній точний збіг зареєстровано');
  R := AppSearchActions('find');
  Check(R.Count = AppSearchMax, 'глобальний результат обмежений top-64');
  Check((R.Hits[0].App = F) and (R.Hits[0].Score = 12),
    'точний збіг з останньої програми витісняє слабші ранні результати');

  WriteLn('vy_app_search selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
