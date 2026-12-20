{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Обробка под╕й (в╕ха M2, #948, шар L3).

  ╢дине м╕сце, де под╕я ста╓ д╕╓ю: ╕ живе введення, ╕ в╕дтворення журналу
  проходять через CoreHandle. Клав╕ш╕ розв'язу╓ ре╓стр команд, тож стандартн╕
  д╕╖ мають однаков╕ клав╕ш╕ всюди.
}
unit vy_core;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_region, vy_wm, vy_events, vy_cmd, vy_scene, vy_layout, vy_icons, vy_fm, vy_install_app, vy_editor, vy_packages, vy_app, SysUtils;

{ Викону╓ одну под╕ю. З╕бран╕ област╕ для перемалювання дода╓ в Damage. }
procedure CoreHandle(var Wm: TWm; const Reg: TCmdRegistry; const E: TEvent; var Damage: TRegion);

implementation

procedure RunAction(var Wm: TWm; Action: LongInt; var Damage: TRegion);
var
  Fm: TCommander;
  FmTitle: string;
  OwnerApp: LongInt;
begin
  case Action of
    cmClose: if EditorCloseAllowed(Wm, Damage) then WmCloseTop(Wm, Damage);
    cmZoom: WmZoomTop(Wm, Damage);
    cmNextWindow: WmNextWindow(Wm, Damage);
    cmMenu: WmMenuToggle(Wm, Damage);
    cmDock: WmDockToggle(Wm, Damage);
    cmQuit: Wm.QuitRequested := True;
    cmAttention: WmAttentionOpen(Wm, Damage);
    cmActionSearch: WmActionSearchOpen(Wm, Damage);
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
    begin
      OwnerApp := ActiveApp(Wm);
      if not AppDispatchCommand(Wm, OwnerApp, Action, Damage) then
      begin
        if AppDeclared(OwnerApp) and (not AppOwns(OwnerApp)) and
           (not AppCommandDispatch(OwnerApp, Action)) then
          Exit;
        WmCommanderCmd(Wm, Action, Damage);
      end;
    end
    else if (Action >= CmdLaunch) and (Action < CmdLaunch + AppUserMax) then
      AppOpen(Wm, AppFirstUser + Action - CmdLaunch, Damage)
    else if Action >= CmdAppBase then
      WmPostAppCmd(Wm, ActiveApp(Wm), Action);
  end;
end;

procedure CoreHandle(var Wm: TWm; const Reg: TCmdRegistry; const E: TEvent; var Damage: TRegion);
var
  I, PackageIndex, QueueApp, QueueCmd, InstallerCount: LongInt;
  SearchApp, SearchCommand: LongInt;
  InstallerApps: array[0..AppCmdMax - 1] of LongInt;
  InstallerCommands: array[0..AppCmdMax - 1] of LongInt;
begin
  WmEggWatch(Wm, E, Int64(GetTickCount64), Damage);
  if (E.Kind = evKey) and (E.Key = kLayout) then
  begin
    LayoutToggle;
    WmLayoutDamage(Wm, Damage);    { ╕ндикатор розкладки в стр╕чц╕ меню }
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
          EditorMouseMove(Wm, E.X, E.Y, Damage);
        end;
      end;
    evMouseMenu:
      begin
        WmMenuClose(Wm, Damage);
        WmPointerDown(Wm, E.X, E.Y, Damage);
        if Wm.Panning then              { права кнопка на порожньому м╕сц╕ столу в╕дкрива╓ вуса }
          WmStarOpen(Wm, E.X, E.Y, Damage)
        else
          AppContextMenu(Wm, E.X, E.Y, Damage);
      end;
    evMouseDown, evMouseDouble:
      if WmMenuPointerDown(Wm, E.X, E.Y, Damage, I) then
      begin
        if I >= 0 then
          RunAction(Wm, I, Damage);   { кл╕к по пункту викону╓ його команду }
      end
      else
      begin
        WmMenuClose(Wm, Damage);   { кл╕к поза меню закрива╓ його }
        WmPointerDown(Wm, E.X, E.Y, Damage);
        WmDialogClick(Wm, E.X, E.Y, Damage);
        EditorMouseDown(Wm, E.X, E.Y, Damage);
        if E.Kind = evMouseDouble then
        begin
          WmPointerDouble(Wm, E.X, E.Y, Damage);
          PackageIndex := WmDeskPackageAt(Wm, E.X, E.Y);
          if PackageIndex >= 0 then
            WmDeskPackageOpen(Wm, PackageIndex, Damage)
          else
            case WmIconAt(Wm, E.X, E.Y) of          { подв╕йний кл╕к по ╕конц╕ в╕дкрива╓ програму }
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
      begin
        EditorMouseUp;
        if Wm.StarOpen then
      begin
        WmStarRelease(Wm, Damage);
        WmPointerUp(Wm);
        if Wm.StarCmd >= 0 then        { вус програми: та сама дорога, що й пункт меню }
        begin
          I := Wm.StarCmd;
          Wm.StarCmd := -1;
          RunAction(Wm, I, Damage);
        end;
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
        end;
      end;
    evKey:
      begin
        I := RegFind(Reg, E.Key, E.Mods);
        if I >= 0 then
          RunAction(Wm, Reg.Cmd[I].Action, Damage)
        else if AppHandleSystemShortcut(Wm, E.Key, E.Mods, Damage) then
        begin
          { Системне сполучення вже перев╕рено й виконано Кроною. }
        end
        else if Wm.MenuSel >= 0 then
        begin
          { в╕дкрите меню: <--> заголовки, ^v пункти, Enter викону╓, Esc закрива╓ крок за кроком }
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
        else if AppOwns(ActiveApp(Wm)) then
          AppKeyEvent(Wm, E.Key, E.Mods, Damage)
        else if EditorIsActive(Wm) then
        begin
          I := WmAppKeyCommand(Wm, AppEditor, E.Key, E.Mods);
          if I >= 0 then
            WmPostAppCmd(Wm, AppEditor, CmdAppBase + I)
          else if I <> -2 then
            EditorHandleKey(Wm, E.Key, E.Mods, Damage);
        end
        else if (E.Key = kEnter) and (E.Mods = 0) and
                (KeyTop(Wm) >= 0) and (Wm.Win[KeyTop(Wm)].Kind = 8) and
                (Wm.Win[KeyTop(Wm)].Fm <> nil) and
                (not Wm.Win[KeyTop(Wm)].Fm.Viewing) then
        begin
          PackageIndex := Wm.Win[KeyTop(Wm)].Fm.Active;
          if (PackageIndex >= 0) and (PackageIndex <= 1) and
             (Wm.Win[KeyTop(Wm)].Fm.Panel[PackageIndex].Count > 0) and
             (not Wm.Win[KeyTop(Wm)].Fm.Panel[PackageIndex].E[
               Wm.Win[KeyTop(Wm)].Fm.Panel[PackageIndex].Cursor].IsDir) and
             EditorSupportsPath(Wm.Win[KeyTop(Wm)].Fm.CursorPath(PackageIndex)) then
            EditorRequestOpen(Wm, Wm.Win[KeyTop(Wm)].Fm.CursorPath(PackageIndex), Damage)
          else
            WmCommanderKey(Wm, E.Key, E.Mods, Damage);
        end
        else
          if not WmDialogKey(Wm, E.Key, E.Mods, Damage) then
            WmCommanderKey(Wm, E.Key, E.Mods, Damage);
      end;
  end;
  { Виб╕р пошуку д╕й ╕де т╕╓ю самою дорогою, що й пункт меню: програма отриму╓
    команду сво╓ю чергою, системна д╕я викону╓ться в RunAction. }
  if WmActionSearchTake(Wm, Damage, SearchApp, SearchCommand) then
  begin
    if AppOwns(SearchApp) then
      WmPostAppCmd(Wm, SearchApp, SearchCommand)
    else
      RunAction(Wm, SearchCommand, Damage);
  end;
  AppDispatch(Wm, Damage);   { меню й вуса програм каркасу; пошук дода╓ д╕ю в чергу перед dispatch }
  { в╕кно "Увага": обрана д╕я викону╓ться системою }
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
  WmDockSettingsTake(Wm, Damage);
  WmAccessTake(Wm, Damage);
  WmDeskTake(Wm, Damage);
  WmSeedTake(Wm, Damage);
  WmFrameTake(Wm, Damage);
  WmDashTake(Wm, Damage);
  WmServicesTake(Wm, Damage);
  WmSystemTake(Wm, Damage);
  WmDedicationTake(Wm, Damage);
  WmWishTake(Wm, Damage);
  WmFmTake(Wm, Damage);
  { ╤нсталятор ма╓ ранн╕й приймач черги в ядр╕. Перев╕ря╓мо команди його
    AppAdopt-джерела через Крону до передач╕ спец╕ал╕зованому обробнику.
    Тимчасово збер╕га╓мо вал╕дн╕ команди й поверта╓мо ╖х у чергу в тому
    самому порядку; в╕дмовлен╕ або нев╕дом╕ команди не запускаються. }
  InstallerCount := 0;
  while (Wm.AppCmdN > 0) and (Wm.AppCmdApp[0] = AppInstaller) do
  begin
    QueueApp := -1;
    QueueCmd := -1;
    if not WmTakeAppCmd(Wm, QueueApp, QueueCmd) then
      Break;
    if not AppDispatchCommand(Wm, QueueApp, QueueCmd, Damage) and
       AppCommandDispatch(QueueApp, QueueCmd) and
       (InstallerCount < AppCmdMax) then
    begin
      InstallerApps[InstallerCount] := QueueApp;
      InstallerCommands[InstallerCount] := QueueCmd;
      Inc(InstallerCount);
    end;
  end;
  for I := 0 to InstallerCount - 1 do
    WmPostAppCmd(Wm, InstallerApps[I], InstallerCommands[I]);
  InstallerAppTake(Wm, Damage);
  WmDeskPackageTake(Wm, Damage);
  PackagesTake(Wm, Damage);
end;

end.
