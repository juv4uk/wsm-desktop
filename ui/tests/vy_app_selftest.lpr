{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Каркас програм: програма з каркасу одразу має вікно, стрічку меню, клавіші й вуса.
  З параметром --selftest ФАЙЛ.pbm додатково зберігає кадр із вусами. }
program vy_app_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_star, vy_app, vy_actions, vy_lichylnyk, vy_editor, vy_out;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

{ Команда пункту меню активної програми за підписом; MiDisabled - 100 означає «нема». }
function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

procedure Nothing;
begin
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

var
  P, W, X, Y, Q, R, S, I: LongInt;
  ReasonApp, ReasonIndex: LongInt;
  ReasonRegistry: PActionRegistry;
  LongText: string;
begin
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := LichylnykRegister;
  Check('програму зареєстровано один раз', (P = AppFirstUser) and (AppCount = 1));
  Check('пункт запуску в меню столу', MenuCmd('Лічильник...') = CmdLaunch);

  AppOpen(Wm, P, Dmg);
  Check('є вікно й власна стрічка меню', (WmFindApp(Wm, P) >= 0) and
    (ActiveApp(Wm) = P) and (MenuCmd('Додати один') = CmdAppBase + 1));
  Check('пункт без змісту вимкнений', MenuCmd('Відняти один') = MiDisabled);
  Check('система додає «Закрити вікно»', MenuCmd('Закрити вікно') = cmClose);

  Send(MakeKey(kUp, 0));
  Send(MakeKey(kUp, 0));
  Check('власні клавіші програми', LichylnykValue = 2);
  Check('стан меню оновлено', MenuCmd('Відняти один') = CmdAppBase + 2);

  WmPostAppCmd(Wm, P, CmdAppBase + 1);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда меню виконується', LichylnykValue = 3);

  Send(MakeKey(Ord('n'), modCtrl));
  Check('скорочення з меню', LichylnykValue = 0);

  W := WmFindApp(Wm, P);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  Check('вуса програми: лише доступні дії', Wm.StarOpen and (Wm.StarMenu[0] = stMenuApp) and
    (StarItemCount(stMenuApp) = 1) and (StarItem(stMenuApp, 0).Text = 'Додати один'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  if (ParamCount >= 2) then
  begin
    WmPaintAll(Wm, F);
    Check('знімок записано', WritePbm(F, ParamStr(2)) = '');
  end;
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('дію з вуса виконано', (LichylnykValue = 1) and not Wm.StarOpen);

  Check('незатверджену комбінацію відхилено',
    not AppAction(P, 'count.bad', 'Правка', 'Погана', 'alt+f4', @Nothing) and (AppError <> ''));
  Check('повторну комбінацію відхилено',
    not AppAction(P, 'count.dup', 'Правка', 'Дубль', 'ctrl+n', @Nothing) and (AppError <> ''));

  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kUp, 0));
  Check('після закриття клавіші не доходять', LichylnykValue = 1);

  { Наявні програми з власним вікном: та сама стрічка меню й вуса. }
  Check('редактор відкрито', EditorRequestOpen(Wm, 'zrazok.pas', Dmg));
  WmMenuReload(Wm);
  Check('меню редактора з каркасу', AppDeclared(AppEditor) and
    (MenuCmd('Зібрати') = EditorCmdBuild) and (MenuCmd('Вставити') = EditorCmdPaste) and
    (MenuCmd('Закрити вікно') = cmClose) and (MenuCmd('Увага...') = cmAttention));
  W := WmFindApp(Wm, AppEditor);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  Check('вуса редактора: обрані дії', Wm.StarOpen and (StarItemCount(stMenuApp) = 5) and
    (StarItem(stMenuApp, 0).Text = 'Копіювати') and (StarItem(stMenuApp, 3).Text = 'Зберегти'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('вус редактора ставить його команду в чергу', (Wm.AppCmdN = 1) and
    (Wm.AppCmdApp[0] = AppEditor) and (Wm.AppCmdId[0] = EditorCmdCopy));

  { Граничні контракти Lisa-подібної стрічки меню:
    реєстрація не може успішно приховати дію, яку не вміщує меню. }
  LongText := StringOfChar('N', 32);
  Check('довга назва програми відхиляється',
    AppDefine(LongText, 2, 2, @BlankDraw) < 0);
  Q := AppDefine('Межа Файл', 2, 2, @BlankDraw);
  Check('програму межі Файл створено', Q = AppFirstUser + 1);
  LongText := StringOfChar('M', 32);
  Check('заголовок меню понад 31 байт відхиляється',
    not AppAction(Q, 'long.menu', LongText, 'Дія', '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('C', 64);
  Check('підпис меню понад 63 байти відхиляється',
    not AppAction(Q, 'long.caption', 'Файл', LongText, '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('i', 64);
  Check('ідентифікатор понад 63 байти відхиляється',
    not AppAction(Q, LongText, 'Файл', 'Дія', '', @Nothing) and (AppError <> ''));

  for I := 1 to 14 do
    Check('реєструється пункт Файл ' + IntToStr(I),
      AppAction(Q, 'file.' + IntToStr(I), 'Файл', 'Пункт ' + IntToStr(I), '', @Nothing));
  Check('пункт понад місткість Файл відхиляється',
    not AppAction(Q, 'file.overflow', 'Файл', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, Q);
  Check('Файл містить усі 14 дій і два системні пункти',
    Wm.Apps[Q].MenuCount[0] = MenuItemMax);
  Check('останній зареєстрований пункт Файл не загубився',
    Wm.Apps[Q].MenuItems[0, 13].Text = 'Пункт 14');

  R := AppDefine('Межа рисок', 2, 2, @BlankDraw);
  Check('програму межі рисок створено', R = AppFirstUser + 2);
  for I := 1 to 8 do
    Check('реєструється пункт інструментів ' + IntToStr(I),
      AppAction(R, 'tool.' + IntToStr(I), 'Інструменти',
        'Інструмент ' + IntToStr(I), '', @Nothing));
  for I := 1 to 4 do
  begin
    AppSeparator(R);
    Check('реєструється пункт після риски ' + IntToStr(I),
      AppAction(R, 'tool.sep.' + IntToStr(I), 'Інструменти',
        'Після риски ' + IntToStr(I), '', @Nothing));
  end;
  AppSeparator(R);
  Check('розділювач враховується в ліміті меню',
    not AppAction(R, 'tool.overflow', 'Інструменти', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, R);
  Check('меню інструментів не перевищує 16 елементів',
    Wm.Apps[R].MenuCount[1] = MenuItemMax);
  Check('останній пункт після розділювача не загубився',
    Wm.Apps[R].MenuItems[1, 15].Text = 'Після риски 4');

  S := AppDefine('Межа заголовків', 2, 2, @BlankDraw);
  Check('програму межі заголовків створено', S = AppFirstUser + 3);
  for I := 1 to MenuTitles - 2 do
    Check('реєструється заголовок ' + IntToStr(I),
      AppAction(S, 'header.' + IntToStr(I), 'Розділ ' + IntToStr(I),
        'Пункт ' + IntToStr(I), '', @Nothing));
  Check('дев’ятий власний заголовок відхиляється',
    not AppAction(S, 'header.overflow', 'Розділ 9', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, S);
  for I := 1 to MenuTitles - 2 do
    Check('заголовок збережений ' + IntToStr(I),
      Wm.Apps[S].MenuName[I] = 'Розділ ' + IntToStr(I));
  Check('останнім лишається системне меню Вікно',
    Wm.Apps[S].MenuName[MenuTitles - 1] = 'Вікно');

  { Причина доступності є станом дії: її зміна не губиться, коли сама
    дія лишається вимкненою. }
  ReasonApp := AppDefine('Причини дій', 2, 2, @BlankDraw);
  Check('програму причин створено', ReasonApp = AppFirstUser + 4);
  Check('дію з причиною зареєстровано',
    AppAction(ReasonApp, 'reason.dynamic', 'Стан', 'Дія', '', @Nothing));
  Check('першу причину записано',
    AppEnable(ReasonApp, 'reason.dynamic', False, 'перша причина'));
  Check('нову причину прийнято без зміни доступності',
    AppEnable(ReasonApp, 'reason.dynamic', False, 'друга причина'));
  ReasonRegistry := AppActionRegistry(ReasonApp);
  ReasonIndex := -1;
  if ReasonRegistry <> nil then
    ReasonIndex := ActionRegistryFindId(ReasonRegistry^, 'reason.dynamic');
  Check('реєстр містить актуальну причину вимкнення',
    (ReasonRegistry <> nil) and (ReasonIndex >= 0) and
    (ReasonRegistry^.Items[ReasonIndex].DisabledReason = 'друга причина'));
  AppBuildMenu(Wm, ReasonApp);
  Check('глобальне меню показує актуальну причину вимкненої дії',
    (Wm.Apps[ReasonApp].MenuItems[1, 0].Cmd = MiDisabled) and
    (Wm.Apps[ReasonApp].MenuItems[1, 0].Hint = 'друга причина'));

  WriteLn('Перевірок: ', Checks, ', невдач: ', Fails);
  if Fails > 0 then
    Halt(1);
end.
