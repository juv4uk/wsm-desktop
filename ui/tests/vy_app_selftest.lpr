{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Каркас програм: програма з каркасу одразу ма╓ в╕кно, стр╕чку меню, клав╕ш╕ й вуса.
  З параметром --selftest ФАЙЛ.pbm додатково збер╕га╓ кадр ╕з вусами. }
program vy_app_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_star, vy_app, vy_lichylnyk, vy_desk_app, vy_editor, vy_out;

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

{ Команда пункту меню активно╖ програми за п╕дписом; MiDisabled - 100 означа╓ "нема". }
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
  LongText: string;
begin
  { Внутр╕шн╕й текст самотесту - KOI8-U (л╕терали CP21866). Локаль ранера да╓
    CP_NONE, ╕ текст, з╕браний у рантайм╕, перекодовувався ╕накше за л╕терали.
    Ф╕ксу╓мо стор╕нку явно, щоб п╕дписи меню зб╕галися побайтово. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  Check('ст╕л: глобальна power-група присутня й без backend-а вимкнена',
    (Wm.Apps[0].MenuCount[0] = 4) and
    (Wm.Apps[0].MenuItems[0, 2].Text = 'Перезавантажити') and
    (Wm.Apps[0].MenuItems[0, 2].Cmd = MiDisabled) and
    (Wm.Apps[0].MenuItems[0, 2].Hint = 'Потр╕бне ядро') and
    (Wm.Apps[0].MenuItems[0, 3].Text = 'Вимкнути') and
    (Wm.Apps[0].MenuItems[0, 3].Cmd = MiDisabled));
  P := LichylnykRegister;
  Check('Л╕чильник, Ст╕л, Диски, Служби й Мережа заре╓строван╕',
    (P = AppFirstUser) and (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  Check('Ст╕л ╓ в загальному меню запуску',
    MenuCmd('Ст╕л...') = CmdLaunch + 1);
  Check('пункт запуску в меню столу', MenuCmd('Л╕чильник...') = CmdLaunch);

  AppOpen(Wm, P, Dmg);
  Check('╓ в╕кно й власна стр╕чка меню', (WmFindApp(Wm, P) >= 0) and
    (ActiveApp(Wm) = P) and (MenuCmd('Додати один') = CmdAppBase + 1));
  Check('пункт без зм╕сту вимкнений', MenuCmd('В╕дняти один') = MiDisabled);
  Check('глобальна power-група доступна з в╕кна програми',
    (MenuCmd('Перезавантажити') = MiDisabled) and
    (MenuCmd('Вимкнути') = MiDisabled));
  Check('система дода╓ "Закрити в╕кно"', MenuCmd('Закрити в╕кно') = cmClose);

  Send(MakeKey(kUp, 0));
  Send(MakeKey(kUp, 0));
  Check('власн╕ клав╕ш╕ програми', LichylnykValue = 2);
  Check('стан меню оновлено', MenuCmd('В╕дняти один') = CmdAppBase + 2);

  WmPostAppCmd(Wm, P, CmdAppBase + 1);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда меню викону╓ться', LichylnykValue = 3);

  Send(MakeKey(Ord('n'), modCtrl));
  Check('скорочення з меню', LichylnykValue = 0);

  W := WmFindApp(Wm, P);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  Check('вуса програми: лише доступн╕ д╕╖', Wm.StarOpen and (Wm.StarMenu[0] = stMenuApp) and
    (StarItemCount(stMenuApp) = 1) and (StarItem(stMenuApp, 0).Text = 'Додати один'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  if (ParamCount >= 2) then
  begin
    WmPaintAll(Wm, F);
    Check('зн╕мок записано', WritePbm(F, ParamStr(2)) = '');
  end;
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('д╕ю з вуса виконано', (LichylnykValue = 1) and not Wm.StarOpen);

  Check('незатверджену комб╕нац╕ю в╕дхилено',
    not AppAction(P, 'count.bad', 'Правка', 'Погана', 'alt+f4', @Nothing) and (AppError <> ''));
  Check('повторну комб╕нац╕ю в╕дхилено',
    not AppAction(P, 'count.dup', 'Правка', 'Дубль', 'ctrl+n', @Nothing) and (AppError <> ''));

  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kUp, 0));
  Check('п╕сля закриття клав╕ш╕ не доходять', LichylnykValue = 1);

  { Наявн╕ програми з власним в╕кном: та сама стр╕чка меню й вуса. }
  Check('редактор в╕дкрито', EditorRequestOpen(Wm, 'zrazok.pas', Dmg));
  WmMenuReload(Wm);
  Check('меню редактора з каркасу', AppDeclared(AppEditor) and
    (MenuCmd('З╕брати') = EditorCmdBuild) and (MenuCmd('Вставити') = EditorCmdPaste) and
    (MenuCmd('Закрити в╕кно') = cmClose) and (MenuCmd('Увага...') = cmAttention));
  W := WmFindApp(Wm, AppEditor);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  { "Зберегти" нема╓ навмисно: файл щойно в╕дкрито, зм╕н нема╓, ╕ пункт, що
    н╕чого не зробить, у вуса не потрапля╓ (меню збира╓ лише доступн╕ д╕╖). }
  Check('вуса редактора: обран╕ д╕╖', Wm.StarOpen and (StarItemCount(stMenuApp) = 4) and
    (StarItem(stMenuApp, 0).Text = 'Коп╕ювати') and (StarItem(stMenuApp, 3).Text = 'З╕брати'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('вус редактора ставить його команду в чергу', (Wm.AppCmdN = 1) and
    (Wm.AppCmdApp[0] = AppEditor) and (Wm.AppCmdId[0] = EditorCmdCopy));

  { Граничн╕ контракти Lisa-под╕бно╖ стр╕чки меню:
    ре╓страц╕я не може усп╕шно приховати д╕ю, яку не вм╕щу╓ меню. }
  LongText := StringOfChar('N', 32);
  Check('довга назва програми в╕дхиля╓ться',
    AppDefine(LongText, 2, 2, @BlankDraw) < 0);
  Q := AppDefine('Межа Файл', 2, 2, @BlankDraw);
  Check('програму меж╕ Файл створено', Q = AppFirstUser + 5);
  LongText := StringOfChar('M', 32);
  Check('заголовок меню понад 31 байт в╕дхиля╓ться',
    not AppAction(Q, 'long.menu', LongText, 'Д╕я', '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('C', 64);
  Check('п╕дпис меню понад 63 байти в╕дхиля╓ться',
    not AppAction(Q, 'long.caption', 'Файл', LongText, '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('i', 64);
  Check('╕дентиф╕катор понад 63 байти в╕дхиля╓ться',
    not AppAction(Q, LongText, 'Файл', 'Д╕я', '', @Nothing) and (AppError <> ''));

  for I := 1 to 11 do
    Check('ре╓стру╓ться пункт Файл ' + IntToStr(I),
      AppAction(Q, 'file.' + IntToStr(I), 'Файл', 'Пункт ' + IntToStr(I), '', @Nothing));
  Check('пункт понад м╕стк╕сть Файл в╕дхиля╓ться',
    not AppAction(Q, 'file.overflow', 'Файл', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, Q);
  Check('Файл резерву╓ м╕сце для power-групи й закриття в╕кна',
    Wm.Apps[Q].MenuCount[0] = MenuItemMax);
  Check('останн╕й власний пункт Файл не загубився',
    Wm.Apps[Q].MenuItems[0, 10].Text = 'Пункт 11');
  Check('системн╕ д╕╖ додан╕ п╕сля власних команд',
    (Wm.Apps[Q].MenuItems[0, 12].Text = 'Перезавантажити') and
    (Wm.Apps[Q].MenuItems[0, 12].Cmd = MiDisabled) and
    (Wm.Apps[Q].MenuItems[0, 13].Text = 'Вимкнути') and
    (Wm.Apps[Q].MenuItems[0, 13].Cmd = MiDisabled));

  R := AppDefine('Межа рисок', 2, 2, @BlankDraw);
  Check('програму меж╕ рисок створено', R = AppFirstUser + 6);
  for I := 1 to 8 do
    Check('ре╓стру╓ться пункт ╕нструмент╕в ' + IntToStr(I),
      AppAction(R, 'tool.' + IntToStr(I), '╤нструменти',
        '╤нструмент ' + IntToStr(I), '', @Nothing));
  for I := 1 to 4 do
  begin
    AppSeparator(R);
    Check('ре╓стру╓ться пункт п╕сля риски ' + IntToStr(I),
      AppAction(R, 'tool.sep.' + IntToStr(I), '╤нструменти',
        'П╕сля риски ' + IntToStr(I), '', @Nothing));
  end;
  AppSeparator(R);
  Check('розд╕лювач врахову╓ться в л╕м╕т╕ меню',
    not AppAction(R, 'tool.overflow', '╤нструменти', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, R);
  Check('меню ╕нструмент╕в не перевищу╓ 16 елемент╕в',
    Wm.Apps[R].MenuCount[1] = MenuItemMax);
  Check('останн╕й пункт п╕сля розд╕лювача не загубився',
    Wm.Apps[R].MenuItems[1, 15].Text = 'П╕сля риски 4');

  S := AppDefine('Межа заголовк╕в', 2, 2, @BlankDraw);
  Check('програму меж╕ заголовк╕в створено', S = AppFirstUser + 7);
  for I := 1 to MenuTitles - 2 do
    Check('ре╓стру╓ться заголовок ' + IntToStr(I),
      AppAction(S, 'header.' + IntToStr(I), 'Розд╕л ' + IntToStr(I),
        'Пункт ' + IntToStr(I), '', @Nothing));
  Check('дев''ятий власний заголовок в╕дхиля╓ться',
    not AppAction(S, 'header.overflow', 'Розд╕л 9', 'Зайвий пункт', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, S);
  for I := 1 to MenuTitles - 2 do
    Check('заголовок збережений ' + IntToStr(I),
      Wm.Apps[S].MenuName[I] = 'Розд╕л ' + IntToStr(I));
  Check('останн╕м лиша╓ться системне меню В╕кно',
    Wm.Apps[S].MenuName[MenuTitles - 1] = 'В╕кно');

  WriteLn('Перев╕рок: ', Checks, ', невдач: ', Fails);
  if Fails > 0 then
    Halt(1);
end.
