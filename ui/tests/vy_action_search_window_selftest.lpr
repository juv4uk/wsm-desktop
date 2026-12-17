{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Наскрізний тест глобального пошуку дій: українська клавіатура → реєстр → Core. }
program vy_action_search_window_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_wm, vy_events,
  vy_cmd, vy_core, vy_scene, vy_app, vy_actions, vy_layout;

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Checks, Failures, ProgramId, SystemApp: LongInt;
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

begin
  Checks := 0;
  Failures := 0;
  ActionRuns := 0;
  Damage := nil;
  LayoutCur := LayoutUk;
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, Frame);

  Check('стіл має пункт «Знайти дію...» у глобальному меню',
    MenuHasCaption(0, 2, 'Знайти дію...', cmActionSearch));

  ProgramId := AppDefine('Проба', 2, 2, @BlankDraw);
  Check('тестову програму створено', ProgramId >= AppFirstUser);
  Check('дію з дозволеним Ctrl+F зареєстровано',
    AppAction(ProgramId, 'sample.find', 'Дія', 'Знайти', 'ctrl+f', @FindActionRun));

  { Ctrl+Shift+P відкриває системне вікно; пошук набирається українською
    через фізичні клавіші p-y-f-q-n-b, що дають «Знайти» у ЙЦУКЕН. }
  SendKey(Ord('p'), modCtrl or modShift);
  Check('Ctrl+Shift+P відкриває пошук', Wm.ActionSearchId <> 0);
  SendKey(Ord('p'), modShift); { З }
  TypeUk('yfqnb');
  Check('українська розкладка дала точний запит',
    DlgFieldText(Wm.ActionSearchDlg, 1) = 'Знайти');
  Check('глобальний пошук знаходить дію за українським підписом',
    (Wm.ActionSearchCount = 1) and
    (Pos('Проба: Знайти', Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Items[0]) = 1));
  Check('результат показує затверджене сполучення Ctrl+F',
    Pos('Ctrl+F', Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Items[0]) > 0);

  SendKey(kEnter, 0);
  Check('Enter закриває пошук', Wm.ActionSearchId = 0);
  Check('пошук відкриває AppDefine-вікно перед виконанням',
    WmFindApp(Wm, ProgramId) >= 0);
  Check('Enter виконує дію через AppDispatch', ActionRuns = 1);

  { Перевіряємо системний AppAdopt: результат активує вікно-власник і
    передає системну команду тому самому Core.RunAction. }
  SystemApp := AppAdopt('Панель налаштувань', 2, 0);
  Check('системну програму AppAdopt зареєстровано',
    SystemApp = 2);
  Check('системну дію оголошено',
    AppCommand(SystemApp, 'test.settings', 'Система',
      'Відкрити налаштування', '', cmSettings));
  AppBuildMenu(Wm, SystemApp);

  SendKey(Ord('p'), modCtrl or modShift);
  Check('повторне відкриття пошуку працює', Wm.ActionSearchId <> 0);
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text := 'test.settings';
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Caret :=
    Length(Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text);
  SendKey(kLeft, 0);
  Check('закрита AppAdopt-програма дає видимий disabled результат',
    (Wm.ActionSearchCount = 1) and not Wm.ActionSearchEntries[0].Enabled and
    (Pos('відкрийте програму',
      Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Items[0]) > 0));
  SendKey(kEnter, 0);
  Check('Enter не виконує дію без вікна-власника',
    (Wm.ActionSearchId <> 0) and (Wm.SetId = 0));
  SendKey(kEsc, 0);
  Check('пошук можна скасувати після disabled результату',
    Wm.ActionSearchId = 0);

  Check('вікно-власник системної дії відкривається',
    WmAdd(Wm, 24, 30, 120, 80, 0, 'Панель налаштувань', SystemApp));
  WmMenuReload(Wm);
  SendKey(Ord('p'), modCtrl or modShift);
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text := 'test.settings';
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Caret :=
    Length(Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text);
  SendKey(kLeft, 0);
  Check('відкрита AppAdopt-програма робить дію доступною',
    (Wm.ActionSearchCount = 1) and Wm.ActionSearchEntries[0].Enabled);
  SendKey(kEnter, 0);
  Check('системна дія йде через Core.RunAction',
    (Wm.ActionSearchId = 0) and (Wm.SetId <> 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
