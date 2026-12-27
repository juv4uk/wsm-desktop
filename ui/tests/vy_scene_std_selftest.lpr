{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Меню стола бере стандартні пункти з єдиної таблиці (#1700). Перевіряє дві речі:
  (1) у меню, яке будує сцена, кожен стандартний пункт має підпис, підказку клавіші й код
  дії рівно з таблиці `vy_cmd`, у порядку таблиці, і жодного пункту з тим самим підписом,
  але іншим кодом; (2) у джерелі сцени немає власної копії цих рядків - тобто другої
  таблиці стандартних команд не з'явилося знову. }
program vy_scene_std_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}


uses
  vy_wm_types,
  SysUtils, vy_wm, vy_events, vy_frame, vy_app, vy_scene, vy_cmd;

const
  { Пункти вікна, які стіл показує з таблиці, у тому порядку, у якому їх видно.
    True - пункт відкриває вікно, тож підпис у меню з трикрапкою. }
  WindowIds: array[0..8] of string = (
    'zoom', 'next-window', 'attention', 'task-manager', 'files',
    'dashboard', 'settings', 'home-view', 'action-search');
  WindowOpens: array[0..8] of Boolean = (
    False, False, True, True, True, True, True, False, True);
  WindowCount = 9;

{ Заголовок групи "Правка" не є стандартною командою, тож він лишається тут. Тип string,
  а не голий літерал: поле MenuName це ShortString, і порівняння з літералом ішло б через
  перекодування (на ASCII-локалі воно хибне). }
var
  EditMenuTitle: string = 'Правка';

var
  Wm: TWm;
  F: TFrame;
  Src: string;
  RibbonFile, RibbonWindow: string;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if Cond then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

function ReadSource(const Name: string; var Text2: string): Boolean;
var
  F2: Text;
  Line: string;
begin
  Text2 := '';
  ReadSource := False;
  if not FileExists(Name) then
    Exit;
  ReadSource := True;
  Assign(F2, Name);
  Reset(F2);
  try
    while not Eof(F2) do
    begin
      ReadLn(F2, Line);
      Text2 := Text2 + Line + #10;
    end;
  finally
    Close(F2);
  end;
end;

{ Підпис, який мусить бути в меню для цього стандартного запису. }
function ExpectedCaption(Index: LongInt; OpensWindow: Boolean): string;
begin
  ExpectedCaption := StandardCaption(Index);
  if OpensWindow and ((Length(ExpectedCaption) < 3) or
    (Copy(ExpectedCaption, Length(ExpectedCaption) - 2, 3) <> '...')) then
    ExpectedCaption := ExpectedCaption + '...';
end;

function MenuTitle(App, Menu: LongInt): string;
begin
  MenuTitle := Wm.Apps[App].MenuName[Menu];
end;

function ItemText(Menu, Slot: LongInt): string;
begin
  ItemText := Wm.Apps[0].MenuItems[Menu, Slot].Text;
end;

function ItemHint(Menu, Slot: LongInt): string;
begin
  ItemHint := Wm.Apps[0].MenuItems[Menu, Slot].Hint;
end;

function ItemCmd(Menu, Slot: LongInt): LongInt;
begin
  ItemCmd := Wm.Apps[0].MenuItems[Menu, Slot].Cmd;
end;

{ Скільки пунктів меню несуть цей підпис, але інший код дії: це і є ознака другої копії. }
function ForeignCaption(const Caption: string; Cmd: LongInt): LongInt;
var
  M, I: LongInt;
begin
  ForeignCaption := 0;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[0].MenuCount[M] - 1 do
      if (ItemText(M, I) = Caption) and (ItemCmd(M, I) <> Cmd) and
        (ItemCmd(M, I) <> MiSeparator) then
        Inc(ForeignCaption);
end;

procedure CheckWindowMenu;
var
  I, S, Slot, Last: LongInt;
  Ok: Boolean;
begin
  S := StandardIndex('attention');
  Check('таблиця знає пункт "Увага"', S >= 0);

  { Пункти вікна: два перші, розділювач, далі решта в порядку таблиці. }
  Slot := 0;
  for I := 0 to WindowCount - 1 do
  begin
    S := StandardIndex(WindowIds[I]);
    Check('таблиця знає пункт ' + WindowIds[I], S >= 0);
    if S < 0 then
      Continue;
    if WindowIds[I] = 'attention' then
    begin
      Check('перед "Увага" стоїть розділювач', ItemCmd(2, Slot) = MiSeparator);
      Inc(Slot);
    end;
    Ok := (ItemText(2, Slot) = ExpectedCaption(S, WindowOpens[I])) and
      (ItemHint(2, Slot) = StandardHintText(S)) and
      (ItemCmd(2, Slot) = StandardActionCode(S));
    Check('пункт "' + ExpectedCaption(S, WindowOpens[I]) + '" з таблиці: підпис, клавіша, дія', Ok);
    Inc(Slot);
  end;

  { Між стандартними пунктами й "Док" стоять лише пункти запуску програм. }
  Last := Wm.Apps[0].MenuCount[2] - 1;
  Check('"Док" стоїть останнім', (Last > Slot) and
    (ItemText(2, Last) = StandardCaption(StandardIndex('dock'))));
  Check('"Док" з таблиці: клавіша й дія',
    (ItemHint(2, Last) = StandardHintText(StandardIndex('dock'))) and
    (ItemCmd(2, Last) = StandardActionCode(StandardIndex('dock'))));
  Ok := True;
  for I := Slot to Last - 1 do
    if ItemCmd(2, I) < CmdLaunch then
      Ok := False;
  Check('між "Знайти дію..." і "Док" лише запуск програм', Ok);
end;

procedure CheckFileMenu;
var
  S: LongInt;
begin
  Check('меню стола має заголовки з таблиці',
    (MenuTitle(0, 0) = RibbonFile) and (MenuTitle(0, 2) = RibbonWindow));
  S := StandardIndex('quit');
  Check('таблиця знає пункт "Вийти"', S >= 0);
  if S < 0 then
    Exit;
  { "Вийти" - перший пункт меню файлу; далі йде група живлення, яку додає
    AppendSystemPowerActions, а не ця смуга. }
  Check('меню файлу не порожнє', Wm.Apps[0].MenuCount[0] > 0);
  Check('"Вийти" у меню файлу з таблиці: підпис, без клавіші, дія',
    (ItemText(0, 0) = StandardCaption(S)) and
    (ItemHint(0, 0) = StandardHintText(S)) and
    (ItemCmd(0, 0) = StandardActionCode(S)));
  Check('на столі без вікон немає "Закрити вікно"', ForeignCaption(StandardCaption(S), StandardActionCode(S)) = 0);
end;

procedure CheckShowcase;
var
  S: LongInt;
  I, M: LongInt;
  Ok: Boolean;
begin
  { Демо-вікна мають "Закрити вікно" і вимкнену групу "Правка". }
  BuildShowcase(Wm, F);
  S := StandardIndex('close');
  Check('таблиця знає пункт "Закрити вікно"', S >= 0);
  if S < 0 then
    Exit;
  Ok := False;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[1].MenuCount[M] - 1 do
      if (Wm.Apps[1].MenuItems[M, I].Cmd = StandardActionCode(S)) and
        (Wm.Apps[1].MenuItems[M, I].Text = StandardCaption(S)) and
        (Wm.Apps[1].MenuItems[M, I].Hint = StandardHintText(S)) then
        Ok := True;
  Check('демо-вікно: "Закрити вікно" з таблиці', Ok);
  Check('демо-вікно має заголовок "Правка"', MenuTitle(1, 1) = EditMenuTitle);
  Check('у "Правці" чотири вимкнені пункти', (Wm.Apps[1].MenuCount[1] = 4) and
    (Wm.Apps[1].MenuItems[1, 0].Cmd = MiDisabled));
end;

procedure CheckNoSecondTable;
var
  I: LongInt;
begin
  { Жоден стандартний підпис не живе в меню стола з чужим кодом дії. }
  for I := 0 to StandardCount - 1 do
    Check('немає другої копії пункту ' + StandardId(I),
      ForeignCaption(StandardCaption(I), StandardActionCode(I)) = 0);
end;

begin
  Checks := 0;
  Failures := 0;
  RibbonFile := StdRibbonFile;
  RibbonWindow := StdRibbonWindow;

  BuildStartDesktop(Wm, F);
  CheckFileMenu;
  CheckWindowMenu;
  CheckNoSecondTable;
  CheckShowcase;

  { Другої таблиці немає й у джерелі: підказки й підписи живуть у vy_cmd. }
  if not ReadSource('src/vy_scene.pas', Src) then
    if not ReadSource('ui/src/vy_scene.pas', Src) then
      ReadSource('../ui/src/vy_scene.pas', Src);
  Check('джерело сцени доступне для перевірки', Src <> '');
  if Src <> '' then
  begin
    Check('у сцені немає власної копії підказки Alt+F4', Pos('Alt+F4', Src) = 0);
    Check('у сцені немає власної копії підказки Super+Up', Pos('Super+Up', Src) = 0);
    Check('у сцені немає власної копії підказки Alt+Tab', Pos('Alt+Tab', Src) = 0);
    Check('у сцені немає власної копії підказки Ctrl+Alt+Del', Pos('Ctrl+Alt+Del', Src) = 0);
    Check('у сцені немає власної копії підказки Ctrl+Shift+Esc', Pos('Ctrl+Shift+Esc', Src) = 0);
    Check('у сцені немає власної копії підказки Super+E', Pos('Super+E', Src) = 0);
    Check('у сцені немає власної копії підказки Ctrl+Shift+P', Pos('Ctrl+Shift+P', Src) = 0);
    Check('у сцені немає власної копії підпису "Розгорнути"', Pos('''Розгорнути''', Src) = 0);
    Check('у сцені немає власної копії підпису "Наступне вікно"', Pos('''Наступне вікно''', Src) = 0);
    Check('у сцені немає власної копії підпису "Диспетчер завдань"', Pos('''Диспетчер завдань', Src) = 0);
    Check('у сцені немає власної копії підпису "Командер"', Pos('''Командер', Src) = 0);
    Check('у сцені немає власної копії підпису "Щиток"', Pos('''Щиток', Src) = 0);
    Check('у сцені немає власної копії підпису "Стіл на місце"', Pos('''Стіл на місце''', Src) = 0);
    Check('у сцені немає власної копії підпису "Знайти дію"', Pos('''Знайти дію', Src) = 0);
  end;

  WriteLn;
  if Failures = 0 then
  begin
    WriteLn('vy_scene_std selftest: ', Checks, ' перевірок, 0 помилок');
    WriteLn('SCENE-STD-SELFTEST-PASS');
    Halt(0);
  end;
  WriteLn('vy_scene_std selftest: ', Checks, ' перевірок, ', Failures, ' помилок');
  Halt(1);
end.
