{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Наскр╕зний тест глобального пошуку д╕й: укра╖нська клав╕атура -> ре╓стр -> Core. }
program vy_action_search_window_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_wm, vy_events,
  vy_cmd, vy_core, vy_scene, vy_app, vy_actions, vy_layout,
  vy_action_search_window;

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Checks, Failures, ProgramId, SystemApp, GroupId: LongInt;
  Cap: ShortString;
  I: LongInt;
  ActionRuns: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

procedure FindActionRun;
begin
  Inc(ActionRuns);
end;

procedure SendKey(Key, Mods: LongInt);
begin
  CoreHandle(Wm, Reg, MakeKey(Key, Mods), Damage);
end;

function MenuHasCaption(App, Menu: LongInt; const Caption: string;
  Command: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (App < 0) or (App >= AppMax) or
     (Menu < 0) or (Menu >= MenuTitles) then
    Exit;
  for I := 0 to Wm.Apps[App].MenuCount[Menu] - 1 do
    if (Wm.Apps[App].MenuItems[Menu, I].Text = Caption) and
       (Wm.Apps[App].MenuItems[Menu, I].Cmd = Command) then
      Exit(True);
end;

procedure TypeUk(const PhysicalKeys: string);
var
  I: LongInt;
begin
  for I := 1 to Length(PhysicalKeys) do
    SendKey(Ord(PhysicalKeys[I]), 0);
end;

{ Ставить запит у поле в╕кна так, як це робила б людина: текст ╕ одна клав╕ша,
  щоб наступна под╕я перебудувала список. }
procedure SetQuery(const Query: string);
begin
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text := Query;
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Caret := Length(Query);
  SendKey(kLeft, 0);
end;

function ListRow(Row: LongInt): string;
begin
  Result := Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Items[Row];
end;

begin
  Checks := 0;
  Failures := 0;
  ActionRuns := 0;
  Damage := nil;
  LayoutCur := LayoutUk;
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, Frame);

  Check('ст╕л ма╓ пункт "Знайти д╕ю..." у глобальному меню',
    MenuHasCaption(0, 2, 'Знайти д╕ю...', cmActionSearch));

  { Клав╕шу розв'язу╓ ре╓стр команд, а не CoreHandle: команда стандартна. }
  Check('Ctrl+Shift+P заре╓стровано як стандартну команду',
    RegFind(Reg, Ord('p'), modCtrl or modShift) >= 0);
  Check('ре╓стр веде Ctrl+Shift+P саме до пошуку д╕й',
    (RegFind(Reg, Ord('p'), modCtrl or modShift) >= 0) and
    (Reg.Cmd[RegFind(Reg, Ord('p'), modCtrl or modShift)].Action = cmActionSearch));

  ProgramId := AppDefine('Проба', 2, 2, @BlankDraw);
  Check('тестову програму створено', ProgramId >= AppFirstUser);
  Check('д╕ю з дозволеним Ctrl+F заре╓стровано',
    AppAction(ProgramId, 'sample.find', 'Д╕я', 'Знайти', 'ctrl+f', @FindActionRun));

  { Ctrl+Shift+P в╕дкрива╓ системне в╕кно; пошук набира╓ться укра╖нською
    через ф╕зичн╕ клав╕ш╕ p-y-f-q-n-b, що дають "Знайти" у ЙЦУКЕН. }
  SendKey(Ord('p'), modCtrl or modShift);
  Check('Ctrl+Shift+P в╕дкрива╓ пошук', Wm.ActionSearchId <> 0);
  Check('порожн╕й запит показу╓ п╕дказку, а не порожн╕й список',
    (Wm.ActionSearch.Count = 0) and (Pos('Введ╕ть', ListRow(0)) = 1));
  SendKey(Ord('p'), modShift); { З }
  TypeUk('yfqnb');
  Check('укра╖нська розкладка дала точний запит',
    ActionSearchQueryOf(Wm.ActionSearchDlg) = 'Знайти');
  Check('глобальний пошук знаходить д╕ю за укра╖нським п╕дписом',
    (Wm.ActionSearch.Count = 1) and (Pos('Проба: Знайти', ListRow(0)) = 1));
  Check('результат показу╓ затверджене сполучення Ctrl+F',
    Pos('Ctrl+F', ListRow(0)) > 0);

  SendKey(kEnter, 0);
  Check('Enter закрива╓ пошук', Wm.ActionSearchId = 0);
  Check('пошук в╕дкрива╓ AppDefine-в╕кно перед виконанням',
    WmFindApp(Wm, ProgramId) >= 0);
  Check('Enter викону╓ д╕ю через AppDispatch', ActionRuns = 1);

  { Перев╕ря╓мо системний AppAdopt: результат активу╓ в╕кно-власник ╕
    переда╓ системну команду тому самому Core.RunAction. }
  SystemApp := AppAdopt('Панель налаштувань', 2, 0);
  Check('системну програму AppAdopt заре╓стровано',
    SystemApp = 2);
  Check('системну д╕ю оголошено',
    AppCommand(SystemApp, 'test.settings', 'Система',
      'В╕дкрити налаштування', '', cmSettings));
  AppBuildMenu(Wm, SystemApp);

  SendKey(Ord('p'), modCtrl or modShift);
  Check('повторне в╕дкриття пошуку працю╓', Wm.ActionSearchId <> 0);
  SetQuery('test.settings');
  Check('закрита AppAdopt-програма да╓ видимий disabled результат',
    (Wm.ActionSearch.Count = 1) and not Wm.ActionSearch.Entries[0].Enabled and
    (Pos('в╕дкрийте програму', ListRow(0)) > 0));
  SendKey(kEnter, 0);
  Check('Enter не викону╓ д╕ю без в╕кна-власника',
    (Wm.ActionSearchId <> 0) and (Wm.SetId = 0));
  SendKey(kEsc, 0);
  Check('пошук можна скасувати п╕сля disabled результату',
    Wm.ActionSearchId = 0);

  Check('в╕кно-власник системно╖ д╕╖ в╕дкрива╓ться',
    WmAdd(Wm, 24, 30, 120, 80, 0, 'Панель налаштувань', SystemApp));
  WmMenuReload(Wm);
  SendKey(Ord('p'), modCtrl or modShift);
  SetQuery('test.settings');
  Check('в╕дкрита AppAdopt-програма робить д╕ю доступною',
    (Wm.ActionSearch.Count = 1) and Wm.ActionSearch.Entries[0].Enabled);
  SendKey(kEnter, 0);
  Check('системна д╕я йде через Core.RunAction',
    (Wm.ActionSearchId = 0) and (Wm.SetId <> 0));

  { Обр╕зка: зб╕г╕в б╕льше, н╕ж рядк╕в в╕кна, тож останн╕й рядок списку
    познача╓ обр╕зку, а не мовчки губить решту. }
  GroupId := AppDefine('Гурт', 2, 2, @BlankDraw);
  for I := 1 to ActionSearchRows + 1 do
  begin
    { П╕дпис збира╓мо в ShortString: лише так кирилиця лиша╓ться байтами
      KOI8-U. У string склеювання з IntToStr перекодову╓ ╖╖ в UTF-8, ╕ пошук за
      укра╖нським запитом не знаходить власних д╕й. }
    Cap := 'Зразок ' + IntToStr(I);
    AppAction(GroupId, 'group.item' + IntToStr(I), 'Д╕я', Cap, '', @FindActionRun);
  end;
  SendKey(Ord('p'), modCtrl or modShift);
  SetQuery('Зразок');
  Check('список обр╕зано до рядк╕в в╕кна',
    Wm.ActionSearch.Count = ActionSearchRows);
  Check('обр╕зка позначена, а не прихована',
    Wm.ActionSearch.Truncated and
    (Wm.ActionSearch.Matched = ActionSearchRows + 1) and
    (Pos('...', ListRow(ActionSearchRows)) = 1));
  SendKey(kEsc, 0);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
