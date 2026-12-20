{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Еталонн╕ сцени (#948). Сцена desktop збира╓ться менеджером в╕кон (в╕ха M1) ╕
  ма╓ бути ╕дентичною сцен╕ M0: еталон ui/expected/m0-desktop.pbm лишився
  без зм╕н, а тест пор╕вню╓ його з малюванням по областях.

  Назви в╕кон ╕ меню в цих сценах зам╕нен╕ чорними рисками, тож еталони M0..M3
  не залежать в╕д шрифту. Текст показу╓ сцена specimen (зразок шрифту "Вишнева").
}
unit vy_scene;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    SceneFs.AddDir('/Документи'); SceneFs.AddFile('/Документи/лист.txt', 1200);
    SceneFs.AddFile('/Документи/зв╕т.txt', 56000);
    SceneFs.AddDir('/Малюнки'); SceneFs.AddFile('/Малюнки/вишня.pbm', 4000);
    SceneFs.AddDir('/Музика'); SceneFs.AddDir('/Арх╕в');
    SceneFs.AddFile('/readme.txt', 800); SceneFs.AddFile('/vyshnia.img', 3200000);
    SceneFm := TCommander.Create(SceneFs);
    SceneFm.GoTo_(1, '/Документи');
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
    Title := 'Вишня Командер (файли, лише читання)';
    Result := RealFm;
  end
  else
  begin
    Title := 'Вишня Командер (демо-файли в пам''ят╕)';
    Result := SampleCommander;
  end;
end;

procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
begin
  SampleCommander;
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmCommanderMenu(Wm, 0);
  WmAddCommander(Wm, 30, 24, 400, 200, SceneFm, 'Вишня Командер', 0);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildDialogScene(var Wm: TWm; var F: TFrame; var Dlg: TDialog);
var
  L: LongInt;
begin
  DlgInit(Dlg);
  Dlg.CancelCmd := 2;
  DlgLabel(Dlg, 6, 6, 'Назва:');
  DlgField(Dlg, 40, 4, 150, 'Нотатка');
  DlgLabel(Dlg, 6, 22, 'Тека:');
  L := DlgList(Dlg, 40, 20, 150, 42);
  DlgListAdd(Dlg, L, 'Дом╕вка');
  DlgListAdd(Dlg, L, 'Документи');
  DlgListAdd(Dlg, L, 'Малюнки');
  DlgListAdd(Dlg, L, 'Робочий ст╕л');
  DlgCheck(Dlg, 40, 66, 'Лише для читання', False);
  DlgButton(Dlg, 100, 82, 40, 'Гаразд', 1, True);
  DlgButton(Dlg, 146, 82, 50, 'Скасувати', 2, False);
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmAppSetName(Wm, 0, 'Ст╕л');
  WmAppSetMenuName(Wm, 0, 0, 'Файл');
  WmAddDialog(Wm, 110, 60, 202, 102, @Dlg, 'Зберегти як', 0);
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
  WmAppSetMenuName(Wm, App, 0, 'Файл');
  WmAppSetMenuName(Wm, App, 2, 'В╕кно');
  if HasClose then
    WmAppAddItem(Wm, App, 0, 'Закрити в╕кно', 'Alt+F4', cmClose);
  if HasClose then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, 'Вийти', '', cmQuit);
  { Та сама системна група ╓ на стартовому стол╕ й у демо-в╕кнах. }
  Capability.CanShutdown := False;
  Capability.CanReboot := False;
  AppendSystemPowerActions(Wm, App, Capability, PowerError);
  if HasEdit then
  begin
    WmAppSetMenuName(Wm, App, 1, 'Правка');
    WmAppAddItem(Wm, App, 1, 'Скасувати', 'Ctrl+Z', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вир╕зати', 'Ctrl+X', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Коп╕ювати', 'Ctrl+C', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вставити', 'Ctrl+V', MiDisabled);
  end;
  WmAppAddItem(Wm, App, 2, 'Розгорнути', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, 2, 'Наступне в╕кно', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, 2, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 2, 'Увага...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, 2, 'Диспетчер завдань...', 'Ctrl+Shift+Esc', cmTaskMgr);
  WmAppAddItem(Wm, App, 2, 'Командер...', 'Super+E', cmFiles);
  WmAppAddItem(Wm, App, 2, 'Щиток...', '', cmDashboard);
  WmAppAddItem(Wm, App, 2, 'Налаштування...', '', cmSettings);
  WmAppAddItem(Wm, App, 2, 'Ст╕л на м╕сце', '', cmHomeView);
  WmAppAddItem(Wm, App, 2, 'Знайти д╕ю...', 'Ctrl+Shift+P', cmActionSearch);
  ProgramsRegister;
  ServicesHostBind;
  NetworkHostBind;
  for P := 0 to AppCount - 1 do
    WmAppAddItem(Wm, App, 2, AppTitle(AppFirstUser + P) + '...', '', CmdLaunch + P);
  WmAppAddItem(Wm, App, 2, 'Док', 'Super', cmDock);   { лиша╓ться останн╕м }
end;

procedure BuildShowcase(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  { Програми: 0 ст╕л (без в╕кон), 1 Нотатки, 2 Журнал под╕й, 3 Про систему. Кожна ма╓ сво╓ меню. }
  BuildAppMenu(Wm, 0, 'Ст╕л', False, False);
  BuildAppMenu(Wm, 1, 'Нотатки', True, True);
  WmAppAddItem(Wm, 2, 0, 'Очистити журнал', 'Ctrl+K', CmdAppBase + 1);   { власний пункт програми }
  BuildAppMenu(Wm, 2, 'Журнал под╕й', True, False);
  BuildAppMenu(Wm, 3, 'Про систему', True, True);
  WmAdd(Wm, 14, 22, 150, 80, 4, 'Нотатки', 1);
  WmAdd(Wm, 96, 48, 170, 100, 5, 'Журнал под╕й', 2);
  WmAdd(Wm, 160, 22, 140, 84, 3, 'Про систему', 3);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildStartDesktop(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  BuildAppMenu(Wm, 0, 'Ст╕л', False, False);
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
    'АБВГ╫ДЕ╢ЖЗИ╤╥ЙКЛМ',
    'НОПРСТУФХЦЧШЩЬЮЯ',
    'абвг╜де╓жзи╕╖йклм',
    'нопрстуфхцчшщьюя',
    '0123456789 .,:;!?-',
    'ABCDEFGHIJKLMNOPQRS',
    'abcdefghijklmnopqrs',
    'Пам''ять Василя Чебаника',
    'Вишнева: Щастя, ╖жак, ╜анок');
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
    ('┌──┬──┐', '│  │  │', '├──┼──┤', '└──┴──┘'),
    ('╔══╦══╗', '║  ║  ║', '╠══╬══╣', '╚══╩══╝'),
    ('╒══╦══╗', '│  │  │', '╞══╪══╡', '╘══╧══╛'));
var
  G: TCellGrid;
  I, J, C: LongInt;
begin
  GridInit(G, 40, 13);
  GridText(G, 1, 0, 'Кл╕тинка 7 на 9, шрифт Вишнева', 0);
  for I := 0 to 2 do
    for J := 0 to 3 do
      GridText(G, 1 + I * 9, 2 + J, Frames[I, J], 0);
  GridText(G, 1, 7, '░▒▓█▀▄▌▐', 0);
  GridText(G, 10, 7, 'звичайний', 0);
  GridText(G, 20, 7, '╕нверс╕я', AttrInverse);
  GridText(G, 1, 8, 'п╕дкреслений', AttrUnderline);
  GridText(G, 14, 8, 'притемнений', AttrDim);
  GridText(G, 1, 9, 'program Hi; { #$&<>@ }', 0);
  GridText(G, 1, 10, 'begin a[1]:=b\c^; x:=~y|z end.', 0);
  GridText(G, 1, 11, 'Пам''ять Василя Чебаника ╜╓╕╖', 0);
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
    SceneFm.GoTo_(0, '/Документи');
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
