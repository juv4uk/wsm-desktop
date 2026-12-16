{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест диспетчера завдань у глобальному каркасі дій. }
program vy_task_manager_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_cmd, vy_core,
  vy_app, vy_actions;

var
  Wm: TWm;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Checks, Failures, TargetId: LongInt;
  Search: TAppSearchResult;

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

function MenuCommand(const Caption: string): LongInt;
var
  Menu, Item: LongInt;
begin
  Result := -100;
  for Menu := 0 to MenuTitles - 1 do
    for Item := 0 to Wm.Apps[AppTaskManager].MenuCount[Menu] - 1 do
      if Wm.Apps[AppTaskManager].MenuItems[Menu, Item].Text = Caption then
        Exit(Wm.Apps[AppTaskManager].MenuItems[Menu, Item].Cmd);
end;

function HasWindow(Id: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then
      Exit(True);
end;

begin
  Checks := 0;
  Failures := 0;
  SetLength(Damage, 0);
  RegInit(Reg);
  RegisterStandard(Reg);

  WriteLn('== Диспетчер завдань: глобальний каркас ==');

  WmInit(Wm, 640, 480);
  WmTaskOpen(Wm, Damage);
  Check('диспетчер має окремий системний AppId',
    (WmFindApp(Wm, AppTaskManager) >= 0) and
    (Wm.Win[WmFindApp(Wm, AppTaskManager)].AppId = AppTaskManager));
  Check('диспетчер зареєстровано у vy_app', AppDeclared(AppTaskManager));
  Check('порожній список вимикає «Перейти»',
    MenuCommand('Перейти') = MiDisabled);
  Check('порожній список вимикає «Закрити вибране»',
    MenuCommand('Закрити вибране') = MiDisabled);

  Search := AppSearchActions('tasks.focus');
  Check('пошук знаходить дію tasks.focus', Search.Count = 1);
  Search := AppSearchActions('Перейти');
  Check('пошук знаходить український підпис', Search.Count = 1);

  Check('тестове вікно створено',
    WmAdd(Wm, 20, 30, 120, 80, 0, 'Тестове вікно', 0));
  TargetId := Wm.Win[Wm.Count - 1].Id;
  WmTaskOpen(Wm, Damage);  { повертає наявний диспетчер наперед і оновлює список }
  Check('наявне вікно вмикає «Перейти»',
    MenuCommand('Перейти') = cmTaskFocus);
  Check('наявне вікно вмикає «Закрити вибране»',
    MenuCommand('Закрити вибране') = cmTaskCloseSelected);

  { Команда кнопки й команда меню мають один системний виконавець. }
  WmTaskCommand(Wm, cmTaskCloseSelected, Damage);
  Check('«Закрити вибране» прибирає саме цільове вікно',
    not HasWindow(TargetId));
  Check('після закриття останнього вікна дії знову disabled',
    (MenuCommand('Перейти') = MiDisabled) and
    (MenuCommand('Закрити вибране') = MiDisabled));

  Check('друге тестове вікно створено',
    WmAdd(Wm, 40, 50, 120, 80, 0, 'Вікно для переходу', 0));
  TargetId := Wm.Win[Wm.Count - 1].Id;
  WmTaskOpen(Wm, Damage);
  Check('після повторного наповнення дії доступні',
    (MenuCommand('Перейти') = cmTaskFocus) and
    (MenuCommand('Закрити вибране') = cmTaskCloseSelected));

  { Enter у відкритому заголовку «Дія» викликає той самий cmTaskFocus. }
  Wm.MenuSel := 1;   { Файл=0, Дія=1, Вікно=2 }
  Wm.MenuOpen := True;
  Wm.MenuItem := 0;
  CoreHandle(Wm, Reg, MakeKey(kEnter, 0), Damage);
  Check('глобальне меню виконує «Перейти»',
    (Wm.TaskId = 0) and (WmFindApp(Wm, AppTaskManager) < 0));
  Check('«Перейти» виносить вибране вікно наперед',
    (Wm.Count = 1) and (Wm.Win[Wm.Count - 1].Id = TargetId));

  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
