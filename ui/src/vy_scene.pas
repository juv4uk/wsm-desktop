{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Еталонні сцени (#948). Сцена desktop збирається менеджером вікон (віха M1) і
  має бути ідентичною сцені M0: еталон ui/expected/m0-desktop.pbm лишився
  без змін, а тест порівнює його з малюванням по областях.

  Назви вікон і меню в цих сценах замінені чорними рисками, тож еталони M0..M3
  не залежать від шрифту. Текст показує сцена specimen (зразок шрифту «Вишнева»).
}
unit vy_scene;

{$mode objfpc}{$H+}

interface

uses
  vy_frame, vy_region, vy_wm, vy_text, vy_events, vy_cells, vy_ctrl, vy_fm, vy_realfs, vy_sysicons;

const
  SceneWidth = 120;
  SceneHeight = 80;
  ShowcaseWidth = 960;    { 16:9; x2 = 1920x1080, на 1280x720 масштаб x1 (рішення власника 2026-12-14: стартове 960x540) }
  ShowcaseHeight = 540;
  SystemIconsSceneTitle = 'Системні знаки Вишні';
  SystemIconsSceneSubtitle = '12 власних однобітових знаків 32x32; показані звичайний та інверсний режими';
  SystemIconsSceneFooter = '32x32 | чорний на світлому | білий на темному | масштаб 1:1';

var
  { Командер показує справжні файли (лише читання), коли це живий робочий стіл на Linux.
    Хостові перевірки й сцени лишаються на демонстраційних файлах. Ставить vy_run. }
  FilesReal: Boolean = False;
  { Масштаб кадрів сцен: 1 для еталонів, більше для перегляду у справжніх пікселях. }
  SceneScale: LongInt = 1;

{ Назви сцен: empty, rect, desktop, showcase, specimen, cells. }
function BuildScene(const Name: string; out F: TFrame): Boolean;
{ Створює менеджер із демонстраційними вікнами й малює його в F. }
procedure BuildDesktop(var Wm: TWm; var F: TFrame);
{ Показ із текстом: кадр 960x540, назви вікон і меню шрифтом «Вишнева». }
procedure BuildShowcase(var Wm: TWm; var F: TFrame);
{ Діалог із усіма елементами керування; Dlg лишається за викликачем. }
procedure BuildDialogScene(var Wm: TWm; var F: TFrame; var Dlg: TDialog);
{ Вишня Командер на файловій системі в пам'яті. }
procedure BuildCommanderScene(var Wm: TWm; var F: TFrame);
{ Демонстраційний Командер на файловій системі в пам'яті; створюється один раз.
  Справжньої файлової системи в образі ще немає. }
function SampleCommander: TCommander;
{ Командер для команди «files»: справжня файлова система лише для читання, якщо
  FilesReal, інакше демонстраційна. Title отримує заголовок вікна. }
function FilesCommander(out Title: string): TCommander;

implementation

var
  SceneFs: TMemFs;
  SceneFm: TCommander;

function SampleCommander: TCommander;
begin
  if SceneFs = nil then
  begin
    SceneFs := TMemFs.Create;
    SceneFs.AddDir('/Документи'); SceneFs.AddFile('/Документи/лист.txt', 1200);
    SceneFs.AddFile('/Документи/звіт.txt', 56000);
    SceneFs.AddDir('/Малюнки'); SceneFs.AddFile('/Малюнки/вишня.pbm', 4000);
    SceneFs.AddDir('/Музика'); SceneFs.AddDir('/Архів');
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
    Title := 'Вишня Командер (демо-файли в пам''яті)';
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

{ Меню програми з трьох списків: Файл, Правка (вимкнені пункти), Вікно. Правка потрібна
  лише програмам, що працюють із текстом; без неї заголовок лишається порожнім. }
procedure BuildAppMenu(var Wm: TWm; App: LongInt; const Name: string; HasClose, HasEdit: Boolean);
begin
  WmAppSetName(Wm, App, Name);
  WmAppSetMenuName(Wm, App, 0, 'Файл');
  WmAppSetMenuName(Wm, App, 2, 'Вікно');
  if HasClose then
    WmAppAddItem(Wm, App, 0, 'Закрити вікно', 'Alt+F4', cmClose);
  if HasClose then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, 'Вийти', '', cmQuit);
  if HasEdit then
  begin
    WmAppSetMenuName(Wm, App, 1, 'Правка');
    WmAppAddItem(Wm, App, 1, 'Скасувати', 'Ctrl+Z', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вирізати', 'Ctrl+X', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Копіювати', 'Ctrl+C', MiDisabled);
    WmAppAddItem(Wm, App, 1, 'Вставити', 'Ctrl+V', MiDisabled);
  end;
  WmAppAddItem(Wm, App, 2, 'Розгорнути', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, 2, 'Наступне вікно', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, 2, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 2, 'Увага...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, 2, 'Диспетчер завдань...', 'Ctrl+Shift+Esc', cmTaskMgr);
  WmAppAddItem(Wm, App, 2, 'Командер...', 'Super+E', cmFiles);
  WmAppAddItem(Wm, App, 2, 'Щиток...', '', cmDashboard);
  WmAppAddItem(Wm, App, 2, 'Налаштування...', '', cmSettings);
  WmAppAddItem(Wm, App, 2, 'Стіл на місце', '', cmHomeView);
  WmAppAddItem(Wm, App, 2, 'Док', 'Super', cmDock);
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

{ Окрема сцена для реального перегляду 32×32 системних знаків у TFrame. }
procedure BuildSystemIconsScene(var F: TFrame);
const
  Columns = 4;
  Rows = (SystemIconCount + Columns - 1) div Columns;
  CellWidth = 216;
  CellHeight = 148;
  CellGapX = 8;
  CellGapY = 8;
  Left = 32;
  Top = 60;
var
  I, Col, Row, CellX, CellY, NormalX, InverseX: LongInt;
  Caption: string;
begin
  FrameInitScaled(F, ShowcaseWidth, ShowcaseHeight, SceneScale);
  FillRect(F, 0, 0, ShowcaseWidth, ShowcaseHeight, PatWhite);
  DrawText(F, Left, 12, SystemIconsSceneTitle, True);
  DrawText(F, Left, 26, SystemIconsSceneSubtitle, True);
  HLine(F, Left, ShowcaseWidth - Left, 44, True);

  for I := 0 to SystemIconCount - 1 do
  begin
    Col := I mod Columns;
    Row := I div Columns;
    CellX := Left + Col * (CellWidth + CellGapX);
    CellY := Top + Row * (CellHeight + CellGapY);

    FillRect(F, CellX + 1, CellY + 1, CellX + CellWidth - 1,
      CellY + CellHeight - 1, PatWhite);
    FrameRect(F, CellX, CellY, CellX + CellWidth, CellY + CellHeight, True);

    NormalX := CellX + 50;
    InverseX := CellX + 134;
    DrawText(F, CellX + 66 - TextWidth('Світле') div 2, CellY + 2, 'Світле', True);
    DrawText(F, CellX + 150 - TextWidth('Темне') div 2, CellY + 2, 'Темне', True);
    DrawSystemIcon(F, NormalX, CellY + 17, TSystemIcon(I), False);

    FillRect(F, InverseX - 5, CellY + 12, InverseX + SystemIconSize + 5,
      CellY + 54, PatBlack);
    DrawSystemIcon(F, InverseX, CellY + 17, TSystemIcon(I), True);

    Caption := SystemIconName(TSystemIcon(I));
    DrawText(F, CellX + (CellWidth - TextWidth(Caption)) div 2,
      CellY + 62, Caption, True);
  end;

  DrawText(F, Left, 526, SystemIconsSceneFooter, True);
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
    DrawText(F, 4, Y, Lines[I], True);
    Inc(Y, 13);
  end;
end;

{ Зразок сітки клітинок: рамки одинарні, подвійні, змішані, блоки, атрибути, код. }
procedure BuildCells(var F: TFrame);
const
  Frames: array[0..2, 0..3] of string = (
    ('┌──┬──┐', '│  │  │', '├──┼──┤', '└──┴──┘'),
    ('╔══╦══╗', '║  ║  ║', '╠══╬══╣', '╚══╩══╝'),
    ('╒══╤══╕', '│  │  │', '╞══╪══╡', '╘══╧══╛'));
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
  if Name = 'sysicons' then
  begin
    BuildSystemIconsScene(F);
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
