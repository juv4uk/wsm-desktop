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

procedure RunAction(var Wm: TWm; Action: LongInt; var Damage: TRegion);
var
  Fm: TCommander;
  FmTitle: string;
begin
  case Action of
    cmClose: WmCloseTop(Wm, Damage);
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
  I, PackageIndex, AppIndex, PanelIndex, CursorIndex: LongInt;
  Fm: TCommander;
  SourcePath: string;

  function OpenCommanderFile: Boolean;
  begin
    Result := False;
    if (E.Key <> kEnter) or (E.Mods <> 0) then Exit;
    AppIndex := ActiveTop(Wm);
    if (AppIndex < 0) or (Wm.Win[AppIndex].AppId <> AppCommander) then Exit;
    Fm := Wm.Win[AppIndex].Fm;
    if (Fm = nil) or Fm.Viewing then Exit;
    PanelIndex := Fm.Active;
    if (PanelIndex < 0) or (PanelIndex > 1) then Exit;
    CursorIndex := Fm.Panel[PanelIndex].Cursor;
    if (CursorIndex < 0) or (CursorIndex >= Fm.Panel[PanelIndex].Count) then Exit;
    if Fm.Panel[PanelIndex].E[CursorIndex].IsDir then Exit;
    SourcePath := Fm.CursorPath(PanelIndex);
    if SourcePath = '' then Exit;
    EditorOpenFile(Wm, SourcePath, Damage);
    Result := True;
  end;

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
          EditorMouse(Wm, E.Kind, E.X, E.Y, Damage);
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
      else
      begin
        WmMenuClose(Wm, Damage);   { клік поза меню закриває його }
        WmPointerDown(Wm, E.X, E.Y, Damage);
        WmDialogClick(Wm, E.X, E.Y, Damage);
        if E.Kind = evMouseDouble then
          EditorMouse(Wm, evMouseDown, E.X, E.Y, Damage)
        else
          EditorMouse(Wm, E.Kind, E.X, E.Y, Damage);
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
        EditorMouse(Wm, E.Kind, E.X, E.Y, Damage);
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
          if ActiveApp(Wm) = AppEditor then
          begin
            I := WmAppKeyCommand(Wm, AppEditor, E.Key, E.Mods);
            if I >= 0 then
              WmPostAppCmd(Wm, AppEditor, CmdAppBase + I)
            else if I <> -2 then
              EditorKey(Wm, E.Key, E.Mods, Damage);
          end
          else if not OpenCommanderFile then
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
  WmDeskPackageTake(Wm, Damage);
  EditorTake(Wm, Damage);
end;

end.
