{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Еталонні сцени (#948). Сцена desktop збирається менеджером вікон (віха M1) і
  має бути ідентичною сцені M0: еталон ui/expected/m0-desktop.pbm лишився
  без змін, а тест порівнює його з малюванням по областях.

  Назви вікон і меню в цих сценах замінені чорними рисками, тож еталони M0..M3
  не залежать від шрифту. Текст показує сцена specimen (зразок шрифту "Вишнева").
}
unit vy_scene;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_frame, vy_region, vy_text, vy_cells, vy_ctrl, vy_fm, vy_fm_fs,
  {$IFNDEF WSM_KERNEL}vy_realfs,{$ENDIF}
  vy_app, vy_programs, vy_cmd, vy_wm_menu, vy_wm_dock, vy_wm_commander, vy_wm_paint, vy_wm_core;

const
  SceneWidth = 120;
  SceneHeight = 80;
  ShowcaseWidth = 960;    { 16:9; x2 = 1920x1080, на 1280x720 масштаб x1 (рішення власника 2026-12-14: стартове 960x540) }
  ShowcaseHeight = 540;

var
{$IFNDEF WSM_KERNEL}
  { Справжня файлова система Linux доступна лише в хостовому вікні. }
  FilesReal: Boolean = False;
{$ENDIF}
  { Файли з диска для команди "files", коли є власне джерело (ядро: том «Комори»).
    Ставить той, хто його створив; тоді FilesReal і демо не вживаються.
    Порожній запис (Ctx = nil) означає "джерела нема". }
  FilesSource: TFs;
  { Масштаб кадрів сцен: 1 для еталонів, більше для перегляду у справжніх пікселях. }
  SceneScale: LongInt = 1;

{ Назви сцен: empty, rect, desktop, showcase, boot, specimen, cells. }
function BuildScene(const Name: string; var F: TFrame): Boolean;
{ Створює менеджер із демонстраційними вікнами й малює його в F. }
procedure BuildDesktop(var Wm: TWm; var F: TFrame);
{ Показ із текстом: кадр 960x540, назви вікон і меню шрифтом "Вишнева". }
procedure BuildShowcase(var Wm: TWm; var F: TFrame);
{ Стіл, з якого починає жива система: значки й меню, без вікон. Кадр того ж розміру,
  що й у показу. }
procedure BuildStartDesktop(var Wm: TWm; var F: TFrame);
{ Стіл, з яким стартує ядро: чистий стіл зі значками програм, як у живій системі. }
procedure BuildBootDesktop(var Wm: TWm; var F: TFrame; const Clock: string);
{ Діалог із усіма елементами керування; Dlg лишається за викликачем. }
procedure BuildDialogScene(var Wm: TWm; var F: TFrame; var Dlg: TDialog);
{ Вишня Командер на файловій системі в пам'яті. }
procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
{ Демонстраційний Командер на файловій системі в пам'яті; створюється один раз.
  Справжньої файлової системи в образі ще немає. Повертається покажчик на
  спільний запис, щоб його стан не розходився з копіями. }
function SampleCommander: PCommander;
{ Командер для команди "files": справжня файлова система лише для читання, якщо
  FilesReal, інакше демонстраційна. Title отримує заголовок вікна. }
function FilesCommander(var Title: string): PCommander;

implementation

uses
  vy_actions, vy_actions_system, vy_actions_power_menu
  {$IFNDEF WSM_KERNEL}, vy_services_host, vy_network_host{$ENDIF};

var
  SceneFs: TMemFs;
  SceneFm: TCommander;

function SampleCommander: PCommander;
begin
  { Порожній Fs.Ctx означає, що Командер ще не створено. }
  if SceneFm.Fs.Ctx = nil then
  begin
    MemFsInit(SceneFs);
    MemFsAddDir(SceneFs, '/Документи'); MemFsAddFile(SceneFs, '/Документи/лист.txt', 1200);
    MemFsAddFile(SceneFs, '/Документи/звіт.txt', 56000);
    MemFsAddDir(SceneFs, '/Малюнки'); MemFsAddFile(SceneFs, '/Малюнки/вишня.pbm', 4000);
    MemFsAddDir(SceneFs, '/Музика'); MemFsAddDir(SceneFs, '/Архів');
    MemFsAddFile(SceneFs, '/readme.txt', 800); MemFsAddFile(SceneFs, '/vyshnia.img', 3200000);
    CommanderInit(SceneFm, MemFsAsFs(SceneFs));
    CommanderGoTo(SceneFm, 1, '/Документи');
  end;
  SampleCommander := @SceneFm;
end;

var
  DiskFm: TCommander;
{$IFNDEF WSM_KERNEL}
  RealFm: TCommander;
  { Контекст хостової файлової системи живе стільки ж, скільки Командер. }
  SceneRealFs: TRealFs;
{$ENDIF}

function FilesCommander(var Title: string): PCommander;
begin
  if FilesSource.Ctx <> nil then
  begin
    if DiskFm.Fs.Ctx = nil then
      CommanderInit(DiskFm, FilesSource);
    Title := 'Вишня Командер (файли на диску)';
    FilesCommander := @DiskFm;
  end
{$IFNDEF WSM_KERNEL}
  else if FilesReal then
  begin
    if RealFm.Fs.Ctx = nil then
    begin
      RealFsInit(SceneRealFs, '/');
      CommanderInit(RealFm, RealFsAsFs(SceneRealFs));
    end;
    Title := 'Вишня Командер (файли, лише читання)';
    FilesCommander := @RealFm;
  end
{$ENDIF}
  else
  begin
    Title := 'Вишня Командер (демо-файли в пам''яті)';
    FilesCommander := SampleCommander;
  end;
end;

procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
begin
  SampleCommander;
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmCommanderMenu(Wm, 0);
  WmAddCommander(Wm, 30, 24, 400, 200, @SceneFm, 'Вишня Командер', 0);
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
  DlgListAdd(Dlg, L, 'Домівка');
  DlgListAdd(Dlg, L, 'Документи');
  DlgListAdd(Dlg, L, 'Малюнки');
  DlgListAdd(Dlg, L, 'Робочий стіл');
  DlgCheck(Dlg, 40, 66, 'Лише для читання', False);
  DlgButton(Dlg, 100, 82, 40, 'Гаразд', 1, True);
  DlgButton(Dlg, 146, 82, 50, 'Скасувати', 2, False);
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  WmAppSetName(Wm, 0, 'Стіл');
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

{ Пункт меню з єдиної таблиці vy_cmd (#1700). Підпис, підказка клавіші й код дії
  беруться з того самого запису, що дає клавіші реєстру та стрічку вікна, тож другої
  копії цих рядків у сцені немає. OpensWindow додає трикрапку, якщо її ще немає: пункт
  відкриває вікно - це властивість місця, а не назви. Невідомий Id не зникає мовчки:
  у меню лишається сам ідентифікатор, і це ловить самотест. }
procedure AddStandard(var Wm: TWm; App, Menu: LongInt; const Id: string; OpensWindow: Boolean);
var
  S: LongInt;
  Caption, Hint: string;
begin
  S := StandardIndex(Id);
  if S < 0 then
  begin
    WmAppAddItem(Wm, App, Menu, Id, '', MiDisabled);
    Exit;
  end;
  Caption := StandardCaption(S);
  if OpensWindow and ((Length(Caption) < 3) or
    (Copy(Caption, Length(Caption) - 2, 3) <> '...')) then
    Caption := Caption + '...';
  Hint := StandardHintText(S);
  WmAppAddItem(Wm, App, Menu, Caption, Hint, StandardActionCode(S));
end;

{ Меню програми з трьох списків: Файл, Правка (вимкнені пункти), Вікно. Правка потрібна
  лише програмам, що працюють із текстом; без неї заголовок лишається порожнім. }
procedure BuildAppMenu(var Wm: TWm; App: LongInt; const Name: string; HasClose, HasEdit: Boolean);
var
  P: LongInt;
  Capability: TPowerCapability;
  PowerError: TActionError;
begin
  WmAppSetName(Wm, App, Name);
  WmAppSetMenuName(Wm, App, 0, StdRibbonFile);
  WmAppSetMenuName(Wm, App, 2, StdRibbonWindow);
  if HasClose then
  begin
    AddStandard(Wm, App, 0, 'close', False);
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  end;
  AddStandard(Wm, App, 0, 'quit', False);
  { Та сама системна група є на стартовому столі й у демо-вікнах. }
  Capability.CanShutdown := False;
  Capability.CanReboot := False;
  AppendSystemPowerActions(Wm, App, Capability, PowerError);
  if HasEdit then
  begin
    WmAppSetMenuName(Wm, App, 1, 'Правка');
    WmAppAddItem(Wm, App, 1, 'Скасувати', 'Ctrl+Z', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вирізати', 'Ctrl+X', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Копіювати', 'Ctrl+C', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вставити', 'Ctrl+V', MiDisabled);
  end;
  AddStandard(Wm, App, 2, 'zoom', False);
  AddStandard(Wm, App, 2, 'next-window', False);
  WmAppAddItem(Wm, App, 2, '-', '', MiSeparator);
  AddStandard(Wm, App, 2, 'attention', True);
  AddStandard(Wm, App, 2, 'task-manager', True);
  AddStandard(Wm, App, 2, 'files', True);
  AddStandard(Wm, App, 2, 'dashboard', True);
  AddStandard(Wm, App, 2, 'settings', True);
  AddStandard(Wm, App, 2, 'home-view', False);
  AddStandard(Wm, App, 2, 'action-search', True);
  ProgramsRegister;
{$IFNDEF WSM_KERNEL}
  { Хостові читачі служб і мережі використовують сокетний транспорт. }
  ServicesHostBind;
  NetworkHostBind;
{$ENDIF}
  for P := 0 to AppCount - 1 do
    WmAppAddItem(Wm, App, 2, AppTitle(AppFirstUser + P) + '...', '', CmdLaunch + P);
  AddStandard(Wm, App, 2, 'dock', False);   { лишається останнім }
end;

procedure BuildShowcase(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  { Програми: 0 стіл (без вікон), 1 Нотатки, 2 Журнал подій, 3 Про систему. Кожна має своє меню. }
  BuildAppMenu(Wm, 0, 'Стіл', False, False);
  BuildAppMenu(Wm, 1, 'Нотатки', True, True);
  WmAppAddItem(Wm, 2, 0, 'Очистити журнал', 'Ctrl+K', CmdAppBase + 1);   { власний пункт програми }
  BuildAppMenu(Wm, 2, 'Журнал подій', True, False);
  BuildAppMenu(Wm, 3, 'Про систему', True, True);
  WmAdd(Wm, 14, 22, 150, 80, 4, 'Нотатки', 1);
  WmAdd(Wm, 96, 48, 170, 100, 5, 'Журнал подій', 2);
  WmAdd(Wm, 160, 22, 140, 84, 3, 'Про систему', 3);
  WmMenuReload(Wm);
  WmPaintAll(Wm, F);
end;

procedure BuildStartDesktop(var Wm: TWm; var F: TFrame);
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  WmInit(Wm, ShowcaseWidth, ShowcaseHeight);
  BuildAppMenu(Wm, 0, 'Стіл', False, False);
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
  RgnClear(Damage);
  WmDockApply(Wm, Damage);
  WmPaintAll(Wm, F);
end;

{ Зразок шрифту: абетка, цифри, розділові, латиниця, рядок із апострофом. }
procedure BuildSpecimen(var F: TFrame);
const
  Lines: array[0..8] of string = (
    'АБВГҐДЕЄЖЗИІЇЙКЛМ',
    'НОПРСТУФХЦЧШЩЬЮЯ',
    'абвгґдеєжзиіїйклм',
    'нопрстуфхцчшщьюя',
    '0123456789 .,:;!?-',
    'ABCDEFGHIJKLMNOPQRS',
    'abcdefghijklmnopqrs',
    'Пам''ять Василя Чебаника',
    'Вишнева: Щастя, їжак, ґанок');
var
  I, Y: LongInt;
begin
  FrameInitScaled(F, 8 + 28 * 6, 6 + Length(Lines) * 13, SceneScale);
  FillRect(F, 0, 0, FrameW(F), FrameH(F), PatWhite);
  Y := 4;
  for I := 0 to High(Lines) do
  begin
    DrawTextUtf8(F, 4, Y, Lines[I], True);
    Inc(Y, 13);
  end;
end;

{ Зразок сітки клітинок: рамки одинарні, подвійні, змішані, блоки, атрибути, код. }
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
  GridText(G, 1, 0, 'Клітинка 7 на 9, шрифт Вишнева', 0);
  for I := 0 to 2 do
    for J := 0 to 3 do
      GridText(G, 1 + I * 9, 2 + J, Frames[I, J], 0);
  GridText(G, 1, 7, '░▒▓█▀▄▌▐', 0);
  GridText(G, 10, 7, 'звичайний', 0);
  GridText(G, 20, 7, 'інверсія', AttrInverse);
  GridText(G, 1, 8, 'підкреслений', AttrUnderline);
  GridText(G, 14, 8, 'притемнений', AttrDim);
  GridText(G, 1, 9, 'program Hi; { #$&<>@ }', 0);
  GridText(G, 1, 10, 'begin a[1]:=b\c^; x:=~y|z end.', 0);
  GridText(G, 1, 11, 'Пам''ять Василя Чебаника ґєії', 0);
  for C := 0 to 7 do
    GridPut(G, 31 + C, 2, $2588, 0);
  FrameInitScaled(F, GridPixelW(G), GridPixelH(G), SceneScale);
  DrawGrid(F, 0, 0, G);
end;

var
  SceneDlg: TDialog;

function BuildScene(const Name: string; var F: TFrame): Boolean;
var
  Wm: TWm;
  Dmg: TRegion;
begin
  BuildScene := True;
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
    BuildBootDesktop(Wm, F, '12:34');    { час, з яким CI запускає QEMU }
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
    CommanderGoTo(SceneFm, 0, '/Документи');
    CommanderGoTo(SceneFm, 1, '/');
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
    BuildScene := False;
    Exit;
  end;
  BuildDesktop(Wm, F);
end;

end.
