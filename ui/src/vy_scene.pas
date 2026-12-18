{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Еталонн╕ сцени (#948). Сцена desktop збира╓ться менеджером в╕кон (в╕ха M1) ╕
  ма╓ бути ╕дентичною сцен╕ M0: еталон ui/expected/m0-desktop.pbm лишився
  без зм╕н, а тест пор╕вню╓ його з малюванням по областях.

  Назви в╕кон ╕ меню в цих сценах зам╕нен╕ чорними рисками, тож еталони M0..M3
  не залежать в╕д шрифту. Текст показу╓ сцена specimen (зразок шрифту "Вишнева").
}
unit vy_scene;

{$mode objfpc}{$H+}

interface

uses
  vy_frame, vy_region, vy_wm, vy_text, vy_events, vy_cells, vy_ctrl, vy_fm, vy_realfs, vy_app, vy_programs;

const
  SceneWidth = 120;
  SceneHeight = 80;
  ShowcaseWidth = 960;    { 16:9; x2 = 1920x1080, на 1280x720 масштаб x1 (р╕шення власника 2026-12-14: стартове 960x540) }
  ShowcaseHeight = 540;

var
  { Командер показу╓ справжн╕ файли (лише читання), коли це живий робочий ст╕л на Linux.
    Хостов╕ перев╕рки й сцени лишаються на демонстрац╕йних файлах. Ставить vy_run. }
  FilesReal: Boolean = False;
  { Масштаб кадр╕в сцен: 1 для еталон╕в, б╕льше для перегляду у справжн╕х п╕кселях. }
  SceneScale: LongInt = 1;

{ Назви сцен: empty, rect, desktop, showcase, boot, specimen, cells. }
function BuildScene(const Name: string; out F: TFrame): Boolean;
{ Створю╓ менеджер ╕з демонстрац╕йними в╕кнами й малю╓ його в F. }
procedure BuildDesktop(var Wm: TWm; var F: TFrame);
{ Показ ╕з текстом: кадр 960x540, назви в╕кон ╕ меню шрифтом "Вишнева". }
procedure BuildShowcase(var Wm: TWm; var F: TFrame);
{ Ст╕л, з якого почина╓ жива система: значки й меню, без в╕кон. Кадр того ж розм╕ру,
  що й у показу. }
procedure BuildStartDesktop(var Wm: TWm; var F: TFrame);
{ Ст╕л, з яким старту╓ ядро: чистий ст╕л з╕ значками програм, як у жив╕й систем╕. }
procedure BuildBootDesktop(var Wm: TWm; var F: TFrame; const Clock: string);
{ Д╕алог ╕з ус╕ма елементами керування; Dlg лиша╓ться за викликачем. }
procedure BuildDialogScene(var Wm: TWm; var F: TFrame; var Dlg: TDialog);
{ Вишня Командер на файлов╕й систем╕ в пам'ят╕. }
procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
{ Демонстрац╕йний Командер на файлов╕й систем╕ в пам'ят╕; створю╓ться один раз.
  Справжньо╖ файлово╖ системи в образ╕ ще нема╓. }
function SampleCommander: TCommander;
{ Командер для команди "files": справжня файлова система лише для читання, якщо
  FilesReal, ╕накше демонстрац╕йна. Title отриму╓ заголовок в╕кна. }
function FilesCommander(out Title: string): TCommander;

implementation

uses
  vy_actions, vy_actions_system, vy_actions_power_menu,
  vy_services_host, vy_network_host;

var
  SceneFs: TMemFs;
  SceneFm: TCommander;

function SampleCommander: TCommander;
begin
  if SceneFs = nil then
  begin
    SceneFs := TMemFs.Create;
    SceneFs.AddDir('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9''); SceneFs.AddFile('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CC#$C9#$D3#$D4'.txt', 1200);
    SceneFs.AddFile('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$DA#$D7#$A6#$D4'.txt', 56000);
    SceneFs.AddDir('/'#$ED#$C1#$CC#$C0#$CE#$CB#$C9''); SceneFs.AddFile('/'#$ED#$C1#$CC#$C0#$CE#$CB#$C9'/'#$D7#$C9#$DB#$CE#$D1'.pbm', 4000);
    SceneFs.AddDir('/'#$ED#$D5#$DA#$C9#$CB#$C1''); SceneFs.AddDir('/'#$E1#$D2#$C8#$A6#$D7'');
    SceneFs.AddFile('/readme.txt', 800); SceneFs.AddFile('/vyshnia.img', 3200000);
    SceneFm := TCommander.Create(SceneFs);
    SceneFm.GoTo_(1, '/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'');
  end;
  Result := SceneFm;
end;

var
  RealFm: TCommander;

function FilesCommander(out Title: string): TCommander;
begin
  if FilesReal then
  begin
    if RealFm = nil then
      RealFm := TCommander.Create(TRealFs.Create('/'));
    Title := #$F7#$C9#$DB#$CE#$D1' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' ('#$C6#$C1#$CA#$CC#$C9', '#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1')';
    Result := RealFm;
  end
  else
  begin
    Title := #$F7#$C9#$DB#$CE#$D1' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' ('#$C4#$C5#$CD#$CF'-'#$C6#$C1#$CA#$CC#$C9' '#$D7' '#$D0#$C1#$CD''''#$D1#$D4#$A6')';
    Result := SampleCommander;
  end;
end;

procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
begin
  SampleCommander;
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmCommanderMenu(Wm, 0);
  WmAddCommander(Wm, 30, 24, 400, 200, SceneFm, #$F7#$C9#$DB#$CE#$D1' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', 0);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildDialogScene(var Wm: TWm; var F: TFrame; var Dlg: TDialog);
var
  L: LongInt;
begin
  DlgInit(Dlg);
  Dlg.CancelCmd := 2;
  DlgLabel(Dlg, 6, 6, #$EE#$C1#$DA#$D7#$C1':');
  DlgField(Dlg, 40, 4, 150, #$EE#$CF#$D4#$C1#$D4#$CB#$C1'');
  DlgLabel(Dlg, 6, 22, #$F4#$C5#$CB#$C1':');
  L := DlgList(Dlg, 40, 20, 150, 42);
  DlgListAdd(Dlg, L, #$E4#$CF#$CD#$A6#$D7#$CB#$C1'');
  DlgListAdd(Dlg, L, #$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'');
  DlgListAdd(Dlg, L, #$ED#$C1#$CC#$C0#$CE#$CB#$C9'');
  DlgListAdd(Dlg, L, #$F2#$CF#$C2#$CF#$DE#$C9#$CA' '#$D3#$D4#$A6#$CC'');
  DlgCheck(Dlg, 40, 66, #$EC#$C9#$DB#$C5' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', False);
  DlgButton(Dlg, 100, 82, 40, #$E7#$C1#$D2#$C1#$DA#$C4'', 1, True);
  DlgButton(Dlg, 146, 82, 50, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 2, False);
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmAppSetName(Wm, 0, #$F3#$D4#$A6#$CC'');
  WmAppSetMenuName(Wm, 0, 0, #$E6#$C1#$CA#$CC'');
  WmAddDialog(Wm, 110, 60, 202, 102, @Dlg, #$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9' '#$D1#$CB'', 0);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildDesktop(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, SceneWidth, SceneHeight, SceneScale);
  WmInit(Wm, SceneWidth, SceneHeight);
  WmDemoScene(Wm);
  WmPaintAll(Wm, F);
end;

{ Меню програми з трьох списк╕в: Файл, Правка (вимкнен╕ пункти), В╕кно. Правка потр╕бна
  лише програмам, що працюють ╕з текстом; без не╖ заголовок лиша╓ться порожн╕м. }
procedure BuildAppMenu(var Wm: TWm; App: LongInt; const Name: string; HasClose, HasEdit: Boolean);
var
  P: LongInt;
  Capability: TPowerCapability;
  PowerError: TActionError;
begin
  WmAppSetName(Wm, App, Name);
  WmAppSetMenuName(Wm, App, 0, #$E6#$C1#$CA#$CC'');
  WmAppSetMenuName(Wm, App, 2, #$F7#$A6#$CB#$CE#$CF'');
  if HasClose then
    WmAppAddItem(Wm, App, 0, #$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'', 'Alt+F4', cmClose);
  if HasClose then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, #$F7#$C9#$CA#$D4#$C9'', '', cmQuit);
  { Та сама системна група ╓ на стартовому стол╕ й у демо-в╕кнах. }
  Capability.CanShutdown := False;
  Capability.CanReboot := False;
  AppendSystemPowerActions(Wm, App, Capability, PowerError);
  if HasEdit then
  begin
    WmAppSetMenuName(Wm, App, 1, #$F0#$D2#$C1#$D7#$CB#$C1'');
    WmAppAddItem(Wm, App, 1, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 'Ctrl+Z', MiDisabled);
    WmAppAddItem(Wm, App, 1, #$F7#$C9#$D2#$A6#$DA#$C1#$D4#$C9'', 'Ctrl+X', MiDisabled);
    WmAppAddItem(Wm, App, 1, #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', 'Ctrl+C', MiDisabled);
    WmAppAddItem(Wm, App, 1, #$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'', 'Ctrl+V', MiDisabled);
  end;
  WmAppAddItem(Wm, App, 2, #$F2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9'', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, 2, #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, 2, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 2, #$F5#$D7#$C1#$C7#$C1'...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, 2, #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8'...', 'Ctrl+Shift+Esc', cmTaskMgr);
  WmAppAddItem(Wm, App, 2, #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'...', 'Super+E', cmFiles);
  WmAppAddItem(Wm, App, 2, #$FD#$C9#$D4#$CF#$CB'...', '', cmDashboard);
  WmAppAddItem(Wm, App, 2, #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'...', '', cmSettings);
  WmAppAddItem(Wm, App, 2, #$F3#$D4#$A6#$CC' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$C5'', '', cmHomeView);
  ProgramsRegister;
  ServicesHostBind;
  NetworkHostBind;
  for P := 0 to AppCount - 1 do
    WmAppAddItem(Wm, App, 2, AppTitle(AppFirstUser + P) + '...', '', CmdLaunch + P);
  WmAppAddItem(Wm, App, 2, #$E4#$CF#$CB'', 'Super', cmDock);   { лиша╓ться останн╕м }
end;

procedure BuildShowcase(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  { Програми: 0 ст╕л (без в╕кон), 1 Нотатки, 2 Журнал под╕й, 3 Про систему. Кожна ма╓ сво╓ меню. }
  BuildAppMenu(Wm, 0, #$F3#$D4#$A6#$CC'', False, False);
  BuildAppMenu(Wm, 1, #$EE#$CF#$D4#$C1#$D4#$CB#$C9'', True, True);
  WmAppAddItem(Wm, 2, 0, #$EF#$DE#$C9#$D3#$D4#$C9#$D4#$C9' '#$D6#$D5#$D2#$CE#$C1#$CC'', 'Ctrl+K', CmdAppBase + 1);   { власний пункт програми }
  BuildAppMenu(Wm, 2, #$F6#$D5#$D2#$CE#$C1#$CC' '#$D0#$CF#$C4#$A6#$CA'', True, False);
  BuildAppMenu(Wm, 3, #$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'', True, True);
  WmAdd(Wm, 14, 22, 150, 80, 4, #$EE#$CF#$D4#$C1#$D4#$CB#$C9'', 1);
  WmAdd(Wm, 96, 48, 170, 100, 5, #$F6#$D5#$D2#$CE#$C1#$CC' '#$D0#$CF#$C4#$A6#$CA'', 2);
  WmAdd(Wm, 160, 22, 140, 84, 3, #$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'', 3);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildStartDesktop(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  BuildAppMenu(Wm, 0, #$F3#$D4#$A6#$CC'', False, False);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildBootDesktop(var Wm: TWm; var F: TFrame; const Clock: string);
var
  Damage: TRegion;
begin
  BuildStartDesktop(Wm, F);
  Wm.IconsShown := True;
  Wm.ClockText := Clock;
  Damage := nil;
  WmDockApply(Wm, Damage);
  WmPaintAll(Wm, F);
end;

{ Зразок шрифту: абетка, цифри, розд╕лов╕, латиниця, рядок ╕з апострофом. }
procedure BuildSpecimen(var F: TFrame);
const
  Lines: array[0..8] of string = (
    #$E1#$E2#$F7#$E7#$BD#$E4#$E5#$B4#$F6#$FA#$E9#$B6#$B7#$EA#$EB#$EC#$ED'',
    #$EE#$EF#$F0#$F2#$F3#$F4#$F5#$E6#$E8#$E3#$FE#$FB#$FD#$F8#$E0#$F1'',
    #$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA#$C9#$A6#$A7#$CA#$CB#$CC#$CD'',
    #$CE#$CF#$D0#$D2#$D3#$D4#$D5#$C6#$C8#$C3#$DE#$DB#$DD#$D8#$C0#$D1'',
    '0123456789 .,:;!?-',
    'ABCDEFGHIJKLMNOPQRS',
    'abcdefghijklmnopqrs',
    #$F0#$C1#$CD''''#$D1#$D4#$D8' '#$F7#$C1#$D3#$C9#$CC#$D1' '#$FE#$C5#$C2#$C1#$CE#$C9#$CB#$C1'',
    #$F7#$C9#$DB#$CE#$C5#$D7#$C1': '#$FD#$C1#$D3#$D4#$D1', '#$A7#$D6#$C1#$CB', '#$AD#$C1#$CE#$CF#$CB'');
var
  I, Y: LongInt;
begin
  FrameInitScaled(F, 8 + 28 * 6, 6 + Length(Lines) * 13, SceneScale);
  FillRect(F, 0, 0, FrameW(F), FrameH(F), PatWhite);
  Y := 4;
  for I := 0 to High(Lines) do
  begin
    DrawText(F, 4, Y, Lines[I], True);
    Inc(Y, 13);
  end;
end;

{ Зразок с╕тки кл╕тинок: рамки одинарн╕, подв╕йн╕, зм╕шан╕, блоки, атрибути, код. }
procedure BuildCells(var F: TFrame);
const
  Frames: array[0..2, 0..3] of string = (
    (#$82#$80#$80#$88#$80#$80#$83'', #$81'  '#$81'  '#$81'', #$86#$80#$80#$8A#$80#$80#$87'', #$84#$80#$80#$89#$80#$80#$85''),
    (#$A5#$A0#$A0#$B8#$A0#$A0#$A8'', #$A1'  '#$A1'  '#$A1'', #$B1#$A0#$A0#$BE#$A0#$A0#$B5'', #$AB#$A0#$A0#$BB#$A0#$A0#$AE''),
    (#$A2#$A0#$A0#$B8#$A0#$A0#$A8'', #$81'  '#$81'  '#$81'', #$AF#$A0#$A0#$BC#$A0#$A0#$B2'', #$A9#$A0#$A0#$B9#$A0#$A0#$AC''));
var
  G: TCellGrid;
  I, J, C: LongInt;
begin
  GridInit(G, 40, 13);
  GridText(G, 1, 0, #$EB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' 7 '#$CE#$C1' 9, '#$DB#$D2#$C9#$C6#$D4' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1'', 0);
  for I := 0 to 2 do
    for J := 0 to 3 do
      GridText(G, 1 + I * 9, 2 + J, Frames[I, J], 0);
  GridText(G, 1, 7, #$90#$91#$92#$8D#$8B#$8C#$8E#$8F'', 0);
  GridText(G, 10, 7, #$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', 0);
  GridText(G, 20, 7, #$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1'', AttrInverse);
  GridText(G, 1, 8, #$D0#$A6#$C4#$CB#$D2#$C5#$D3#$CC#$C5#$CE#$C9#$CA'', AttrUnderline);
  GridText(G, 14, 8, #$D0#$D2#$C9#$D4#$C5#$CD#$CE#$C5#$CE#$C9#$CA'', AttrDim);
  GridText(G, 1, 9, 'program Hi; { #$&<>@ }', 0);
  GridText(G, 1, 10, 'begin a[1]:=b\c^; x:=~y|z end.', 0);
  GridText(G, 1, 11, #$F0#$C1#$CD''''#$D1#$D4#$D8' '#$F7#$C1#$D3#$C9#$CC#$D1' '#$FE#$C5#$C2#$C1#$CE#$C9#$CB#$C1' '#$AD#$A4#$A6#$A7'', 0);
  for C := 0 to 7 do
    GridPut(G, 31 + C, 2, $2588, 0);
  FrameInitScaled(F, GridPixelW(G), GridPixelH(G), SceneScale);
  DrawGrid(F, 0, 0, G);
end;

var
  SceneDlg: TDialog;

function BuildScene(const Name: string; out F: TFrame): Boolean;
var
  Wm: TWm;
  Dmg: TRegion;
begin
  Result := True;
  FrameInitScaled(F, SceneWidth, SceneHeight, SceneScale);
  if Name = 'empty' then
    Exit;
  if Name = 'rect' then
  begin
    FillRect(F, 20, 16, 100, 64, PatGray25);
    FrameRect(F, 20, 16, 100, 64, True);
    Exit;
  end;
  if Name = 'showcase' then
  begin
    BuildShowcase(Wm, F);
    Exit;
  end;
  if Name = 'boot' then
  begin
    BuildBootDesktop(Wm, F, '12:34');    { час, з яким CI запуска╓ QEMU }
    Exit;
  end;
  if Name = 'commander' then
  begin
    BuildCommanderScene(Wm, F);
    Exit;
  end;
  if Name = 'commander-confirm' then
  begin
    BuildCommanderScene(Wm, F);
    SceneFm.GoTo_(0, '/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'');
    SceneFm.GoTo_(1, '/');
    SceneFm.Active := 0;
    SceneFm.Panel[0].Marked[1] := True;
    SceneFm.Panel[0].Marked[2] := True;
    SetLength(Dmg, 0);
    WmCommanderCmd(Wm, cmFmDelete, Dmg);
    WmPaintAll(Wm, F);
    Exit;
  end;
  if Name = 'dialog' then
  begin
    BuildDialogScene(Wm, F, SceneDlg);
    Exit;
  end;
  if Name = 'specimen' then
  begin
    BuildSpecimen(F);
    Exit;
  end;
  if Name = 'cells' then
  begin
    BuildCells(F);
    Exit;
  end;
  if Name <> 'desktop' then
  begin
    Result := False;
    Exit;
  end;
  BuildDesktop(Wm, F);
end;

end.
