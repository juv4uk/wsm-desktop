{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Каркас програм: програма з каркасу одразу має вікно, стрічку меню, клавіші й вуса.
  З параметром --selftest ФАЙЛ.pbm додатково зберігає кадр із вусами. }
program vy_app_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_star, vy_app, vy_lichylnyk, vy_optical_dome, vy_editor, vy_out;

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

function FrameHasInk(const AFrame: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to High(AFrame.Bits) do
    if AFrame.Bits[I] <> 0 then
      Exit(True);
end;

function FrameHasInk(const AFrame: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to High(AFrame.Bits) do
    if AFrame.Bits[I] <> 0 then
      Exit(True);
end;

var
  P, OP, W, X, Y, Q, R, S, I: LongInt;
  LongText: string;
  Direction, Reconstructed, InvalidDirection: TOpticalDomeVector;
  Channels, InvalidChannels: TOpticalDomeChannels;
begin
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := LichylnykRegister;
  OP := OpticalDomeRegister;
  Check('дві програми зареєстровано в каркасі',
    (P = AppFirstUser) and (OP = AppFirstUser + 1) and (AppCount = 2));
  Check('пункт запуску Лічильника в меню столу', MenuCmd('Лічильник...') = CmdLaunch);
  Check('пункт запуску Оптичного купола в меню столу',
    MenuCmd('Оптичний купол...') = CmdLaunch + 1);
  Check('повторна реєстрація купола ідемпотентна',
    (OpticalDomeRegister = OP) and (AppCount = 2));

  { Позитивні й негативні свідки математичного ядра. }
  for I := 0 to OpticalDomeDirectionCount - 1 do
  begin
    Check('напрямок доступний ' + IntToStr(I),
      OpticalDomeDirection(I, Direction));
    if not OpticalDomeDirection(I, Direction) then
      Continue;
    Check('п''ять каналів вимірюють ' + IntToStr(I),
      OpticalDomeMeasure(Direction, Channels));
    if OpticalDomeMeasure(Direction, Channels) then
    begin
      Check('вектор відновлюється ' + IntToStr(I),
        OpticalDomeReconstruct(Channels, Reconstructed) and
        (Reconstructed.X = Direction.X) and
        (Reconstructed.Y = Direction.Y) and
        (Reconstructed.Z = Direction.Z));
    end;
  end;

  Check('схід дає додатний +X і +Z',
    OpticalDomeMeasure(
      (X: 6; Y: 0; Z: 8), Channels) and
      (Channels[0] = 6) and (Channels[1] = 0) and
      (Channels[2] = 0) and (Channels[3] = 0) and (Channels[4] = 8));
  Check('захід іде у протилежний -X канал',
    OpticalDomeMeasure(
      (X: -6; Y: 0; Z: 8), Channels) and
      (Channels[0] = 0) and (Channels[1] = 6) and (Channels[4] = 8));

  InvalidDirection.X := 0;
  InvalidDirection.Y := 0;
  InvalidDirection.Z := -10;
  Check('нижня півсфера відхиляється',
    not OpticalDomeMeasure(InvalidDirection, Channels));
  InvalidDirection.X := 1;
  InvalidDirection.Y := 2;
  InvalidDirection.Z := 3;
  Check('ненормований вектор відхиляється',
    not OpticalDomeMeasure(InvalidDirection, Channels));
  InvalidChannels[0] := 11;
  InvalidChannels[1] := 0;
  InvalidChannels[2] := 0;
  InvalidChannels[3] := 0;
  InvalidChannels[4] := 0;
  Check('канал поза межами відхиляється',
    not OpticalDomeReconstruct(InvalidChannels, Reconstructed));

  { Вікно, меню й клавіатура — штатний глобальний каркас, не локальний UI. }
  Check('купола ще немає на столі', WmFindApp(Wm, OP) < 0);
  Check('система відкриває вікно купола', AppOpen(Wm, OP, Dmg));
  Check('вікно належить куполу й активне',
    (WmFindApp(Wm, OP) >= 0) and (ActiveApp(Wm) = OP));
  Check('меню має наступний напрямок', MenuCmd('Наступний напрямок') = CmdAppBase + 1);
  Check('меню має попередній напрямок', MenuCmd('Попередній напрямок') = CmdAppBase);
  Check('меню має «До зеніту»', MenuCmd('До зеніту') = CmdAppBase + 2);

  Check('початковий напрямок — зеніт', OpticalDomeDirectionIndex = 0);
  Send(MakeKey(kRight, 0));
  Check('стрілка вправо переходить до наступного', OpticalDomeDirectionIndex = 1);
  Send(MakeKey(kLeft, 0));
  Check('стрілка вліво повертає назад', OpticalDomeDirectionIndex = 0);
  Send(MakeKey(kEnd, 0));
  Check('End переходить до останнього напрямку',
    OpticalDomeDirectionIndex = OpticalDomeDirectionCount - 1);
  Send(MakeKey(kHome, 0));
  Check('Home повертає до зеніту', OpticalDomeDirectionIndex = 0);

  WmPostAppCmd(Wm, OP, CmdAppBase + 1);
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('пункт меню викликає ту саму дію', OpticalDomeDirectionIndex = 1);
  WmPaintAll(Wm, F);
  Check('вікно купола справді малює кадр',
    (F.Width > 0) and (F.Height > 0) and FrameHasInk(F));
  WmCloseTop(Wm, Dmg);

  AppOpen(Wm, P, Dmg);
  Check('Лічильник після купола відкривається штатно', ActiveApp(Wm) = P);
  Send(MakeKey(kUp, 0));
  Check('дія попередньої програми лишилась працездатною',
    LichylnykValue > 0);
  WmCloseTop(Wm, Dmg);

  { Далі — наявні перевірки спільного каркасу, редактора й меж меню. }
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
  Check('програму межі Файл створено', Q = AppFirstUser + 2);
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
  Check('програму межі рисок створено', R = AppFirstUser + 3);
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
  Check('програму межі заголовків створено', S = AppFirstUser + 4);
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

  WriteLn('Перевірок: ', Checks, ', невдач: ', Fails);
  if Fails > 0 then
    Halt(1);
end.
