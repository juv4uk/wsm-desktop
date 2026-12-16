{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Обробка подій (віха M2, #948, шар L3).

  Єдине місце, де подія стає дією: і живе введення, і відтворення журналу
  проходять через CoreHandle. Клавіші розв'язує реєстр команд, тож стандартні
  дії мають однакові клавіші всюди.
}
unit vy_core;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_events, vy_cmd, vy_scene, vy_layout, vy_icons, vy_fm, vy_install_app, vy_editor, SysUtils;

{ Виконує одну подію. Зібрані області для перемалювання додає в Damage. }
procedure CoreHandle(var Wm: TWm; const Reg: TCmdRegistry; const E: TEvent; var Damage: TRegion);

implementation

const
  cmFmOpenEditor = cmFmLast + 1;

procedure AddCommanderEditorItem(var Wm: TWm);
var
  I: LongInt;
begin
  for I := 0 to Wm.Apps[AppCommander].MenuCount[0] - 1 do
    if Wm.Apps[AppCommander].MenuItems[0, I].Cmd = cmFmOpenEditor then
      Exit;
  WmAppAddItem(Wm, AppCommander, 0, 'Відкрити у редакторі', '', cmFmOpenEditor);
  WmMenuReload(Wm);
end;

procedure RunAction(var Wm: TWm; Action: LongInt; var Damage: TRegion);
var
  Fm: TCommander;
  FmTitle: string;
  Idx: LongInt;
begin
  case Action of
    cmClose:
      if not EditorBlockClose(Wm, Damage) then
        WmCloseTop(Wm, Damage);
    cmZoom: WmZoomTop(Wm, Damage);
    cmNextWindow: WmNextWindow(Wm, Damage);
    cmMenu: WmMenuToggle(Wm, Damage);
    cmDock: WmDockToggle(Wm, Damage);
    cmQuit: Wm.QuitRequested := True;
    cmAttention: WmAttentionOpen(Wm, Damage);
    cmTaskMgr: WmTaskOpen(Wm, Damage);
    cmScreen: WmScreenOpen(Wm, Damage);
    cmSettings: WmSettingsOpen(Wm, Damage);
    cmHomeView: WmPanHome(Wm, Damage);
    cmDashboard: WmDashOpen(Wm, Damage);
    cmFiles: begin
      Fm := FilesCommander(FmTitle);
      WmOpenCommander(Wm, Fm, FmTitle, Damage);
      AddCommanderEditorItem(Wm);
    end;
    cmFmOpenEditor:
      begin
        Idx := WmFindApp(Wm, AppCommander);
        if (Idx >= 0) and (Wm.Win[Idx].Fm <> nil) then
        begin
          Fm := Wm.Win[Idx].Fm;
          if (Fm.Active >= 0) and (Fm.Active <= 1) and
             (Fm.Panel[Fm.Active].Count > 0) and
             not Fm.Panel[Fm.Active].E[Fm.Panel[Fm.Active].Cursor].IsDir then
            EditorOpenPath(Wm, Fm.CursorPath(Fm.Active), Damage)
          else
            EditorNotice('Оберіть файл у Командері');
        end;
      end;
  else
    if (Action >= cmFmCopy) and (Action <= cmFmLast) then
      WmCommanderCmd(Wm, Action, Damage)
    else if Action >= CmdAppBase then
      WmPostAppCmd(Wm, ActiveApp(Wm), Action);
  end;
end;

procedure CoreHandle(var Wm: TWm; const Reg: TCmdRegistry; const E: TEvent; var Damage: TRegion);
var
  I, PackageIndex: LongInt;
begin
  WmEggWatch(Wm, E, Int64(GetTickCount64), Damage);
  if (E.Kind = evKey) and (E.Key = kLayout) then
  begin
    LayoutToggle;
    WmLayoutDamage(Wm, Damage);    { індикатор розкладки в стрічці меню }
    Exit;
  end;
  case E.Kind of
    evMouseMove:
      begin
        if Wm.StarOpen then
          WmStarMove(Wm, E.X, E.Y, Damage)
        else
        begin
          WmMenuHover(Wm, E.X, E.Y, Damage);
          WmPointerMove(Wm, E.X, E.Y, Damage);
          EditorHandleMouse(Wm, E, Damage);
        end;
      end;
    evMouseMenu:
      begin
        WmMenuClose(Wm, Damage);
        WmPointerDown(Wm, E.X, E.Y, Damage);
        if Wm.Panning then              { права кнопка на порожньому місці столу відкриває зорю }
          WmStarOpen(Wm, E.X, E.Y, Damage);
      end;
    evMouseDown, evMouseDouble:
      if WmMenuPointerDown(Wm, E.X, E.Y, Damage, I) then
      begin
        if I >= 0 then
          RunAction(Wm, I, Damage);   { клік по пункту виконує його команду }
      end
      else if EditorBlocksCloseClick(Wm, E.X, E.Y, Damage) then
      begin
        { Не закриваємо незбережений документ клацанням по кнопці вікна. }
      end
      else
      begin
        WmMenuClose(Wm, Damage);   { клік поза меню закриває його }
        WmPointerDown(Wm, E.X, E.Y, Damage);
        EditorHandleMouse(Wm, E, Damage);
        WmDialogClick(Wm, E.X, E.Y, Damage);
        if E.Kind = evMouseDouble then
        begin
          WmPointerDouble(Wm, E.X, E.Y, Damage);
          PackageIndex := WmDeskPackageAt(Wm, E.X, E.Y);
          if PackageIndex >= 0 then
            WmDeskPackageOpen(Wm, PackageIndex, Damage)
          else
            case WmIconAt(Wm, E.X, E.Y) of          { подвійний клік по іконці відкриває програму }
              IconCommander: RunAction(Wm, cmFiles, Damage);
              IconSettings: RunAction(Wm, cmSettings, Damage);
              IconTasks: RunAction(Wm, cmTaskMgr, Damage);
              IconSeed: WmSeedOpen(Wm, Damage);
              IconDashboard: RunAction(Wm, cmDashboard, Damage);
              IconInstaller: InstallerAppOpen(Wm, Damage);
            end;
        end;
      end;
    evMouseUp:
      if Wm.StarOpen then
      begin
        WmStarRelease(Wm, Damage);
        WmPointerUp(Wm);
      end
      else if WmMenuPointerUp(Wm, E.X, E.Y, Damage, I) then
      begin
        if I >= 0 then
          RunAction(Wm, I, Damage);
      end
      else
      begin
        WmIconDrop(Wm, Damage);
        WmPointerUp(Wm);
        EditorHandleMouse(Wm, E, Damage);
      end;
    evKey:
      begin
        I := RegFind(Reg, E.Key, E.Mods);
        if I >= 0 then
          RunAction(Wm, Reg.Cmd[I].Action, Damage)
        else if Wm.MenuSel >= 0 then
        begin
          { відкрите меню: ←→ заголовки, ↑↓ пункти, Enter виконує, Esc закриває крок за кроком }
          if E.Mods = 0 then
            case E.Key of
              kLeft: WmMenuMove(Wm, -1, Damage);
              kRight: WmMenuMove(Wm, 1, Damage);
              kDown: WmMenuItemMove(Wm, 1, Damage);
              kUp: WmMenuItemMove(Wm, -1, Damage);
              kEsc: WmMenuEsc(Wm, Damage);
              kEnter:
                begin
                  WmMenuEnter(Wm, I, Damage);
                  if I >= 0 then
                    RunAction(Wm, I, Damage);
                end;
            end;
        end
        else if not WmDialogKey(Wm, E.Key, E.Mods, Damage) then
        begin
          if not EditorHandleKey(Wm, E, Damage) then
            WmCommanderKey(Wm, E.Key, E.Mods, Damage);
        end;
      end;
  end;
  { вікно «Увага»: обрана дія виконується системою }
  case WmAttentionTake(Wm, Damage) of
    1: WmCloseTop(Wm, Damage);
    2: Wm.QuitRequested := True;
    4: WmTaskOpen(Wm, Damage);
    5: WmSettingsOpen(Wm, Damage);
  end;
  WmTaskTake(Wm, Damage);
  WmScreenTake(Wm, Damage);
  WmSettingsTake(Wm, Damage);
  WmKeyboardTake(Wm, Damage);
  WmMouseTake(Wm, Damage);
  WmNetworkTake(Wm, Damage);
  WmClockTake(Wm, Damage);
  WmAccessTake(Wm, Damage);
  WmDeskTake(Wm, Damage);
  WmSeedTake(Wm, Damage);
  WmFrameTake(Wm, Damage);
  WmDashTake(Wm, Damage);
  WmServicesTake(Wm, Damage);
  WmSystemTake(Wm, Damage);
  WmFmTake(Wm, Damage);
  InstallerAppTake(Wm, Damage);
  EditorTake(Wm, Damage);
  WmDeskPackageTake(Wm, Damage);
end;

end.
