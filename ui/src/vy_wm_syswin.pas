{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Системні вікна «Вишні»: «Увага», диспетчер завдань і пошук дій.

  Винесено з vy_wm (крок 9 #1585), щоб менеджер вікон не тримав ще й системні
  вікна. Типи беруться з vy_wm_types, vy_ctrl і vy_action_search_window;
  хелпери вікон (WmAddDialog, OpenDlgWindow, RaiseIfOpen, RemoveWindow,
  RestoreWindow, Raise_, WinExtent, WinTitleRect, MenuBarRect, DockRect,
  WmMenuSync, WmFindApp, WmRaiseApp) — з vy_wm у реалізації.
}
unit vy_wm_syswin;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_ctrl, vy_action_search_window, vy_app, vy_wm_menu, vy_wm_dock, vy_wm_windows, vy_wm_core;

{ Вікно "Увага" (Ctrl+Alt+Del): системне, поверх усього. Дії: 1 закрити активну програму,
  2 вийти з оболонки, 3 скасувати. Повторне відкриття лише піднімає наявне. }
procedure WmAttentionOpen(var Wm: TWm; var Damage: TRegion);
{ Якщо в "Увазі" щось обрано, закриває його й повертає дію (1..3); інакше -1. }
function WmAttentionTake(var Wm: TWm; var Damage: TRegion): LongInt;
{ Диспетчер завдань (Ctrl+Shift+Esc, або з вікна "Увага"): системне вікно зі списком відкритих
  вікон. "Перейти" виводить вибране на передній план (згорнуте відновлює), "Закрити вікно"
  прибирає вибране, список оновлюється. Показано всі вікна, крім самого диспетчера й "Уваги".
  Повторне відкриття піднімає наявний. }
procedure WmTaskOpen(var Wm: TWm; var Damage: TRegion);
{ Виконує натиснуту кнопку диспетчера; викликається після кожної події. }
procedure WmTaskTake(var Wm: TWm; var Damage: TRegion);
{ Пошук дій (Ctrl+Shift+P, ADR 0034): системне вікно "Знайти дію" з полем запиту й
  списком дій зі спільної моделі. Дію виконує той самий RunAction, що й пункт меню.
  Повторне відкриття лише піднімає наявне вікно. }
procedure WmActionSearchOpen(var Wm: TWm; var Damage: TRegion);
{ Забирає вибір пошуку: True повертає App і Command для черги програми або RunAction. }
function WmActionSearchTake(var Wm: TWm; var Damage: TRegion;
  var App, Command: LongInt): Boolean;

implementation

uses
  vy_wm;

procedure TaskFill(var Wm: TWm);
var
  I: LongInt;
  T: string;
begin
  Wm.TaskDlg.Ctl[0].ItemCount := 0;
  Wm.TaskCount := 0;
  for I := Wm.Count - 1 downto 0 do
  begin
    if (Wm.Win[I].Id = Wm.TaskId) or (Wm.Win[I].Id = Wm.AttId) then
      Continue;
    if Wm.TaskCount >= 16 then
      Break;
    T := Wm.Win[I].Title;
    if T = '' then T := '(без назви)';
    if Wm.Win[I].Minimized then T := T + ' (згорнуте)';
    DlgListAdd(Wm.TaskDlg, 0, Copy(T, 1, 47));
    Wm.TaskIds[Wm.TaskCount] := Wm.Win[I].Id;
    Inc(Wm.TaskCount);
  end;
  { Порожній список не пояснював нічого: людина бачила порожню
    рамку й не знала, чи це збій, чи справді немає вікон. Заглушка
    не стає справжнім вікном: TaskCount лишається 0, тож "Закрити
    вікно" на ній нічого не робить. }
  if Wm.TaskCount = 0 then
    DlgListAdd(Wm.TaskDlg, 0, '(немає відкритих вікон)');

  if Wm.TaskDlg.Ctl[0].Sel >= Wm.TaskDlg.Ctl[0].ItemCount then
    Wm.TaskDlg.Ctl[0].Sel := Wm.TaskDlg.Ctl[0].ItemCount - 1;
  if Wm.TaskDlg.Ctl[0].Sel < 0 then
    Wm.TaskDlg.Ctl[0].Sel := 0;
  if Wm.TaskDlg.Ctl[0].Top > Wm.TaskDlg.Ctl[0].Sel then
    Wm.TaskDlg.Ctl[0].Top := Wm.TaskDlg.Ctl[0].Sel;
end;

function AttIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  AttIndex := -1;
  if Wm.AttId = 0 then
    Exit;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Wm.AttId then
      Exit(I);
end;

procedure WmAttentionOpen(var Wm: TWm; var Damage: TRegion);
var
  I, Cancel: LongInt;
begin
  I := AttIndex(Wm);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  DlgInit(Wm.AttDlg);
  Wm.AttDlg.CancelCmd := 3;
  DlgLabel(Wm.AttDlg, 8, 6, 'Система Вишня');
  DlgButton(Wm.AttDlg, 8, 20, 124, 'Закрити програму', 1, False);
  DlgButton(Wm.AttDlg, 8, 36, 124, 'Диспетчер завдань...', 4, False);
  DlgButton(Wm.AttDlg, 8, 52, 124, 'Налаштування...', 5, False);
  DlgButton(Wm.AttDlg, 8, 68, 124, 'Вийти з оболонки', 2, False);
  Cancel := DlgButton(Wm.AttDlg, 8, 84, 124, 'Скасувати', 3, True);
  Wm.AttDlg.Focus := Cancel;      { безпечна дія за замовчуванням }
  if WmAddDialog(Wm, (Wm.ScreenW - 142) div 2, (Wm.ScreenH - 116) div 2, 140, 104,
                 @Wm.AttDlg, 'Увага', 0) then
  begin
    Wm.AttId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

function WmAttentionTake(var Wm: TWm; var Damage: TRegion): LongInt;
var
  I: LongInt;
begin
  WmAttentionTake := -1;
  I := AttIndex(Wm);
  if I < 0 then
  begin
    Wm.AttId := 0;
    Exit;
  end;
  WmAttentionTake := DlgTakeResult(Wm.AttDlg);
  if WmAttentionTake >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.AttId := 0;
  end;
end;

{ Чи живе вікно-власник дії. Пошук не знає про TWm: відповідь дає віконний менеджер. }
function ActionSearchOwnerLive(App: LongInt; Context: Pointer): Boolean;
begin
  ActionSearchOwnerLive := WmFindApp(TWmPtr(Context)^, App) >= 0;
end;

{ Наповнює список вікна з моделі. Force = True показує стан при відкритті. }
procedure WmActionSearchRefresh(var Wm: TWm; var Damage: TRegion; Force: Boolean);
var
  I: LongInt;
begin
  if not ActionSearchFill(Wm.ActionSearch, ActionSearchQueryOf(Wm.ActionSearchDlg),
    @ActionSearchOwnerLive, @Wm, Force) then
    Exit;
  Wm.ActionSearchDlg.Ctl[ActionSearchListControl].ItemCount := 0;
  Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Sel := 0;
  Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Top := 0;
  for I := 0 to ActionSearchRowCount(Wm.ActionSearch) - 1 do
    DlgListAdd(Wm.ActionSearchDlg, ActionSearchListControl,
      ActionSearchRowText(Wm.ActionSearch, I));
  I := WinIndexById(Wm, Wm.ActionSearchId);
  if I >= 0 then
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

{ Результат має живого виконавця: AppDefine відкриває своє вікно, AppAdopt лише
  піднімає наявне. False: виконувати нічому, вікно пошуку лишається відкритим. }
function WmActionSearchOwner(var Wm: TWm; App: LongInt;
  var Damage: TRegion): Boolean;
begin
  if AppOwns(App) then
  begin
    if WmFindApp(Wm, App) < 0 then
      WmActionSearchOwner := AppOpen(Wm, App, Damage)
    else
      WmActionSearchOwner := WmRaiseApp(Wm, App, Damage);
    Exit;
  end;
  WmActionSearchOwner := WmFindApp(Wm, App) >= 0;
end;

procedure WmActionSearchOpen(var Wm: TWm; var Damage: TRegion);
begin
  if RaiseIfOpen(Wm, Wm.ActionSearchId, Damage) then
    Exit;
  ActionSearchBuildDialog(Wm.ActionSearchDlg);
  ActionSearchModelInit(Wm.ActionSearch);
  Wm.ActionSearchId := 0;
  OpenDlgWindow(Wm, ActionSearchWinW, ActionSearchWinH, @Wm.ActionSearchDlg,
    ActionSearchTitle, Wm.ActionSearchId, Damage);
  { Явне перше наповнення: модель порожня й поле порожнє, тож без Force список
    лишився б без підказки. Жодного службового символу в полі для цього не треба. }
  if Wm.ActionSearchId <> 0 then
    WmActionSearchRefresh(Wm, Damage, True);
end;

function WmActionSearchTake(var Wm: TWm; var Damage: TRegion;
  var App, Command: LongInt): Boolean;
var
  I, Sel: LongInt;
begin
  WmActionSearchTake := False;
  App := -1;
  Command := -1;
  I := WinIndexById(Wm, Wm.ActionSearchId);
  if I < 0 then
  begin
    Wm.ActionSearchId := 0;
    Exit;
  end;

  WmActionSearchRefresh(Wm, Damage, False);
  case DlgTakeResult(Wm.ActionSearchDlg) of
    1:
      begin
        Sel := DlgListSel(Wm.ActionSearchDlg, ActionSearchListControl);
        { Рядок-позначка обрізки не є дією: Sel поза Count нічого не виконує. }
        if (Sel < 0) or (Sel >= Wm.ActionSearch.Count) then
          Exit;
        if not Wm.ActionSearch.Entries[Sel].Enabled then
          Exit;
        App := Wm.ActionSearch.Entries[Sel].App;
        Command := Wm.ActionSearch.Entries[Sel].Command;
        RemoveWindow(Wm, I, Damage);
        Wm.ActionSearchId := 0;
        WmMenuSync(Wm, Damage);
        if not WmActionSearchOwner(Wm, App, Damage) then
        begin
          App := -1;
          Command := -1;
          Exit;
        end;
        WmActionSearchTake := True;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ActionSearchId := 0;
        WmMenuSync(Wm, Damage);
      end;
  end;
end;

procedure WmTaskOpen(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.TaskId);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  DlgInit(Wm.TaskDlg);
  Wm.TaskDlg.CancelCmd := 3;
  DlgList(Wm.TaskDlg, 8, 8, 184, 54);          { елемент 0: список }
  DlgButton(Wm.TaskDlg, 8, 70, 52, 'Перейти', 1, False);
  DlgButton(Wm.TaskDlg, 64, 70, 80, 'Закрити вікно', 2, False);
  DlgButton(Wm.TaskDlg, 148, 70, 44, 'Готово', 3, True);
  Wm.TaskDlg.Focus := 0;
  Wm.TaskId := 0;
  if WmAddDialog(Wm, (Wm.ScreenW - 202) div 2, (Wm.ScreenH - 108) div 2, 200, 92,
                 @Wm.TaskDlg, 'Диспетчер завдань', 0) then
  begin
    Wm.TaskId := Wm.Win[Wm.Count - 1].Id;
    TaskFill(Wm);
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmTaskTake(var Wm: TWm; var Damage: TRegion);
var
  I, T, Sel, Id: LongInt;
begin
  T := WinIndexById(Wm, Wm.TaskId);
  if T < 0 then
  begin
    Wm.TaskId := 0;
    Exit;
  end;
  Sel := Wm.TaskDlg.Ctl[0].Sel;
  case DlgTakeResult(Wm.TaskDlg) of
    1:
      if (Sel >= 0) and (Sel < Wm.TaskCount) then
      begin
        Id := Wm.TaskIds[Sel];
        RemoveWindow(Wm, T, Damage);
        Wm.TaskId := 0;
        I := WinIndexById(Wm, Id);
        if I >= 0 then
          if Wm.Win[I].Minimized then
            RestoreWindow(Wm, I, Damage)
          else
            Raise_(Wm, I, Damage);
      end;
    2:
      if (Sel >= 0) and (Sel < Wm.TaskCount) then
      begin
        I := WinIndexById(Wm, Wm.TaskIds[Sel]);
        if I >= 0 then
        begin
          { Тут закривається ДОВІЛЬНЕ вікно, не обов'язково активне -
            тому перевірка прив'язана до Idx, а не до активності. }
          if CloseAllowed(Wm, I, Damage) then
            RemoveWindow(Wm, I, Damage);
        end;
        T := WinIndexById(Wm, Wm.TaskId);
        TaskFill(Wm);
        if T >= 0 then
          RgnAddRect(Damage, WinExtent(Wm.Win[T]));
      end;
    3:
      begin
        RemoveWindow(Wm, T, Damage);
        Wm.TaskId := 0;
      end;
  end;
end;

end.
