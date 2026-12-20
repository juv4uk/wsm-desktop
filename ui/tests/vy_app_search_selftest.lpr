{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест пошуку д╕й у вс╕х програмах каркаса. }
program vy_app_search_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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

{ TAppDraw = procedure(var G: TCellGrid) - сигнатура мусить зб╕гатися
  з vy_app.pas:43, ╕накше комп╕лятор не в╕зьме @BlankDraw. }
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  A := AppDefine('Перша', 4, 2, @BlankDraw);
  B := AppDefine('Друга', 4, 2, @BlankDraw);
  Check((A > 0) and (B > 0), 'обидв╕ програми оголошено');
  C := AppAdopt('System', 2, 0);
  Check(C = 2, 'наявну програму прийнято у системний слот');
  Check(AppActionSnapshot(C, Registry) and (Registry.Count = 0),
    'системна AppAdopt-програма чита╓ порожню про╓кц╕ю Крони');

  { AppAction вимага╓ справжн╕й обробник: nil тут перев╕ряв би лише в╕дмову. }
  Check(AppAction(A, 'one.copy', 'Файл', 'Коп╕ювати', '', @NoOp),
    'перша д╕я першо╖ програми заре╓стрована');
  Check(AppAction(A, 'one.paste', 'Файл', 'Вставити', '', @NoOp),
    'друга д╕я першо╖ програми заре╓стрована');
  Check(AppAction(B, 'two.copy', 'Файл', 'Коп╕ювати', '', @NoOp),
    'д╕я друго╖ програми заре╓стрована');
  Check(AppCommand(C, 'system.copy', 'Файл', 'Коп╕ювати', '', 42),
    'команду AppAdopt-програми заре╓стровано');
  Check(AppCommandDispatch(C, 42),
    'AppAdopt-команда доходить до виконавця через Крону');
  Check(not AppCommandDispatch(C, 43),
    'нев╕дома AppAdopt-команда не викону╓ться');
  Check(not AppCommandDispatch(A, 42),
    'AppDefine-команда не обходить власний шлях виконання');
  Check(AppEnable(C, 'system.copy', False, 'система тимчасово зайнята'),
    'системну AppAdopt-команду вимкнено');
  Check(not AppCommandDispatch(C, 42),
    'вимкнена AppAdopt-команда блоку╓ться до системного обробника');
  Check(AppEnable(C, 'system.copy', True, ''),
    'системну AppAdopt-команду знову вв╕мкнено');
  Check(AppEnable(B, 'two.copy', False, 'недоступно в ц╕й програм╕'),
    'д╕ю друго╖ програми вимкнено');

  { 1. Порожн╕й запит - н╕чого. }
  R := AppSearchActions('');
  Check(R.Count = 0, 'порожн╕й запит -> н╕чого');

  { Неопубл╕кована д╕я у зовн╕шньому ре╓стр╕ не повинна з'явитися в UI-пошуку. }
  Check(AppActionSnapshot(A, Registry),
    'про╓кц╕я д╕й користувацько╖ програми доступна');
  HiddenSpec := Default(TActionSpec);
  HiddenSpec.Identifier := 'one.hidden';
  HiddenSpec.Caption := 'Прихована';
  HiddenSpec.Availability := aaEnabled;
  HiddenSpec.Group := 'app';
  HiddenSpec.Order := 2;
  HiddenSpec.Contexts := [acWindow];
  Check(AppActionRegister(A, HiddenSpec, Error),
    'неприв''язану д╕ю додано безпосередньо до Крони');
  Legacy := AppActionRegistry(A);
  Check(Legacy <> nil, 'застар╕лий читач отриму╓ лише про╓кц╕ю Крони');
  if Legacy <> nil then
    Legacy^.Items[0].Caption := 'П╕дм╕нений локальний п╕дпис';
  Check(AppActionAt(A, 0, FoundSpec) and (FoundSpec.Caption = 'Коп╕ювати'),
    'зм╕на legacy-про╓кц╕╖ не зм╕ню╓ канон╕чну д╕ю Крони');
  R := AppSearchActions('Прихована');
  Check(R.Count = 0, 'неприв''язана д╕я прихована в╕д пошуку');

  { 2. "Коп╕ювати" ╓ у двох AppDefine ╕ одн╕й AppAdopt-програм╕. }
  R := AppSearchActions('Коп╕ювати');
  Check(R.Count = 3, '"Коп╕ювати" знайдено в ус╕х трьох програмах');
  Check((R.Hits[0].App = C) and (R.Hits[1].App = A) and
    (R.Hits[2].App = B), 'системн╕ й користувацьк╕ слоти мають стаб╕льний порядок');
  Check((R.Hits[0].Score = R.Hits[1].Score) and
    (R.Hits[1].Score = R.Hits[2].Score + 1),
    'вимкнена д╕я опуска╓ться р╕вно на один бал у сп╕льному ранжуванн╕');

  { 3. Результат можна безпечно розкрити без доступу до mutable registry. }
  Check(AppSearchActionInfo(R.Hits[0], ProgramName, FoundSpec, CommandId),
    'знайдений результат в╕дкрива╓ ╕нформац╕ю про д╕ю');
  Check((ProgramName = 'System') and (FoundSpec.Identifier = 'system.copy') and
    (FoundSpec.Caption = 'Коп╕ювати') and (CommandId = 42),
    'результат м╕стить назву програми, п╕дпис ╕ виконувану команду');

  { Пошук за ╕дентиф╕катором проходить той самий глобальний маршрут. }
  R := AppSearchActions('system.copy');
  Check((R.Count = 1) and (R.Hits[0].App = C),
    '╕дентиф╕катор знаходить команду системно╖ AppAdopt-програми');

  R := AppSearchActions('Коп╕ювати');
  Check(AppSearchActionInfo(R.Hits[2], ProgramName, FoundSpec, CommandId),
    'вимкнений результат теж розкрива╓ться');
  Check((ProgramName = 'Друга') and (FoundSpec.Availability = aaDisabled) and
    (FoundSpec.DisabledReason = 'недоступно в ц╕й програм╕') and (CommandId >= 0),
    'UI одержу╓ точну причину недоступност╕, не виконуючи команду');

  { 4. Ун╕кальна д╕я знаходиться одна. }
  R := AppSearchActions('Вставити');
  Check(R.Count = 1, '"Вставити" -> одна д╕я');
  Check(R.Hits[0].App = A, '╕ саме в перш╕й програм╕');

  { 5. Нема╓ зб╕гу - н╕чого. }
  R := AppSearchActions('н╕чого такого');
  Check(R.Count = 0, 'нема╓ зб╕гу -> н╕чого');

  { Top-64: п╕зн╕ший точний зб╕г ма╓ вит╕снити ранн╕ слабш╕ зб╕ги. }
  D := AppDefine('Насичена перша', 4, 2, @BlankDraw);
  E := AppDefine('Насичена друга', 4, 2, @BlankDraw);
  F := AppDefine('Точний зб╕г', 4, 2, @BlankDraw);
  Check((D >= 0) and (E >= 0) and (F >= 0),
    'програми для перев╕рки м╕сткост╕ пошуку створено');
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
    'п╕зн╕й точний зб╕г заре╓стровано');
  R := AppSearchActions('find');
  Check(R.Count = AppSearchMax, 'глобальний результат обмежений top-64');
  Check((R.Hits[0].App = F) and (R.Hits[0].Score = 12),
    'точний зб╕г з останньо╖ програми вит╕сня╓ слабш╕ ранн╕ результати');

  WriteLn('vy_app_search selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
