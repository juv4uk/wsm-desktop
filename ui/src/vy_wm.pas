{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Менеджер в╕кон (в╕ха M1, #948).

  Правила (описан╕ в docs/UI-SYSTEM.md, розд╕л 3a):
    * в╕кна впорядкован╕ в╕д заднього до переднього; передн╓ в╕кно активне;
    * кнопки "згорнути, розгорнути, закрити" стоять справа в заголовку;
    * кл╕к по в╕кну п╕дн╕ма╓ його; тягнути можна за заголовок; кнопка
      "закрити" прибира╓ в╕кно (згортання й розгортання ще не зроблен╕);
    * малювання без заднього буфера: кожне в╕кно малю╓ться лише у свою ВИДИМУ
      область = прямокутник в╕кна (разом ╕з т╕нню) м╕нус в╕кна попереду.
      Кожен п╕ксель запису╓ться один раз, а перемальову╓ться лише пошкоджена
      область.

  Еталон правильност╕: результат перемальовування по областях ма╓ зб╕гатися
  побайтово з повним малюванням "в╕д заднього до переднього" (WmPaintReference).
}
unit vy_wm;

{$mode objfpc}{$H+}

interface

uses
  vy_os, vy_region, vy_frame, vy_text, vy_cells, vy_ctrl, vy_fm, vy_events, vy_cmd, vy_layout, vy_screen, {$IFNDEF WSM_KERNEL}vy_net,{$ENDIF} vy_clock, vy_galaxy, vy_star, vy_ornament, vy_seed, vy_frametime, vy_icons, {$IFNDEF WSM_KERNEL}vy_shepherd,{$ENDIF} vy_sysinfo, vy_access, vy_easter, vy_theme, vy_desk_packages, vy_dock;

const
  WinMax = 16;
  MenuBarH = 11;   { рядки 0..10: стр╕чка меню й нижня л╕н╕я }
  CherryHitW = 14; { вишня зл╕ва в стр╕чц╕: до першого заголовка меню }
  ShadowPx = 2;
  TitleH = 10;
  MenuTitles = 10;
  DashTitles = 3;     { риски на м╕сц╕ заголовк╕в, поки меню без тексту }
  AppCommander = 5;    { номер програми Командера в TWm.Apps }
  AppDeskPackage = 7;  { картка встановленого пакета; одне в╕кно картки одночасно }
  cmFmCopy = 200;      { команди Вишн╕ Командера; система викону╓ ╖х сама }
  cmFmMove = 201;
  cmFmDelete = 202;
  cmFmMkDir = 203;
  cmFmUndo = 204;
  cmFmSwap = 205;
  cmFmUp = 206;
  cmFmEmptyTrash = 207;
  cmFmLast = 207;
  CmdAppBase = 100;   { Cmd >= 100: команда само╖ програми, система лише доставля╓ ╖╖ }
  AppCmdMax = 16;
  AppMax = 16;        { програм ╕з власним меню; 0 це ст╕л (нема╓ в╕кон) }
  MenuItemMax = 16;   { пункт╕в у випадаючому списку }
  MenuItemH = 11;     { висота пункту }
  MiDisabled = -1;    { Cmd пункту: вимкнений }
  MiSeparator = -2;   { Cmd пункту: розд╕лювач }
  DockH = 14;         { висота дока: верхня л╕н╕я, в╕дступ, плитки 10 п╕ксел╕в }
  DockTileW = 12;
  DockPitch = 14;
  GrowPx = 8;         { кут зм╕ни розм╕ру: квадрат у правому нижньому кут╕ в╕кна }
  MinWinW = 64;
  MinWinH = 32;
  DockEdgePx = 2;     { смуга внизу екрана, наведення на яку розкрива╓ док }

type
  TMenuItem = record
    { Довжини в БАЙТАХ, а укра╖нська л╕тера це 2 байти: з запасом, щоб рядки не обр╕зались. }
    Text: string[63];
    Hint: string[31];   { п╕дказка клав╕ш╕ праворуч }
    Cmd: LongInt;             { д╕я для CoreHandle (>= 0), MiDisabled або MiSeparator }
    Checked: Boolean;         { б╕ля пункту галочка (стан "ув╕мкнено") }
  end;

  TAboutInfo = record
    Version: string[15];
    Canvas: string[15];
    Scale: string[7];
    KeyboardMode: string[31];
    Keyboard: string[7];
    Uptime: string[31];
  end;

  TWindow = record
    X, Y, W, H: LongInt;
    Kind: LongInt;   { вм╕ст: 0 порожн╓, 1 с╕ра плашка, 2 рядки тексту }
    Maxed: Boolean;  { розгорнуте на весь екран п╕д стр╕чкою меню }
    SX, SY, SW, SH: LongInt;   { збережена геометр╕я до розгортання }
    Title: string[127];  { назва; порожня: у сценах без тексту малю╓ться риска }
    Minimized: Boolean; { згорнуте: на екран╕ його нема╓, лише плитка в доку }
    NoKey: Boolean;     { п╕дн╕ма╓ться, але клав╕ш не бере: фокус лиша╓ться в нижчому в╕кн╕ (панел╕) }
    Id: LongInt;        { незм╕нний номер: плитки дока не м╕няються м╕сцями при п╕дн╕манн╕ }
    AppId: LongInt;     { чия програма: в╕д не╖ береться меню, поки в╕кно активне }
    Grid: PCellGrid;    { Kind 6: с╕тка кл╕тинок програми; належить програм╕, не в╕кну }
    Dlg: PDialog;       { Kind 7: д╕алог з елемент╕в керування; належить тому, хто його створив }
    Fm: TCommander;     { Kind 8: Вишня Командер; належить тому, хто його створив }
    AboutInfo: TAboutInfo;
    AnimFrame: LongInt; { Kind 9: кадр ан╕мац╕╖ "Про систему" }
  end;

  { Меню програми як дан╕. Показу╓ться в стр╕чц╕, поки активне ╖╖ в╕кно. }
  TAppMenu = record
    Name: string[31];
    MenuName: array[0..MenuTitles - 1] of string[31];
    MenuCount: array[0..MenuTitles - 1] of LongInt;
    MenuItems: array[0..MenuTitles - 1, 0..MenuItemMax - 1] of TMenuItem;
  end;

  TWm = record
    ScreenW, ScreenH: LongInt;
    DisplayScale: LongInt; { фактичний масштаб лог╕чного полотна }
    Count: LongInt;
    Win: array[0..WinMax - 1] of TWindow;   { 0 = найдальше, Count-1 = передн╓ }
    ViewX, ViewY: LongInt;  { де початок початкового екрана в╕дносно в╕кна огляду: 0,0 це д╕м (ADR 0020) }
    Panning: Boolean;       { тягнеться порожн╓ м╕сце столу }
    PanLX, PanLY: LongInt;
    Dragging: Boolean;
    Resizing: Boolean;   { тягнеться кут зм╕ни розм╕ру переднього в╕кна }
    DragDX, DragDY: LongInt;
    MenuSel: LongInt;   { -1 меню закрите, 0..MenuTitles-1 вибраний заголовок }
    DockOpen: Boolean;    { док показано: закр╕плений або сплива╓ }
    DockPinned: Boolean;  { закр╕плено клав╕шею Super: сто╖ть, поки не натиснуть знову }
    DockHover: Boolean;   { сплива╓, поки вказ╕вник б╕ля нижнього краю або в доку }
    DockDlg: TDialog;     { стор╕нка "Док" }
    DockId: LongInt;      { Id в╕кна "Док" або 0 }
    DockDirty: Boolean;   { виб╕р зм╕нено: оболонц╕ час зберегти }
    NextId: LongInt;
    AttId: LongInt;       { Id в╕кна "Увага" або 0, якщо його нема╓ }
    AttDlg: TDialog;      { вм╕ст в╕кна "Увага": його власник система }
    ScrId: LongInt;       { Id в╕кна "Екран" або 0 }
    ScrDlg: TDialog;      { вм╕ст в╕кна "Екран": два списки й кнопки }
    SetId: LongInt;       { Id в╕кна "Налаштування" (список стор╕нок) або 0 }
    SetDlg: TDialog;
    KeyId: LongInt;       { Id в╕кна "Клав╕атура" або 0 }
    KeyDlg: TDialog;
    BgMode: LongInt;        { фон столу: 0 в╕зерунок, 1 галактика }
    BgNegative: Boolean;    { негатив: темн╕ зор╕ на св╕тлому }
    DeskId: LongInt;        { Id в╕кна "Ст╕л" або 0 }
    DeskDlg: TDialog;
    DeskApply: Boolean;
    DeskBgSel, DeskViewSel, DeskIconSel: LongInt;
    StarCmd: LongInt;       { команда, вибрана вусом програми; -1 нема }
    StarOpen: Boolean;      { зоря в╕дкрита (ADR 0030) }
    StarLevel: LongInt;     { 0 перша зоря, дал╕ п╕дзор╕ }
    StarCX, StarCY, StarMenu, StarSel: array[0..2] of LongInt;   { центр, меню й вибраний пром╕нь кожного р╕вня }
    CamX, CamY: Int64;      { центр огляду у св╕т╕, п╕ксел╕ (ADR 0022); 0,0 це центр галактики }
    Zoom: LongInt;          { р╕вень масштабу 0..ZoomMax: одна точка екрана це 2^Zoom п╕ксел╕в св╕ту }
    SeedId: LongInt;        { Id в╕кна "Зерно" або 0 }
    SeedDlg: TDialog;
    SeedDirty: Boolean;     { зерно зм╕нено: оболонка збер╕га╓ налаштування }
    SeedNear: array[0..NearMax - 1] of TStar;
    SeedNearN: LongInt;
    FrmId: LongInt;         { Id в╕кна "Кадр" або 0 }
    DashId: LongInt;        { Id в╕кна "Щиток" або 0 }
    SvcId: LongInt;         { Id в╕кна "Служби" або 0 }
    SvcDlg: TDialog;
    SvcSocket: string;      { сокет Shepherd (ADR 0026) }
    SysId: LongInt;         { Id в╕кна "Система" або 0 }
    AboutId: LongInt;       { Id в╕кна "Про систему" або 0 }
    DedicationId: LongInt; { Id в╕кна-присвяти Шоколадц╕ або 0 }
    DedicationDlg: TDialog;
    WishId: LongInt;       { Id в╕кна "К╕т каже" або 0 }
    WishDlg: TDialog;
    WishNext: LongInt;     { яке слово буде наступним }
    StarEyeOn: LongInt;    { око п╕д вказ╕вником: 0, seLeft, seRight }
    SysDlg: TDialog;
    SysRoot: string;        { кор╕нь, з якого чита╓ться система Guix (ADR 0027); '' у жив╕й систем╕ }
    DashDlg: TDialog;
    StartUs: Int64;         { коли система запущена (годинник кадр╕в), для часу роботи }
    IconsShown: Boolean;    { ╕конки програм на стол╕ (ADR 0024) }
    IconSel: LongInt;       { вибрана ╕конка або -1 }
    IconX, IconY: array[0..IconCount - 1] of LongInt;   { м╕сце ╕конок на стол╕ (ADR 0024) }
    IconDrag: Boolean;      { кнопка натиснута на ╕конц╕ }
    IconMoved: Boolean;     { ╕конку справд╕ потягнули }
    IconsDirty: Boolean;    { м╕сце ╕конок зм╕нено: оболонка збер╕га╓ налаштування }
    DeskPackages: TDeskPackages; { перев╕рен╕ картки з /bazar }
    DeskPackageSel: LongInt;     { вибраний пакет або -1 }
    DeskPackageOpenIndex: LongInt; { пакет у ╓диному в╕кн╕ картки або -1 }
    DeskPackageDlg: TDialog;
    IconDX, IconDY: LongInt;            { зсув вказ╕вника в╕дносно кута ╕конки }
    IconDownX, IconDownY: LongInt;      { де натиснули }
    IconOX, IconOY: LongInt;            { де ╕конка стояла до перетягування }
    FrmDlg: TDialog;
    ClockText: string[8]; { час у стр╕чц╕ меню; порожн╕й не малю╓ться (зада╓ оболонка) }
    Egg: TEgg;            { "Вишня на торт╕": поточний сюрприз }
    EggGarden: Boolean;   { 9 березня: рядок п╕д годинником (зада╓ оболонка) }
    ClockId: LongInt;     { Id в╕кна "Дата й час" або 0 }
    ClockDlg: TDialog;
    ClockApply: Boolean;
    AccessId: LongInt;      { Id в╕кна "Доступ агент╕в" або 0 }
    AccessDlg: TDialog;
    AccessApply: Boolean;   { проф╕ль зм╕нено людиною: оболонка збер╕га╓ налаштування }
    AccessSel: LongInt;     { яке право було обране (для повторного в╕дкриття) }
    ClockSel: LongInt;
    NetId: LongInt;       { Id в╕кна "Мережа" або 0 }
    NetDlg: TDialog;
    MouseId: LongInt;     { Id в╕кна "Миша" або 0 }
    MouseDlg: TDialog;
    MouseApply: Boolean;  { "Застосувати" на стор╕нц╕ миш╕ }
    MouseDblSel, MousePtrSel: LongInt;
    KeyApply: Boolean;    { людина натиснула "Застосувати" на стор╕нц╕ клав╕атури }
    KeyDelaySel, KeyRateSel: LongInt;
    ConfId: LongInt;      { Id в╕кна "Лишити цей вигляд?" або 0 }
    ConfDlg: TDialog;
    ScreenApply: Boolean; { людина натиснула "Застосувати": оболонка ма╓ перекласти екран }
    ScreenCanvas, ScreenScale: LongInt;   { що обрано: номер полотна й виб╕р масштабу }
    TaskId: LongInt;      { Id в╕кна диспетчера завдань або 0 }
    TaskDlg: TDialog;     { вм╕ст диспетчера: список в╕кон ╕ кнопки }
    TaskIds: array[0..15] of LongInt;   { Id в╕кна для кожного рядка списку }
    TaskCount: LongInt;
    FmId: LongInt;        { Id д╕алогу Командера (п╕дтвердження або нова тека) або 0 }
    FmDlg: TDialog;
    FmTarget: TCommander; { чий це д╕алог }
    FmMode: LongInt;      { 1 п╕дтвердження д╕╖, 2 назва ново╖ теки }
    QuitRequested: Boolean;   { стандартна команда "вийти": цикл показу завершу╓ться чисто }
    MenuName: array[0..MenuTitles - 1] of string[31];   { порожн╕: малюються риски }
    MenuOpen: Boolean;   { випадаючий список в╕дкрито п╕д вибраним заголовком }
    MenuPress: Boolean;  { кнопку натиснуто на заголовку й ще не в╕дпущено: в╕дпускання на пункт╕ викону╓ його }
    MenuItem: LongInt;   { вибраний пункт або -1 }
    MenuCount: array[0..MenuTitles - 1] of LongInt;
    MenuItems: array[0..MenuTitles - 1, 0..MenuItemMax - 1] of TMenuItem;
    { поточне меню вище це коп╕я меню програми MenuApp; сам╕ меню лежать тут }
    Apps: array[0..AppMax - 1] of TAppMenu;
    MenuApp: LongInt;
    { черга команд програм: пункт меню Cmd >= CmdAppBase ╕де активн╕й програм╕ }
    AppCmdN: LongInt;
    AppCmdApp: array[0..AppCmdMax - 1] of LongInt;
    AppCmdId: array[0..AppCmdMax - 1] of LongInt;
  end;

  { Вето на закриття в╕кна. Менеджер в╕кон НЕ зна╓, хто його
    ставить: в╕н не може ╕мпортувати vy_editor (той ╕мпорту╓ його).
    Тому р╕шення приходить гачком. Порожн╕й гачок = можна закривати
    (fail-open): без нього повед╕нка точно така, як була. }
  TCloseGuard = function(var Wm: TWm; Idx: LongInt;
    var Damage: TRegion): Boolean;

procedure WmInit(var Wm: TWm; AWidth, AHeight: LongInt);
function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string = ''; AppId: LongInt = 0): Boolean;
{ В╕кно з с╕ткою кл╕тинок (Kind 6): розм╕р береться з с╕тки. }
function WmAddSurface(var Wm: TWm; X, Y: LongInt; Grid: PCellGrid; const Title: string; AppId: LongInt): Boolean;
{ В╕кно-д╕алог (Kind 7): W ╕ H це розм╕р вм╕сту. Елементи керування малю╓ й обробля╓ vy_ctrl. }
function WmAddDialog(var Wm: TWm; X, Y, W, H: LongInt; Dlg: PDialog; const Title: string; AppId: LongInt): Boolean;
{ В╕кно Вишн╕ Командера (Kind 8): розм╕р зм╕ню╓ться, панел╕ п╕длаштовуються. }
function WmAddCommander(var Wm: TWm; X, Y, W, H: LongInt; Fm: TCommander; const Title: string; AppId: LongInt): Boolean;
{ Клав╕ша активному Командеру; True, якщо в╕н ╖╖ обробив. }
function WmCommanderKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ В╕кно "Увага" (Ctrl+Alt+Del): системне, поверх усього. Д╕╖: 1 закрити активну програму,
  2 вийти з оболонки, 3 скасувати. Повторне в╕дкриття лише п╕дн╕ма╓ наявне. }
{ Диспетчер завдань (Ctrl+Shift+Esc, або з в╕кна "Увага"): системне в╕кно з╕ списком в╕дкритих
  в╕кон. "Перейти" виводить вибране на передн╕й план (згорнуте в╕дновлю╓), "Закрити в╕кно"
  прибира╓ вибране, список оновлю╓ться. Показано вс╕ в╕кна, кр╕м самого диспетчера й "Уваги".
  Повторне в╕дкриття п╕дн╕ма╓ наявний. }
procedure WmTaskOpen(var Wm: TWm; var Damage: TRegion);
{ Викону╓ натиснуту кнопку диспетчера; виклика╓ться п╕сля кожно╖ под╕╖. }
procedure WmTaskTake(var Wm: TWm; var Damage: TRegion);
{ Меню Вишн╕ Командера для програми App: "Файл" (коп╕ювати, перем╕стити, видалити, нова тека,
  скасувати д╕ю) ╕ "Панель". Скорочень не признача╓: ╖х узгодить власник. }
procedure WmCommanderMenu(var Wm: TWm; App: LongInt);
{ В╕дкрива╓ в╕кно Командера для Fm (або п╕дн╕ма╓ наявне) ╕ ставить його меню. }
procedure WmOpenCommander(var Wm: TWm; Fm: TCommander; const Title: string; var Damage: TRegion);
{ Викону╓ команду cmFmXxx над Командером у передньому в╕кн╕. Д╕╖, що зм╕нюють файли, лише
  в╕дкривають д╕алог п╕дтвердження; н╕чого не викону╓ться без нього. }
procedure WmCommanderCmd(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
{ Забира╓ в╕дпов╕дь д╕алогу Командера; виклика╓ться п╕сля кожно╖ под╕╖. }
procedure WmFmTake(var Wm: TWm; var Damage: TRegion);
procedure WmAttentionOpen(var Wm: TWm; var Damage: TRegion);
{ В╕кно "Екран" (ADR 0018): полотно й масштаб. "Застосувати" ставить Wm.ScreenApply, решту робить
  оболонка (вона зна╓ справжн╕й екран). Cfg це поточний виб╕р, щоб показати його в списках. }
{ В╕кно "Налаштування" (Lisa: усе в одному м╕сц╕): список стор╕нок "Екран" ╕ "Клав╕атура". "В╕дкрити"
  в╕дкрива╓ обрану стор╕нку. Нов╕ стор╕нки додаються сюди ж. }
procedure WmSettingsOpen(var Wm: TWm; var Damage: TRegion);
procedure WmSettingsTake(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Клав╕атура": затримка й темп автоповтору, поле для спроби. "Застосувати" ставить
  Wm.KeyApply й залиша╓ в╕кно в╕дкритим, щоб одразу випробувати; решту робить оболонка. }
procedure WmKeyboardOpen(var Wm: TWm; var Damage: TRegion);
procedure WmKeyboardTake(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Миша": ╕нтервал подв╕йного клацання й швидк╕сть вказ╕вника. }
{ Стор╕нка "Мережа" (ADR 0019): лише читання, "Оновити" перечиту╓ стан. }
{ Стор╕нка "Дата й час": формат годинника; дата й час лише показуються. }
{ Стор╕нка "Ст╕л": фон (в╕зерунок або галактика), позитив чи негатив, "Перейти до". }
procedure WmDeskOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDeskTake(var Wm: TWm; var Damage: TRegion);
{ В╕кно "Про систему": в╕дкрива╓ться вишнею у стр╕чц╕ меню. Ан╕мац╕я лише у видимому в╕кн╕. }
procedure WmAboutInfo(const Wm: TWm; out Info: TAboutInfo);
procedure WmAboutOpen(var Wm: TWm; var Damage: TRegion);
procedure WmAboutTick(var Wm: TWm; var Damage: TRegion);
{ Ненав'язлива присвята з контекстного меню. }
procedure WmDedicationOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDedicationTake(var Wm: TWm; var Damage: TRegion);
{ Праве котяче око: коротке добре слово. }
procedure WmWishOpen(var Wm: TWm; var Damage: TRegion);
procedure WmWishTake(var Wm: TWm; var Damage: TRegion);
{ Переносить ст╕л так, щоб точка (Right, Up) у к╕лопарсеках в╕д центру галактики опинилась посередин╕ екрана. }
procedure WmGoToKpc(var Wm: TWm; Right, Up: Double; Z: LongInt; var Damage: TRegion);
{ Центр огляду в точку (WX, WY) св╕ту на р╕вн╕ Z. }
procedure WmGoTo(var Wm: TWm; WX, WY: Int64; Z: LongInt; var Damage: TRegion);
{ Р╕вень масштабу зм╕нено на Delta крок╕в (обмежено 0..ZoomMax); у в╕зерунку не д╕╓. }
procedure WmZoomBy(var Wm: TWm; Delta: LongInt; var Damage: TRegion);
{ Масштаб, яким справд╕ малю╓ться: у в╕зерунку завжди 0. }
function WmZoomEff(const Wm: TWm): LongInt;
{ Стор╕нка "Зерно": зерно св╕ту, найближч╕ зор╕, перейти до зор╕, ближче й дал╕. }
procedure WmSeedOpen(var Wm: TWm; var Damage: TRegion);
procedure WmSeedTake(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Кадр": ск╕льки кошту╓ кадр (малювання й виведення), див. vy_frametime. }
procedure WmFrameOpen(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Служби" (ADR 0026): стан служб Shepherd, лише читання. Show прийма╓ готовий перел╕к
  (для перев╕рок без сокета), Open пита╓ сокет Wm.SvcSocket. }
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
{$IFNDEF WSM_KERNEL}procedure WmServicesShow(var Wm: TWm; const SL: TShList; const Err: string; var Damage: TRegion);{$ENDIF}
procedure WmServicesTake(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Система" (ADR 0027): покол╕ння, ядро, пакети Guix, лише читання. Show малю╓ готовий
  розб╕р (для перев╕рок без файл╕в), Open чита╓ з Wm.SysRoot. }
procedure WmSystemOpen(var Wm: TWm; var Damage: TRegion);
procedure WmSystemShow(var Wm: TWm; const Info: TSysInfo; const Err: string; var Damage: TRegion);
procedure WmSystemTake(var Wm: TWm; var Damage: TRegion);
procedure WmDashOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDashTake(var Wm: TWm; var Damage: TRegion);
{ Час роботи словами: "3 год 5 хв", "12 хв 4 с", "7 с". }
function FormatUptime(Sec: Int64): string;
procedure WmFrameTake(var Wm: TWm; var Damage: TRegion);
procedure WmClockOpen(var Wm: TWm; var Damage: TRegion);
procedure WmClockTake(var Wm: TWm; var Damage: TRegion);
{ Стор╕нка "Доступ агент╕в" (issue 1251): що дозволено агентов╕. Р╕вень признача╓ лише
  людина тут; агентового шляху зм╕ни нема╓ (vy_access, AccessSet з asGui). }
procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);
procedure WmMouseOpen(var Wm: TWm; var Damage: TRegion);
procedure WmMouseTake(var Wm: TWm; var Damage: TRegion);
{ Подв╕йне клацання: на назв╕ в╕кна (поза кнопками) розгорта╓ або поверта╓ в╕кно, на списку д╕алогу
  натиска╓ кнопку за замовчуванням. Перше натискання пари оброблено як звичайне. }
procedure WmPointerDouble(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
{ П╕сля зм╕ни екрана: в╕кно "Лишити цей вигляд?" з╕ зворотним в╕дл╕ком. Безпечне значення (Enter, Esc)
  поверта╓ попередн╕й вигляд, бо людина могла обрати те, на чому н╕чого не видно. }
procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
{ 1 лишити, 2 повернути, -1 ще н╕чого; п╕сля в╕дпов╕д╕ в╕кно закрито. }
function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;
{ Закрива╓ в╕кно, якщо воно ╓ (час вийшов). }
procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
{ Нове лог╕чне полотно: в╕кна лишаються на м╕сц╕, але вм╕щаються в нього; розгорнут╕ розтягуються. }
procedure WmResize(var Wm: TWm; AWidth, AHeight: LongInt);
{ Якщо в "Уваз╕" щось обрано, закрива╓ його й поверта╓ д╕ю (1..3); ╕накше -1. }
function WmAttentionTake(var Wm: TWm; var Damage: TRegion): LongInt;
{ Клав╕ша активному д╕алогу; True, якщо в╕н ╖╖ обробив (його в╕кно додано в Damage). }
function WmDialogKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Кл╕к у вм╕ст д╕алогу; True, якщо потрапив в елемент (Damage оновлено). }
function WmDialogClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ П╕сля зм╕ни розкладки: стр╕чка меню з ╕ндикатором перемальову╓ться. }
procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
{ П╕дставля╓ меню програми (п╕сля повного опису); якщо вона активна, стр╕чка перемика╓ться. }
procedure WmAppReplaceMenu(var Wm: TWm; App: LongInt; const M: TAppMenu; var Damage: TRegion);
{ Три в╕кна еталонно╖ сцени M0. }
procedure WmDemoScene(var Wm: TWm);

function WinExtent(const Win: TWindow): TRect;   { описаний прямокутник разом ╕з т╕нню }
{ Точний сл╕д в╕кна: т╕ло й L-под╕бна т╕нь (три прямокутники без перетину). }
procedure WinFootprint(const Win: TWindow; out Parts: TRegion);
function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;

{ Малювання. Damage це область, яку треба перемалювати. }
procedure WmPaint(const Wm: TWm; var F: TFrame; const Damage: TRegion);
procedure WmPaintAll(const Wm: TWm; var F: TFrame);
{ "Вишня на торт╕": лише спостер╕га╓ за под╕╓ю (клацання по вишн╕, наб╕р абетки). }
procedure WmEggWatch(var Wm: TWm; const E: TEvent; NowMs: Int64; var Damage: TRegion);
{ Наступний кадр сюрпризу, якщо в╕н гра╓. }
procedure WmEggTick(var Wm: TWm; var Damage: TRegion);
{ Повне малювання без в╕дс╕кання: еталон для перев╕рок. }
procedure WmPaintReference(const Wm: TWm; var F: TFrame);

{ Под╕╖ вказ╕вника в координатах кадру. Пошкоджена область дода╓ться в Damage. }
procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerUp(var Wm: TWm);
{ ╤конки програм на стол╕ (ADR 0024): кл╕тинка ╕конки з п╕дписом у кадр╕ зараз. }
procedure WmIconsHome(var Wm: TWm);
procedure WmIconsRestore(var Wm: TWm);
procedure WmIconsStore(var Wm: TWm);
function WmIconRect(const Wm: TWm; I: LongInt): TRect;
{ Яка ╕конка п╕д точкою (X, Y); -1, якщо там н╕чого або зверху в╕кно, стр╕чка чи док. }
function WmIconAt(const Wm: TWm; X, Y: LongInt): LongInt;
{ Картки встановлених пакет╕в ╕з /bazar; лише читання. }
procedure WmDeskPackagesLoad(var Wm: TWm; Fs: TFs; const Root: string);
function WmDeskPackageRect(const Wm: TWm; I: LongInt): TRect;
function WmDeskPackageAt(const Wm: TWm; X, Y: LongInt): LongInt;
procedure WmDeskPackageSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmDeskPackageOpen(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmDeskPackageTake(var Wm: TWm; var Damage: TRegion);
procedure WmIconSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmIconDrop(var Wm: TWm; var Damage: TRegion);
{ Безк╕нечний ст╕л (ADR 0020): зсува╓ вс╕ в╕кна на (DX, DY), тобто в╕кно огляду на (-DX, -DY).
  Розгорнут╕ в╕кна лишаються на м╕сц╕ (вони завжди заповнюють екран). }
procedure WmPan(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
{ Поверта╓ ст╕л на початкове м╕сце. }
procedure WmPanHome(var Wm: TWm; var Damage: TRegion);
{ Зоря (ADR 0030): в╕дкрити в X, Y, рух п╕дсв╕чу╓ пром╕нь, в╕дпускання викону╓ виб╕р. }
procedure WmStarOpen(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmStarMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmStarRelease(var Wm: TWm; var Damage: TRegion);
{ Якщо в╕кно Idx не лежить повн╕стю на екран╕, переносить ст╕л так, щоб воно опинилось посередин╕. }
procedure WmReveal(var Wm: TWm; Idx: LongInt; var Damage: TRegion);

{ Клав╕атурн╕ д╕╖ (стандартн╕ команди, M2). Н╕чого не роблять, якщо в╕кон нема╓. }
{ Поставити вето на закриття в╕кна. nil - зняти. }
procedure WmSetCloseGuard(Guard: TCloseGuard);

procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
{ В╕кно програми App (останн╓ зверху): його номер або -1. }
function WmFindApp(const Wm: TWm; App: LongInt): LongInt;
{ Команда програми App для сполучення Key+Mods (без CmdAppBase), якщо сполучення з затверджено╖
  таблиц╕ ╕ воно сто╖ть п╕дказкою доступного пункту ╖╖ меню; -2, якщо такий пункт ╓, але вимкнений
  (сполучення належить систем╕: програм╕ воно не в╕дда╓ться); ╕накше -1. }
function WmAppKeyCommand(const Wm: TWm; App, Key, Mods: LongInt): LongInt;
{ Прибира╓ в╕кно програми App, якщо воно ╓. }
procedure WmCloseApp(var Wm: TWm; App: LongInt; var Damage: TRegion);
{ Виносить в╕кно програми App наперед; False, якщо його нема╓. }
function WmRaiseApp(var Wm: TWm; App: LongInt; var Damage: TRegion): Boolean;
{ П╕д╕йма╓ в╕кно за стаб╕льним Id; в╕дновлю╓ його з╕ згортання, False якщо не знайдено. }
function WmRaiseWindow(var Wm: TWm; WindowId: LongInt; var Damage: TRegion): Boolean;
procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);
{ Дода╓ пункт до меню Menu (0..MenuTitles-1); False, якщо нема╓ м╕сця. }
function WmMenuAddItem(var Wm: TWm; Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
{ Меню програм (глобальне меню). Програма App зада╓ назву й заголовки/пункти свого меню;
  стр╕чка показу╓ меню програми активного в╕кна, а коли в╕кон нема╓, програми 0.
  WmMenuSync перемика╓ поточне меню, якщо активна програма зм╕нилась (в╕дкритий список
  при цьому закрива╓ться) ╕ поверта╓ True, якщо перемкнуло. WmMenuReload коп╕ю╓
  меню активно╖ програми примусово (п╕сля побудови сцени). }
function WmAppSetName(var Wm: TWm; App: LongInt; const Name: string): Boolean;
function WmAppSetMenuName(var Wm: TWm; App, Menu: LongInt; const Name: string): Boolean;
function WmAppAddItem(var Wm: TWm; App, Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
function ActiveApp(const Wm: TWm): LongInt;
function WmMenuSync(var Wm: TWm; var Damage: TRegion): Boolean;
{ Ставить команду програми в чергу (False, якщо черга повна) ╕ бере найстар╕шу. }
function WmPostAppCmd(var Wm: TWm; App, Cmd: LongInt): Boolean;
function WmTakeAppCmd(var Wm: TWm; out App, Cmd: LongInt): Boolean;
procedure WmMenuReload(var Wm: TWm);
{ Положення заголовка меню в стр╕чц╕ (л╕вий п╕ксель тексту). }
function MenuTitleX(const Wm: TWm; Menu: LongInt): LongInt;
{ Ск╕льки заголовк╕в у стр╕чц╕ (риски, поки меню без тексту). }
function MenuTitleCount(const Wm: TWm): LongInt;
{ Прямокутник в╕дкритого списку разом ╕з т╕нню; порожн╕й, якщо список закрито. }
function DropRect(const Wm: TWm): TRect;
{ Меню: F10 в╕дкрива╓/закрива╓, стр╕лки переходять м╕ж заголовками. }
procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);
{ Випадаючий список (M3). v в╕дкрива╓ й ╕де вниз, ^ угору (пропуска╓ розд╕лювач╕ й
  вимкнен╕), Enter викону╓, Esc спершу закрива╓ список, пот╕м меню. Action = -1,
  якщо д╕╖ нема╓. }
procedure WmMenuItemMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
procedure WmMenuEnter(var Wm: TWm; out Action: LongInt; var Damage: TRegion);
procedure WmMenuEsc(var Wm: TWm; var Damage: TRegion);
{ Миша: True, якщо кл╕к забрано меню (тод╕ в╕кна його не бачать). }
function WmMenuPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; out Action: LongInt): Boolean;
procedure WmMenuHover(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
{ В╕дпускання кнопки: якщо меню в╕дкрито цим же натисканням (потяг-╕-в╕дпусти), пункт п╕д
  вказ╕вником викону╓ться; в╕дпускання на заголовку лиша╓ список в╕дкритим, поза меню закрива╓.
  True, якщо под╕ю забрало меню. }
function WmMenuPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; out Action: LongInt): Boolean;
{ Ставить або зн╕ма╓ галочку б╕ля пункту меню програми (╕ в поточному меню, якщо воно ╖╖). }
procedure WmAppCheckItem(var Wm: TWm; App, Menu, Item: LongInt; Checked: Boolean);

{ Згортання й док (M3, #948). Згорнут╕ в╕кна лежать унизу порядку, активне це
  найвище незгорнуте; ActiveTop = -1, якщо видимих в╕кон нема╓. }
function ActiveTop(const Wm: TWm): LongInt;
{ В╕кно, що бере клав╕ш╕ й чи╓ меню в стр╕чц╕: найвище незгорнуте без NoKey. Зб╕га╓ться з
  ActiveTop, поки жодне в╕кно не позначене NoKey; -1, якщо такого нема. ╤дея з Lisa:
  "зверху" ╕ "отриму╓ клав╕ш╕" це р╕зн╕ реч╕. }
function KeyTop(const Wm: TWm): LongInt;
{ Познача╓ в╕кно за Id як "без клав╕ш" чи поверта╓ йому клав╕ш╕; перемальову╓ заголовки,
  що зм╕нили вигляд, ╕ синхрон╕зу╓ меню. }
procedure WmSetNoKey(var Wm: TWm; Id: LongInt; Value: Boolean; var Damage: TRegion);
function DockRect(const Wm: TWm): TRect;
procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);
{ Застосову╓ виб╕р людини (vy_dock): закр╕плю╓ чи в╕дпуска╓ док. }
procedure WmDockApply(var Wm: TWm; var Damage: TRegion);
procedure WmDockSettingsOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDockSettingsTake(var Wm: TWm; var Damage: TRegion);

{ Курсор малю╓ться лише при поданн╕ на екран, у коп╕ю кадру. }
procedure DrawCursor(var F: TFrame; X, Y: LongInt);

implementation

uses
  vy_app;   { вза╓мне використання лише в реал╕зац╕╖: оголошення д╕й Командера }

{ Зм╕нна юн╕та, а не поле TWm: WmInit ╕н╕ц╕ал╕зу╓ поля поштучно
  й не робить FillChar, тож поле-покажчик у св╕жому TWm було б
  см╕ттям - ╕ перший же хрестик стрибнув би на випадкову адресу. }
var CloseGuard: TCloseGuard = nil;

{ Оголошено наперед: вжива╓ться у трьох м╕сцях вище за т╕ло. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean; forward;



const
  { Вишенька з хвостиком ╕ листочком, що звиса╓ вниз. }
  CherryRows: array[0..8] of string = (
    '.....##....',
    '....#.###..',
    '...#..#####',
    '..#####.###',
    '.#######..#',
    '##.######..',
    '#########..',
    '.#######...',
    '..#####....');

  CursorRows: array[0..7] of string = (
    '#',
    '##',
    '#.#',
    '#..#',
    '#...#',
    '#....#',
    '#.....#',
    '#######');

procedure WmInit(var Wm: TWm; AWidth, AHeight: LongInt);
var
  I: LongInt;
begin
  Wm.ScreenW := AWidth;
  Wm.ScreenH := AHeight;
  Wm.DisplayScale := 0;
  Wm.Count := 0;
  Wm.ViewX := 0;
  Wm.ViewY := 0;
  Wm.Panning := False;
  Wm.Dragging := False;
  Wm.Resizing := False;
  Wm.DragDX := 0;
  Wm.DragDY := 0;
  Wm.MenuSel := -1;
  Wm.DockOpen := False;
  Wm.DockPinned := False;
  Wm.DockHover := False;
  Wm.DockId := 0;
  Wm.DockDirty := False;
  Wm.NextId := 1;
  Wm.AttId := 0;
  Wm.ScrId := 0;
  Wm.ConfId := 0;
  Wm.SetId := 0;
  Wm.KeyId := 0;
  Wm.NetId := 0;
  Wm.ClockId := 0;
  Wm.BgMode := 0;
  Wm.BgNegative := False;
  Wm.DeskId := 0;
  Wm.DeskApply := False;
  Wm.StarOpen := False;
  Wm.StarCmd := -1;
  Wm.StarLevel := 0;
  Wm.CamX := 0;
  Wm.CamY := 0;
  Wm.Zoom := ZoomHome;
  Wm.SeedId := 0;
  Wm.SeedDirty := False;
  Wm.SeedNearN := 0;
  Wm.FrmId := 0;
  Wm.DashId := 0;
  Wm.SvcId := 0;
  {$IFDEF WSM_KERNEL}
  { У ядр╕ сокета служб нема╓: поле лиша╓ться порожн╕м, ╕ це видно. }
  Wm.SvcSocket := '';
  {$ELSE}
  Wm.SvcSocket := ShSocketPath;
  {$ENDIF}
  Wm.SysId := 0;
  Wm.AboutId := 0;
  Wm.DedicationId := 0;
  Wm.WishId := 0;
  Wm.WishNext := 0;
  Wm.StarEyeOn := 0;
  Wm.SysRoot := '';
  Wm.StartUs := FtNowUs;
  Wm.IconsShown := False;
  Wm.IconSel := -1;
  Wm.IconDrag := False;
  Wm.IconMoved := False;
  Wm.IconsDirty := False;
  Wm.DeskPackageSel := -1;
  Wm.DeskPackageOpenIndex := -1;
  Wm.DeskPackages.Count := 0;
  Wm.DeskPackages.Rejected := 0;
  Wm.DeskPackages.Truncated := False;
  SetLength(Wm.DeskPackages.Items, 0);
  WmIconsHome(Wm);
  Wm.ClockApply := False;
  Wm.AccessId := 0;
  Wm.AccessApply := False;
  Wm.AccessSel := 0;
  Wm.ClockText := '';
  EggInit(Wm.Egg);
  Wm.EggGarden := False;
  Wm.MouseId := 0;
  Wm.MouseApply := False;
  Wm.KeyApply := False;
  Wm.ScreenApply := False;
  Wm.TaskId := 0;
  Wm.TaskCount := 0;
  Wm.FmId := 0;
  Wm.FmTarget := nil;
  Wm.FmMode := 0;
  Wm.QuitRequested := False;
  Wm.MenuOpen := False;
  Wm.MenuPress := False;
  Wm.MenuItem := -1;
  Wm.MenuApp := 0;
  Wm.AppCmdN := 0;
  for I := 0 to MenuTitles - 1 do
  begin
    Wm.MenuName[I] := '';
    Wm.MenuCount[I] := 0;
  end;
  FillChar(Wm.Apps, SizeOf(Wm.Apps), 0);
end;

function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string = ''; AppId: LongInt = 0): Boolean;
begin
  if Wm.Count >= WinMax then
    Exit(False);
  Wm.Win[Wm.Count].X := X;
  Wm.Win[Wm.Count].Y := Y;
  Wm.Win[Wm.Count].W := W;
  Wm.Win[Wm.Count].H := H;
  Wm.Win[Wm.Count].Kind := Kind;
  Wm.Win[Wm.Count].Maxed := False;
  Wm.Win[Wm.Count].Title := Utf8SafeTruncate(Title, 127);
  Wm.Win[Wm.Count].Minimized := False;
  Wm.Win[Wm.Count].Id := Wm.NextId;
  if (AppId < 0) or (AppId >= AppMax) then
    AppId := 0;
  Wm.Win[Wm.Count].AppId := AppId;
  Wm.Win[Wm.Count].Grid := nil;
  Wm.Win[Wm.Count].Dlg := nil;
  Wm.Win[Wm.Count].Fm := nil;
  Wm.Win[Wm.Count].NoKey := False;
  Inc(Wm.NextId);
  Inc(Wm.Count);
  Result := True;
end;

function WmAddSurface(var Wm: TWm; X, Y: LongInt; Grid: PCellGrid; const Title: string; AppId: LongInt): Boolean;
begin
  Result := WmAdd(Wm, X, Y, GridPixelW(Grid^) + 2, TitleH + GridPixelH(Grid^) + 1, 6, Title, AppId);
  if Result then
    Wm.Win[Wm.Count - 1].Grid := Grid;
end;

procedure WmDemoScene(var Wm: TWm);
begin
  WmAdd(Wm, 8, 16, 52, 36, 0);
  WmAdd(Wm, 40, 28, 56, 40, 1);
  WmAdd(Wm, 22, 44, 44, 30, 2);
end;

function WinExtent(const Win: TWindow): TRect;
begin
  if Win.Maxed then
    Result := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H)
  else
    Result := MakeRect(Win.X, Win.Y, Win.X + Win.W + ShadowPx, Win.Y + Win.H + ShadowPx);
end;

procedure WinFootprint(const Win: TWindow; out Parts: TRegion);
begin
  if Win.Maxed then
  begin
    SetLength(Parts, 1);
    Parts[0] := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H);
    Exit;
  end;
  SetLength(Parts, 3);
  Parts[0] := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H);
  Parts[1] := MakeRect(Win.X + Win.W, Win.Y + ShadowPx, Win.X + Win.W + ShadowPx, Win.Y + Win.H + ShadowPx);
  Parts[2] := MakeRect(Win.X + ShadowPx, Win.Y + Win.H, Win.X + Win.W, Win.Y + Win.H + ShadowPx);
end;

function WinRect(const Win: TWindow): TRect;
begin
  Result := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H);
end;

function WinTitleRect(const Win: TWindow): TRect;
begin
  Result := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + TitleH);
end;

function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (not Wm.Win[I].Minimized) and RectContains(WinRect(Wm.Win[I]), X, Y) then
      Exit(I);
  Result := -1;
end;

function ActiveTop(const Wm: TWm): LongInt;
begin
  if (Wm.Count > 0) and (not Wm.Win[Wm.Count - 1].Minimized) then
    Result := Wm.Count - 1
  else
    Result := -1;
end;

function KeyTop(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (not Wm.Win[I].Minimized) and (not Wm.Win[I].NoKey) then
      Exit(I);
  Result := -1;
end;

procedure WmSetNoKey(var Wm: TWm; Id: LongInt; Value: Boolean; var Damage: TRegion);
var
  I, Before, After: LongInt;
begin
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then
    begin
      if Wm.Win[I].NoKey = Value then
        Exit;
      Before := KeyTop(Wm);
      Wm.Win[I].NoKey := Value;
      After := KeyTop(Wm);
      if Before <> After then
      begin
        if Before >= 0 then
          RgnAddRect(Damage, WinTitleRect(Wm.Win[Before]));
        if After >= 0 then
          RgnAddRect(Damage, WinTitleRect(Wm.Win[After]));
        WmMenuSync(Wm, Damage);
      end;
      Exit;
    end;
end;

function DockRect(const Wm: TWm): TRect;
begin
  Result := MakeRect(0, Wm.ScreenH - DockH, Wm.ScreenW, Wm.ScreenH);
end;

{ Чи стоять годинник ╕ розкладка в доку: лише в закр╕пленому, щоб не стрибали з╕ спливним. }
function DockHasInfo(const Wm: TWm): Boolean;
begin
  Result := Wm.DockPinned and (DockInfo = dockInfoDock);
end;

{ М╕сця годинника й розкладки в доку. Порожн╕й рядок займа╓ нуль ширини. }
procedure DockInfoLayout(const Wm: TWm; out LayoutX, LayoutW, ClockX, ClockW: LongInt);
begin
  ClockW := 0;
  if Wm.ClockText <> '' then
    ClockW := TextWidth(string(Wm.ClockText));
  ClockX := Wm.ScreenW - 5 - ClockW;
  LayoutW := 0;
  if DockLayoutShow then
    LayoutW := TextWidth(LayoutName(LayoutCur));
  LayoutX := ClockX - LayoutW;
  if ClockW > 0 then
    Dec(LayoutX, 8);
end;

{ Правий край, до якого доходять плитки в╕кон. }
function DockTilesRight(const Wm: TWm): LongInt;
var
  LX, LW, CX, CW: LongInt;
begin
  Result := Wm.ScreenW - 2;
  if not DockHasInfo(Wm) then
    Exit;
  DockInfoLayout(Wm, LX, LW, CX, CW);
  if LX - 6 < Result then
    Result := LX - 6;
end;

{ В╕кно, чия плитка в доку ма╓ номер Slot (за зростанням Id). }
function DockWindowAt(const Wm: TWm; Slot: LongInt): LongInt;
var
  I, J, Rank: LongInt;
begin
  for I := 0 to Wm.Count - 1 do
  begin
    Rank := 0;
    for J := 0 to Wm.Count - 1 do
      if Wm.Win[J].Id < Wm.Win[I].Id then
        Inc(Rank);
    if Rank = Slot then
      Exit(I);
  end;
  Result := -1;
end;

{ ---- малювання ---- }

{ Вишенька. У кадр╕ з╕ Scale = 1 це п╕ксельний малюнок; у великому кадр╕ вона малю╓ться
  по-справжньому у ф╕зичних п╕кселях: круглий пл╕д ╕з в╕дблиском, вигнутий хвостик ╕
  листочок ╕з прожилкою, що звиса╓ вниз. Усе в лог╕чних одиницях, початок у (X, Y). }
procedure DrawCherry(var F: TFrame; X, Y: LongInt);
const
  Steps = 24;
var
  StemX, StemY, LeafX, LeafY: array[0..Steps] of Double;
  PX, PY, I: LongInt;
  LX, LY, T, U, D, W, BestD, BestT: Double;
  Ink: Boolean;

  function Bez(A, B, C, Tt: Double): Double;
  begin
    Result := (1 - Tt) * (1 - Tt) * A + 2 * (1 - Tt) * Tt * B + Tt * Tt * C;
  end;

  { найближча точка криво╖: в╕дстань ╕ параметр }
  procedure Nearest(const CX, CY: array of Double; PXf, PYf: Double);
  var
    K: LongInt;
    DX, DY, Dd: Double;
  begin
    BestD := 1E9;
    BestT := 0;
    for K := 0 to Steps do
    begin
      DX := CX[K] - PXf;
      DY := CY[K] - PYf;
      Dd := Sqrt(DX * DX + DY * DY);
      if Dd < BestD then
      begin
        BestD := Dd;
        BestT := K / Steps;
      end;
    end;
  end;

begin
  if F.Scale <= 1 then
  begin
    DrawSprite(F, X, Y, CherryRows);
    Exit;
  end;
  for I := 0 to Steps do
  begin
    T := I / Steps;
    StemX[I] := Bez(4.1, 4.2, 5.6, T);
    StemY[I] := Bez(3.4, 1.9, 1.2, T);
    LeafX[I] := Bez(5.6, 9.2, 9.7, T);
    LeafY[I] := Bez(1.2, 0.9, 4.7, T);
  end;
  for PY := 0 to 9 * F.Scale - 1 do
    for PX := 0 to 11 * F.Scale - 1 do
    begin
      LX := (PX + 0.5) / F.Scale;
      LY := (PY + 0.5) / F.Scale;
      Ink := False;
      { пл╕д }
      D := Sqrt((LX - 4.0) * (LX - 4.0) + (LY - 6.0) * (LY - 6.0));
      if D <= 3.0 then
        Ink := True;
      { в╕дблиск }
      if Ink and (Sqrt((LX - 2.9) * (LX - 2.9) + (LY - 5.1) * (LY - 5.1)) <= 0.65) then
        Ink := False;
      { хвостик }
      if not Ink then
      begin
        Nearest(StemX, StemY, LX, LY);
        if BestD <= 0.3 then
          Ink := True;
      end;
      { листочок: ширина росте до середини й спада╓ до в╕стря }
      if not Ink then
      begin
        Nearest(LeafX, LeafY, LX, LY);
        U := BestT;
        W := 1.4 * Sin(Pi * U) * (1 - 0.3 * U);
        if BestD <= W then
        begin
          Ink := True;
          { прожилка }
          if (BestD <= 0.14) and (U > 0.12) and (U < 0.8) then
            Ink := False;
        end;
      end;
      if Ink then
        FrameSetPhys(F, X * F.Scale + PX, Y * F.Scale + PY, True);
    end;
end;

procedure DrawButtons(var F: TFrame; Right, Top: LongInt);
var
  Close, Maxi, Mini, I: LongInt;
begin
  Close := Right - 8;
  Maxi := Right - 16;
  Mini := Right - 24;
  FrameRect(F, Mini, Top, Mini + 7, Top + 7, True);
  HLine(F, Mini + 2, Mini + 5, Top + 4, True);
  FrameRect(F, Maxi, Top, Maxi + 7, Top + 7, True);
  FrameRect(F, Maxi + 2, Top + 2, Maxi + 5, Top + 5, True);
  FrameRect(F, Close, Top, Close + 7, Top + 7, True);
  LineF(F, Close + 1, Top + 1, Close + 5, Top + 5, True);
  LineF(F, Close + 5, Top + 1, Close + 1, Top + 5, True);
end;

{ Рядки тексту у в╕кн╕: лише т╕, що вм╕щаються по висот╕, довг╕ обр╕заються крапками. }
procedure DrawLines(var F: TFrame; const Win: TWindow; Base: LongInt; const Lines: array of string);
var
  I, Y: LongInt;
begin
  for I := 0 to High(Lines) do
  begin
    Y := Base + 5 + I * 12;
    if Y + 7 > Win.Y + Win.H - 2 then
      Break;
    DrawText(F, Win.X + 6, Y, FitText(Lines[I], Win.W - 12), True);
  end;
end;

const
  AboutW = 232;
  AboutH = 122;
  AboutVersion = '0.1.0'; { верс╕я пакета wsm/packages/vyshnia.scm }
  AboutFrames = 8;
  AboutBob: array[0..AboutFrames - 1] of LongInt = (0, 0, 1, 2, 2, 1, 0, 0);

procedure DrawCake(var F: TFrame; X, Y, Frame: LongInt);
var
  CX, CY, DX, DY, Bob, I: LongInt;
begin
  Bob := AboutBob[Frame mod AboutFrames];
  CX := X + 30;
  HLine(F, X + 2, X + 59, Y + 50, True);
  HLine(F, X + 6, X + 55, Y + 51, True);
  FillRect(F, X + 6, Y + 34, X + 55, Y + 49, PatWhite);
  FrameRect(F, X + 6, Y + 34, X + 55, Y + 49, True);
  FillRect(F, X + 7, Y + 35, X + 54, Y + 38, PatGray50);
  FillRect(F, X + 15, Y + 22, X + 46, Y + 34, PatWhite);
  FrameRect(F, X + 15, Y + 22, X + 46, Y + 34, True);
  FillRect(F, X + 16, Y + 23, X + 45, Y + 26, PatGray50);
  CY := Y + 17 - Bob;
  for DY := -4 to 4 do
    for DX := -4 to 4 do
      if DX * DX + DY * DY <= 17 then
        FrameSet(F, CX + DX, CY + DY, True);
  FrameSet(F, CX - 2, CY - 2, False);
  FrameSet(F, CX - 1, CY - 2, False);
  for I := 1 to 5 do
    FrameSet(F, CX + (I div 2), CY - 4 - I, True);
  HLine(F, CX + 3, CX + 5, Y + 8 - Bob, True);
  FrameSet(F, CX + 4, Y + 7 - Bob, True);
  if (Frame mod AboutFrames = 3) or (Frame mod AboutFrames = 4) then
  begin
    FrameSet(F, X + 12, Y + 29, True);
    FrameSet(F, X + 11, Y + 29, True);
    FrameSet(F, X + 13, Y + 29, True);
    FrameSet(F, X + 12, Y + 28, True);
    FrameSet(F, X + 12, Y + 30, True);
  end;
end;

procedure DrawAbout(var F: TFrame; const Win: TWindow; Base: LongInt);
begin
  DrawCake(F, Win.X + 6, Base + 6, Win.AnimFrame);
  DrawText(F, Win.X + 80, Base + 8, #$F7#$C9#$DB#$CE#$D1' ' + Win.AboutInfo.Version, True);
  DrawText(F, Win.X + 80, Base + 22, #$F0#$CF#$CC#$CF#$D4#$CE#$CF' ' + Win.AboutInfo.Canvas, True);
  DrawText(F, Win.X + 80, Base + 36, #$ED#$C1#$D3#$DB#$D4#$C1#$C2' ' + Win.AboutInfo.Scale, True);
  DrawText(F, Win.X + 80, Base + 50, Win.AboutInfo.KeyboardMode, True);
  DrawText(F, Win.X + 80, Base + 64, #$F2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' ' + Win.AboutInfo.Keyboard, True);
  DrawText(F, Win.X + 80, Base + 78, #$F0#$D2#$C1#$C3#$C0#$A4' ' + Win.AboutInfo.Uptime, True);
end;

procedure DrawContent(var F: TFrame; const Win: TWindow; Base: LongInt);
begin
  case Win.Kind of
    1: FillRect(F, Win.X + 2, Base + 2, Win.X + Win.W - 2, Win.Y + Win.H - 2, PatGray25);
    2:
      begin
        HLine(F, Win.X + 4, Win.X + 38, Base + 4, True);
        HLine(F, Win.X + 4, Win.X + 30, Base + 8, True);
        HLine(F, Win.X + 4, Win.X + 34, Base + 12, True);
      end;
    3: DrawLines(F, Win, Base, [#$F7#$C9#$DB#$CE#$D1'', 'WSM Desktop', #$FB#$D2#$C9#$C6#$D4' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1'', #$F0#$C1#$CD''''#$D1#$D4#$A6' '#$F7#$C1#$D3#$C9#$CC#$D1'', #$FE#$C5#$C2#$C1#$CE#$C9#$CB#$C1'']);
    4: DrawLines(F, Win, Base, [#$F0#$D2#$C9#$D7#$A6#$D4', '#$D3#$D7#$A6#$D4#$C5'!', #$B7#$D6#$C1#$CB', '#$AD#$C1#$CE#$CF#$CB', '#$A4#$CE#$CF#$D4',', #$DD#$D5#$CB#$C1', '#$C0#$DB#$CB#$C1', '#$D1#$C2#$CC#$D5#$CB#$CF'.']);
    5: DrawLines(F, Win, Base, ['1  k alt+tab', '2  k super+up', '3  m 120 40', '4  d', '5  u', '6  k super']);
    6: if Win.Grid <> nil then
         DrawGrid(F, Win.X + 1, Base, Win.Grid^);
    7: if Win.Dlg <> nil then
         DlgPaint(F, Win.X + 1, Base, Win.Dlg^, True);
    8: if Win.Fm <> nil then
         DrawCommander(F, Win.X + 1, Base, Win.W - 2, Win.Y + Win.H - Base - 1, Win.Fm);
    9: DrawAbout(F, Win, Base);
  end;
end;

{ Розм╕р м╕ня╓ться у в╕кон без власно╖ геометр╕╖ вм╕сту (д╕алог ╕ с╕тка кл╕тинок мають свою). }
function CanResize(const Win: TWindow): Boolean;
begin
  Result := (not Win.Maxed) and (Win.Kind <> 6) and (Win.Kind <> 7) and (Win.Kind <> 9);
end;

procedure DrawWindow(var F: TFrame; const Win: TWindow; Active: Boolean);
var
  X, Y, W, H, Base: LongInt;
  T: string;
begin
  X := Win.X; Y := Win.Y; W := Win.W; H := Win.H;
  if Win.Maxed then
    Base := Y
  else
    Base := Y + TitleH;
  if Win.Maxed then
  begin
    FillRect(F, X, Y, X + W, Y + H, PatWhite);
    DrawContent(F, Win, Base);
    Exit;
  end;
  FillRect(F, X + 2, Y + 2, X + W + 2, Y + H + 2, PatBlack);   { т╕нь }
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  HLine(F, X, X + W, Y + 9, True);
  if Active then
    FillRect(F, X + 1, Y + 1, X + W - 1, Y + 9, PatStripes);
  if Win.Title <> '' then
  begin
    T := FitText(Win.Title, W - 4 - 28 - 4);
    FillRect(F, X + 4, Y + 1, X + 4 + TextWidth(T) + 4, Y + 9, PatWhite);   { п╕дкладка назви }
    DrawText(F, X + 6, Y + 1, T, True);
  end
  else
  begin
    FillRect(F, X + 4, Y + 1, X + 24, Y + 9, PatWhite);        { м╕сце п╕д назву }
    HLine(F, X + 6, X + 20, Y + 4, True);
  end;
  FillRect(F, X + W - 27, Y + 1, X + W - 1, Y + 9, PatWhite);  { п╕дкладка кнопок }
  DrawButtons(F, X + W - 3, Y + 1);
  DrawContent(F, Win, Base);
  if CanResize(Win) then
  begin
    FillRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 1, Y + H - 1, PatWhite);
    FrameRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 1, Y + H - 1, True);
    FrameRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 4, Y + H - 4, True);
  end;
end;

function WmAddDialog(var Wm: TWm; X, Y, W, H: LongInt; Dlg: PDialog; const Title: string; AppId: LongInt): Boolean;
begin
  Result := WmAdd(Wm, X, Y, W + 2, TitleH + H + 1, 7, Title, AppId);
  if Result then
    Wm.Win[Wm.Count - 1].Dlg := Dlg;
end;

procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion); forward;
procedure RemoveWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion); forward;
procedure RestoreWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion); forward;
function MenuBarRect(const Wm: TWm): TRect; forward;

function WinIndexById(const Wm: TWm; Id: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if Id = 0 then
    Exit;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then
      Exit(I);
end;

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
    if T = '' then T := '('#$C2#$C5#$DA' '#$CE#$C1#$DA#$D7#$C9')';
    if Wm.Win[I].Minimized then T := T + ' ('#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5')';
    DlgListAdd(Wm.TaskDlg, 0, Copy(T, 1, 47));
    Wm.TaskIds[Wm.TaskCount] := Wm.Win[I].Id;
    Inc(Wm.TaskCount);
  end;
  { Порожн╕й список не пояснював н╕чого: людина бачила порожню
    рамку й не знала, чи це зб╕й, чи справд╕ нема╓ в╕кон. Заглушка
    не ста╓ справжн╕м в╕кном: TaskCount лиша╓ться 0, тож "Закрити
    в╕кно" на н╕й н╕чого не робить. }
  if Wm.TaskCount = 0 then
    DlgListAdd(Wm.TaskDlg, 0, '('#$CE#$C5#$CD#$C1#$A4' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$C8' '#$D7#$A6#$CB#$CF#$CE')');

  with Wm.TaskDlg.Ctl[0] do
  begin
    if Sel >= ItemCount then Sel := ItemCount - 1;
    if Sel < 0 then Sel := 0;
    if Top > Sel then Top := Sel;
  end;
end;

function AttIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  Result := -1;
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
  DlgLabel(Wm.AttDlg, 8, 6, #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$F7#$C9#$DB#$CE#$D1'');
  DlgButton(Wm.AttDlg, 8, 20, 124, #$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', 1, False);
  DlgButton(Wm.AttDlg, 8, 36, 124, #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8'...', 4, False);
  DlgButton(Wm.AttDlg, 8, 52, 124, #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'...', 5, False);
  DlgButton(Wm.AttDlg, 8, 68, 124, #$F7#$C9#$CA#$D4#$C9' '#$DA' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', 2, False);
  Cancel := DlgButton(Wm.AttDlg, 8, 84, 124, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 3, True);
  Wm.AttDlg.Focus := Cancel;      { безпечна д╕я за замовчуванням }
  if WmAddDialog(Wm, (Wm.ScreenW - 142) div 2, (Wm.ScreenH - 116) div 2, 140, 104,
                 @Wm.AttDlg, #$F5#$D7#$C1#$C7#$C1'', 0) then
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
  Result := -1;
  I := AttIndex(Wm);
  if I < 0 then
  begin
    Wm.AttId := 0;
    Exit;
  end;
  Result := DlgTakeResult(Wm.AttDlg);
  if Result >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.AttId := 0;
  end;
end;

procedure OpenDlgWindow(var Wm: TWm; W, H: LongInt; Dlg: PDialog; const Title: string;
  var Id: LongInt; var Damage: TRegion);
begin
  if WmAddDialog(Wm, (Wm.ScreenW - W - 2) div 2, (Wm.ScreenH - H - 12) div 2, W, H, Dlg, Title, 0) then
  begin
    Id := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

{ П╕дн╕ма╓ в╕кно, якщо воно вже в╕дкрите; True, якщо п╕днято (нове в╕дкривати не треба). }
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Id);
  Result := I >= 0;
  if not Result then
    Exit;
  if Wm.Win[I].Minimized then
    RestoreWindow(Wm, I, Damage)
  else
    Raise_(Wm, I, Damage);
end;

procedure WmSettingsOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.SetId, Damage) then
    Exit;
  DlgInit(Wm.SetDlg);
  Wm.SetDlg.CancelCmd := 2;
  DlgLabel(Wm.SetDlg, 8, 6, #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'');
  L := DlgList(Wm.SetDlg, 8, 18, 150, 124);
  DlgListAdd(Wm.SetDlg, L, #$E5#$CB#$D2#$C1#$CE'');
  DlgListAdd(Wm.SetDlg, L, #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'');
  DlgListAdd(Wm.SetDlg, L, #$ED#$C9#$DB#$C1'');
  DlgListAdd(Wm.SetDlg, L, #$ED#$C5#$D2#$C5#$D6#$C1'');
  DlgListAdd(Wm.SetDlg, L, #$E4#$C1#$D4#$C1' '#$CA' '#$DE#$C1#$D3'');
  DlgListAdd(Wm.SetDlg, L, #$F3#$D4#$A6#$CC'');
  DlgListAdd(Wm.SetDlg, L, #$FA#$C5#$D2#$CE#$CF'');
  DlgListAdd(Wm.SetDlg, L, #$EB#$C1#$C4#$D2'');
  DlgListAdd(Wm.SetDlg, L, #$F3#$CC#$D5#$D6#$C2#$C9'');
  DlgListAdd(Wm.SetDlg, L, #$F3#$C9#$D3#$D4#$C5#$CD#$C1'');
  DlgListAdd(Wm.SetDlg, L, #$E4#$CF#$D3#$D4#$D5#$D0' '#$C1#$C7#$C5#$CE#$D4#$A6#$D7'');
  DlgListAdd(Wm.SetDlg, L, #$E4#$CF#$CB'');
  DlgButton(Wm.SetDlg, 8, 148, 72, #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.SetDlg, 86, 148, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 176, @Wm.SetDlg, #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', Wm.SetId, Damage);
end;

procedure WmSettingsTake(var Wm: TWm; var Damage: TRegion);
var
  I, Page: LongInt;
begin
  I := WinIndexById(Wm, Wm.SetId);
  if I < 0 then
  begin
    Wm.SetId := 0;
    Exit;
  end;
  Page := Wm.SetDlg.Ctl[1].Sel;
  case DlgTakeResult(Wm.SetDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SetId := 0;
        case Page of
          0: WmScreenOpen(Wm, Damage);
          1: WmKeyboardOpen(Wm, Damage);
          2: WmMouseOpen(Wm, Damage);
          3: WmNetworkOpen(Wm, Damage);
          4: WmClockOpen(Wm, Damage);
          5: WmDeskOpen(Wm, Damage);
          6: WmSeedOpen(Wm, Damage);
          7: WmFrameOpen(Wm, Damage);
          8: WmServicesOpen(Wm, Damage);
          9: WmSystemOpen(Wm, Damage);
          10: WmAccessOpen(Wm, Damage);
          11: WmDockSettingsOpen(Wm, Damage);
        end;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SetId := 0;
      end;
  end;
end;

procedure WmKeyboardOpen(var Wm: TWm; var Damage: TRegion);
var
  D, R, K: LongInt;
const
  DelayNames: array[0..RepDelayCount - 1] of string = (#$EB#$CF#$D2#$CF#$D4#$CB#$C1'', #$F3#$C5#$D2#$C5#$C4#$CE#$D1'', #$E4#$CF#$D7#$C7#$C1'', #$E4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C1'');
  RateNames: array[0..RepRateCount - 1] of string = (#$F0#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA'', #$F3#$C5#$D2#$C5#$C4#$CE#$A6#$CA'', #$FB#$D7#$C9#$C4#$CB#$C9#$CA'');
begin
  if RaiseIfOpen(Wm, Wm.KeyId, Damage) then
    Exit;
  DlgInit(Wm.KeyDlg);
  Wm.KeyDlg.CancelCmd := 2;
  DlgLabel(Wm.KeyDlg, 8, 6, #$FA#$C1#$D4#$D2#$C9#$CD#$CB#$C1' '#$C4#$CF' '#$D0#$CF#$D7#$D4#$CF#$D2#$D5'');
  D := DlgList(Wm.KeyDlg, 8, 16, 150, 44);
  for K := 0 to RepDelayCount - 1 do
    DlgListAdd(Wm.KeyDlg, D, DelayNames[K]);
  Wm.KeyDlg.Ctl[D].Sel := RepDelaySel;
  DlgLabel(Wm.KeyDlg, 8, 66, #$EE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$D4#$C5#$CD#$D0'');
  R := DlgList(Wm.KeyDlg, 8, 76, 150, 34);
  for K := 0 to RepRateCount - 1 do
    DlgListAdd(Wm.KeyDlg, R, RateNames[K]);
  Wm.KeyDlg.Ctl[R].Sel := RepRateSel;
  DlgLabel(Wm.KeyDlg, 8, 116, #$F3#$D0#$D2#$CF#$C2#$D5#$CA#$D4#$C5' '#$D4#$D5#$D4'');
  DlgField(Wm.KeyDlg, 8, 126, 150, '');
  DlgButton(Wm.KeyDlg, 8, 144, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.KeyDlg, 86, 144, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 166, @Wm.KeyDlg, #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'', Wm.KeyId, Damage);
end;

procedure WmKeyboardTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.KeyId);
  if I < 0 then
  begin
    Wm.KeyId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.KeyDlg) of
    1:
      begin
        Wm.KeyDelaySel := Wm.KeyDlg.Ctl[1].Sel;
        Wm.KeyRateSel := Wm.KeyDlg.Ctl[3].Sel;
        Wm.KeyApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));    { в╕кно лиша╓ться, щоб одразу спробувати }
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.KeyId := 0;
      end;
  end;
end;

function WmZoomEff(const Wm: TWm): LongInt;
begin
  if (Wm.BgMode = bgGalaxy) or (Wm.BgMode = bgOrnament) then
    Result := Wm.Zoom
  else
    Result := 0;
end;

procedure WmGoTo(var Wm: TWm; WX, WY: Int64; Z: LongInt; var Damage: TRegion);
begin
  if Z < 0 then Z := 0;
  if Z > ZoomMax then Z := ZoomMax;
  if WX > ViewMax then WX := ViewMax;
  if WX < -ViewMax then WX := -ViewMax;
  if WY > ViewMax then WY := ViewMax;
  if WY < -ViewMax then WY := -ViewMax;
  Wm.CamX := WX;
  Wm.CamY := WY;
  Wm.Zoom := Z;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmGoToKpc(var Wm: TWm; Right, Up: Double; Z: LongInt; var Damage: TRegion);
begin
  WmGoTo(Wm, Round(Right * PxPerKpc), -Round(Up * PxPerKpc), Z, Damage);
end;

procedure WmZoomBy(var Wm: TWm; Delta: LongInt; var Damage: TRegion);
var
  Z: LongInt;
begin
  if (Wm.BgMode <> bgGalaxy) and (Wm.BgMode <> bgOrnament) then
    Exit;
  Z := Wm.Zoom + Delta;
  if Z < 0 then Z := 0;
  if Z > ZoomMax then Z := ZoomMax;
  if Z = Wm.Zoom then
    Exit;
  Wm.Zoom := Z;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmFrameOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.FrmId, Damage) then
    Exit;
  DlgInit(Wm.FrmDlg);
  Wm.FrmDlg.CancelCmd := 2;
  DlgLabel(Wm.FrmDlg, 8, 6, #$FE#$C1#$D3' '#$CB#$C1#$C4#$D2#$D5' ('#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$CA' '#$D7#$C9#$D7#$C5#$C4#$C5#$CE#$CE#$D1')');
  L := DlgList(Wm.FrmDlg, 8, 16, 190, 64);
  DlgListAdd(Wm.FrmDlg, L, #$F7#$C9#$CD#$A6#$D2#$D1#$CE#$CF' '#$CB#$C1#$C4#$D2#$A6#$D7': ' + OsIntToStr(FtTotal));
  DlgListAdd(Wm.FrmDlg, L, #$EF#$D3#$D4#$C1#$CE#$CE#$A6#$CA': ' + FtMs(FtLast));
  DlgListAdd(Wm.FrmDlg, L, #$F3#$C5#$D2#$C5#$C4#$CE#$A6#$CA': ' + FtMs(FtAvg));
  DlgListAdd(Wm.FrmDlg, L, #$EE#$C1#$CA#$C7#$A6#$D2#$DB#$C9#$CA': ' + FtMs(FtMax));
  DlgListAdd(Wm.FrmDlg, L, #$F0#$CF#$CE#$C1#$C4' ' + FtMs(FtBudgetUs) + ': ' + OsIntToStr(FtOver) + ' '#$DA' ' + OsIntToStr(FtCount));
  DlgListAdd(Wm.FrmDlg, L, #$F7#$A6#$CB#$CE#$CF': '#$CF#$D3#$D4#$C1#$CE#$CE#$A6' ' + OsIntToStr(FtRing) + ' '#$CB#$C1#$C4#$D2#$A6#$D7'');
  DlgButton(Wm.FrmDlg, 8, 86, 60, #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.FrmDlg, 72, 86, 60, #$F3#$CB#$C9#$CE#$D5#$D4#$C9'', 3, False);
  DlgButton(Wm.FrmDlg, 136, 86, 62, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 214, 116, @Wm.FrmDlg, #$EB#$C1#$C4#$D2'', Wm.FrmId, Damage);
end;

procedure WmFrameTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.FrmId);
  if I < 0 then
  begin
    Wm.FrmId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.FrmDlg);
  case R of
    1, 3:
      begin
        if R = 3 then
          FtReset;
        RemoveWindow(Wm, I, Damage);          { перечитати числа }
        Wm.FrmId := 0;
        WmFrameOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.FrmId := 0;
      end;
  end;
end;

function FormatUptime(Sec: Int64): string;
begin
  if Sec < 0 then
    Sec := 0;
  if Sec >= 3600 then
    Result := OsIntToStr(Sec div 3600) + ' '#$C7#$CF#$C4' ' + OsIntToStr((Sec mod 3600) div 60) + ' '#$C8#$D7''
  else if Sec >= 60 then
    Result := OsIntToStr(Sec div 60) + ' '#$C8#$D7' ' + OsIntToStr(Sec mod 60) + ' '#$D3''
  else
    Result := OsIntToStr(Sec) + ' '#$D3'';
end;

{ Щиток: зведений стан системи на одн╕й стор╕нц╕. Лише чита╓ вже наявн╕ дан╕; н╕чого не м╕ня╓. }
{$IFDEF WSM_KERNEL}
{ У ядр╕ нема╓ н╕ мереж╕, н╕ служб: WmDashOpen там н╕чого не показу╓.
  Заглушка чесн╕ша за процедуру, яка тягне vy_net ╕ vy_shepherd
  у зб╕рку ядра. }
procedure WmDashOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmDashOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
  Info: TNetInfo;
  S: string;
begin
  if RaiseIfOpen(Wm, Wm.DashId, Damage) then
    Exit;
  NetRead(Info);
  DlgInit(Wm.DashDlg);
  Wm.DashDlg.CancelCmd := 2;
  DlgLabel(Wm.DashDlg, 8, 6, #$F3#$D4#$C1#$CE' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'');
  L := DlgList(Wm.DashDlg, 8, 16, 250, 4 + 10 * 9);
  DlgListAdd(Wm.DashDlg, L, #$F0#$D2#$C1#$C3#$C0#$A4': ' + FormatUptime((FtNowUs - Wm.StartUs) div 1000000));
  if Wm.ClockText = '' then
    DlgListAdd(Wm.DashDlg, L, #$FE#$C1#$D3': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'')
  else
    DlgListAdd(Wm.DashDlg, L, #$FE#$C1#$D3': ' + string(Wm.ClockText));
  DlgListAdd(Wm.DashDlg, L, #$E5#$CB#$D2#$C1#$CE': ' + OsIntToStr(Wm.ScreenW) + 'x' + OsIntToStr(Wm.ScreenH));
  DlgListAdd(Wm.DashDlg, L, #$F7#$A6#$CB#$CF#$CE' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF': ' + OsIntToStr(Wm.Count));
  DlgListAdd(Wm.DashDlg, L, #$F0#$C1#$CD''''#$D1#$D4#$D8': ' + OsIntToStr(GetFPCHeapStatus.CurrHeapUsed div 1024) + ' '#$CB#$E2'');
  DlgListAdd(Wm.DashDlg, L, #$EB#$C1#$C4#$D2': ' + FtMs(FtAvg) + ', '#$C7#$A6#$D2#$DB#$C9#$CA' ' + FtMs(FtMax));
  if Info.Count = 0 then
    DlgListAdd(Wm.DashDlg, L, #$ED#$C5#$D2#$C5#$D6#$C1': '#$CE#$C5#$CD#$C1#$A4' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7'')
  else
    DlgListAdd(Wm.DashDlg, L, #$ED#$C5#$D2#$C5#$D6#$C1': ' + string(Info.Iface[0].Name) + ', ' + NetStateName(string(Info.Iface[0].State)));
  S := #$E1#$C4#$D2#$C5#$D3#$C1': ';
  if Info.AddrCount = 0 then
    S := S + #$CE#$C5#$CD#$C1#$A4''
  else
  begin
    S := S + string(Info.Addr[0]);                 { решта адрес не вм╕ща╓ться в рядок: лише число }
    if Info.AddrCount > 1 then
      S := S + ' +' + OsIntToStr(Info.AddrCount - 1);
  end;
  DlgListAdd(Wm.DashDlg, L, S);
  DlgListAdd(Wm.DashDlg, L, #$FA#$C5#$D2#$CE#$CF': ' + OsIntToStr(SeedValue));
  DlgButton(Wm.DashDlg, 8, 112, 72, #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.DashDlg, 86, 112, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 272, 142, @Wm.DashDlg, #$FD#$C9#$D4#$CF#$CB'', Wm.DashId, Damage);
end;
{$ENDIF}

{ Рядок s не довший за Max символ╕в, обр╕заний по проб╕лу; решта в Rest. }
procedure CutWords(const S: string; Max: LongInt; out Head, Rest: string);
var
  W: UnicodeString;
  K: LongInt;
begin
  W := UTF8Decode(S);
  if Length(W) <= Max then
  begin
    Head := S;
    Rest := '';
    Exit;
  end;
  K := Max;
  while (K > 1) and (W[K + 1] <> ' ') do
    Dec(K);
  if K <= 1 then
    K := Max;
  Head := UTF8Encode(Copy(W, 1, K));
  Rest := UTF8Encode(OsTrim(Copy(W, K + 1, Length(W))));
end;

{$IFDEF WSM_KERNEL}
{ У ядр╕ нема╓ н╕ мереж╕, н╕ служб - ╕ типу TShList теж нема╓, тож
  заглушки нема: оголошення теж п╕д тим самим IFNDEF. }
{$ELSE}
procedure WmServicesShow(var Wm: TWm; const SL: TShList; const Err: string; var Damage: TRegion);
var
  L, K, N, Run, Fail: LongInt;
  A, B: string;
begin
  if RaiseIfOpen(Wm, Wm.SvcId, Damage) then
    Exit;
  DlgInit(Wm.SvcDlg);
  Wm.SvcDlg.CancelCmd := 2;
  DlgLabel(Wm.SvcDlg, 8, 6, #$F3#$CC#$D5#$D6#$C2#$C9' Shepherd ('#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1')');
  L := DlgList(Wm.SvcDlg, 8, 16, 250, 4 + 10 * 10);
  Run := 0;
  Fail := 0;
  A := '';
  B := '';
  if Err <> '' then
  begin
    DlgListAdd(Wm.SvcDlg, L, #$F3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
    CutWords(Err, 38, A, B);
  end
  else
  begin
    N := SL.Count;
    if N > 15 then
      N := 15;
    for K := 0 to SL.Count - 1 do
    begin
      if SL.Item[K].Status = 'running' then
        Inc(Run);
      if (SL.Item[K].Status = 'stopped') and (SL.Item[K].Failures > 0) then
        Inc(Fail);
    end;
    for K := 0 to N - 1 do
      DlgListAdd(Wm.SvcDlg, L, ShLine(SL.Item[K]));
    if SL.Total > N then
      DlgListAdd(Wm.SvcDlg, L, '... '#$DD#$C5' ' + OsIntToStr(SL.Total - N) + ' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'');
    A := #$F5#$D3#$D8#$CF#$C7#$CF' ' + OsIntToStr(SL.Total) + ', '#$D0#$D2#$C1#$C3#$C0#$A4' ' + OsIntToStr(Run) + ', '#$DA#$C2#$A6#$CA' ' + OsIntToStr(Fail);
    if (SL.Count > 0) and (SL.Item[0].Status = 'stopped') and (SL.Item[0].Failures > 0) then
      B := #$FA#$C2#$A6#$CA': ' + string(SL.Item[0].Name) + ': ' + string(SL.Item[0].Msg);   { перша п╕сля сортування }
  end;
  DlgLabel(Wm.SvcDlg, 8, 126, A);
  DlgLabel(Wm.SvcDlg, 8, 136, B);
  DlgButton(Wm.SvcDlg, 8, 150, 72, #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.SvcDlg, 86, 150, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 272, 174, @Wm.SvcDlg, #$F3#$CC#$D5#$D6#$C2#$C9'', Wm.SvcId, Damage);
end;
{$ENDIF}

{$IFDEF WSM_KERNEL}
{ У ядр╕ нема╓ н╕ мереж╕, н╕ служб: WmServicesOpen там н╕чого не показу╓.
  Заглушка чесн╕ша за процедуру, яка тягне vy_net ╕ vy_shepherd
  у зб╕рку ядра. }
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
var
  SL: TShList;
  Err: string;
begin
  if RaiseIfOpen(Wm, Wm.SvcId, Damage) then
    Exit;
  Err := ShStatus(Wm.SvcSocket, SL);
  WmServicesShow(Wm, SL, Err, Damage);
end;
{$ENDIF}

procedure WmServicesTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.SvcId);
  if I < 0 then
  begin
    Wm.SvcId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.SvcDlg);
  case R of
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перепитати Shepherd }
        Wm.SvcId := 0;
        WmServicesOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SvcId := 0;
      end;
  end;
end;

{ Рядок списку не довший за Max байт╕в ╕ не об╕рваний посеред символу UTF-8. }
function FitBytes(const S: string; Max: LongInt): string;
var
  K: LongInt;
begin
  if Length(S) <= Max then
    Exit(S);
  K := Max;
  while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
    Dec(K);
  Result := Copy(S, 1, K);
end;

{ Рядки про диски в╕д ядра (K6, хук шару ОС). Поверта╓, ск╕льки рядк╕в додано. }
function SysAddStorage(var Wm: TWm; L: LongInt): LongInt;
var
  I: LongInt;
  S: string;
begin
  Result := 0;
  for I := 0 to OsStorageLines - 1 do
    if OsStorageLine(I, S) then
    begin
      DlgListAdd(Wm.SysDlg, L, FitBytes(S, 44));
      Inc(Result);
    end;
end;

procedure WmSystemShow(var Wm: TWm; const Info: TSysInfo; const Err: string; var Damage: TRegion);
var
  L, K, N: LongInt;
  Stor: LongInt;
  A, B, Gn: string;
begin
  if RaiseIfOpen(Wm, Wm.SysId, Damage) then
    Exit;
  DlgInit(Wm.SysDlg);
  Wm.SysDlg.CancelCmd := 2;
  DlgLabel(Wm.SysDlg, 8, 6, #$F3#$C9#$D3#$D4#$C5#$CD#$C1' Guix ('#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1')');
  L := DlgList(Wm.SysDlg, 8, 16, 250, 4 + 10 * 10);
  A := '';
  B := '';
  if Err <> '' then
  begin
    DlgListAdd(Wm.SysDlg, L, #$F3#$D4#$C1#$CE' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
    SysAddStorage(Wm, L);
    CutWords(Err, 38, A, B);
  end
  else
  begin
    DlgListAdd(Wm.SysDlg, L, FitBytes(#$F1#$C4#$D2#$CF': ' + string(Info.Kernel), 44));
    Stor := SysAddStorage(Wm, L);
    if Info.Gen >= 0 then Gn := OsIntToStr(Info.Gen) else Gn := '?';
    DlgListAdd(Wm.SysDlg, L, FitBytes(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1': ' + Gn + ' '#$DA' ' + OsIntToStr(Info.GenCount), 44));
    case Info.Booted of
      1: DlgListAdd(Wm.SysDlg, L, #$FA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$C1': '#$D4#$C1' '#$D3#$C1#$CD#$C1'');
      2: DlgListAdd(Wm.SysDlg, L, #$FA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$C1': '#$A6#$CE#$DB#$C1'');
    else
      DlgListAdd(Wm.SysDlg, L, #$FA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$C1': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'');
    end;
    DlgListAdd(Wm.SysDlg, L, #$F0#$C1#$CB#$C5#$D4#$A6#$D7': ' + OsIntToStr(Info.PkgTotal));
    N := Info.PkgCount;
    { Список вм╕щу╓ ListMax рядк╕в: рядки про диски забирають м╕сце в перел╕ку пакет╕в. }
    K := 11;
    if K > Stor then K := K - Stor else K := 0;
    if N > K then
      N := K;
    for K := 0 to N - 1 do
      DlgListAdd(Wm.SysDlg, L, FitBytes(string(Info.Pkg[K].Name) + ' ' + string(Info.Pkg[K].Version), 44));
    if Info.PkgTotal > N then
      DlgListAdd(Wm.SysDlg, L, '... '#$DD#$C5' ' + OsIntToStr(Info.PkgTotal - N) + ' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF'');
    if Info.Booted = 2 then
    begin
      A := #$F0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$D1': '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'';
      B := #$DA#$CD#$A6#$CE#$C5#$CE#$CF' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$D1'.';
    end
    else
      A := #$FA#$CD#$A6#$CE#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9' '#$D4#$D5#$D4' '#$CE#$C5' '#$D7#$CE#$CF#$D3#$D1#$D4#$D8#$D3#$D1'.';
  end;
  DlgLabel(Wm.SysDlg, 8, 126, A);
  DlgLabel(Wm.SysDlg, 8, 136, B);
  DlgButton(Wm.SysDlg, 8, 150, 72, #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.SysDlg, 86, 150, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 272, 174, @Wm.SysDlg, #$F3#$C9#$D3#$D4#$C5#$CD#$C1'', Wm.SysId, Damage);
end;

procedure WmSystemOpen(var Wm: TWm; var Damage: TRegion);
var
  Info: TSysInfo;
  Err: string;
begin
  if RaiseIfOpen(Wm, Wm.SysId, Damage) then
    Exit;
  Err := SysRead(Wm.SysRoot, Info);
  WmSystemShow(Wm, Info, Err, Damage);
end;

procedure WmSystemTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.SysId);
  if I < 0 then
  begin
    Wm.SysId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.SysDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перечитати файли }
        Wm.SysId := 0;
        WmSystemOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SysId := 0;
      end;
  end;
end;

procedure WmDashTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.DashId);
  if I < 0 then
  begin
    Wm.DashId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.DashDlg);
  case R of
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перечитати числа }
        Wm.DashId := 0;
        WmDashOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DashId := 0;
      end;
  end;
end;

procedure WmSeedOpen(var Wm: TWm; var Damage: TRegion);
var
  F, L, K: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.SeedId, Damage) then
    Exit;
  Wm.SeedNearN := SeedNearest(Wm.CamX, Wm.CamY, Wm.SeedNear);
  DlgInit(Wm.SeedDlg);
  Wm.SeedDlg.CancelCmd := 2;
  DlgLabel(Wm.SeedDlg, 8, 6, #$FA#$C5#$D2#$CE#$CF' '#$D3#$D7#$A6#$D4#$D5' ('#$DE#$C9#$D3#$CC#$CF')');
  F := DlgField(Wm.SeedDlg, 8, 16, 150, OsIntToStr(SeedValue));
  DlgLabel(Wm.SeedDlg, 8, 34, #$EE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$A6' '#$DA#$CF#$D2#$A6'');
  L := DlgList(Wm.SeedDlg, 8, 44, 150, 84);
  if Wm.SeedNearN = 0 then
    DlgListAdd(Wm.SeedDlg, L, #$F0#$CF#$C2#$CC#$C9#$DA#$D5' '#$DA#$A6#$D2' '#$CE#$C5#$CD#$C1#$A4'');
  for K := 0 to Wm.SeedNearN - 1 do
    DlgListAdd(Wm.SeedDlg, L, SeedLine(Wm.SeedNear[K], Wm.CamX, Wm.CamY));
  DlgButton(Wm.SeedDlg, 8, 134, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.SeedDlg, 86, 134, 72, #$F0#$C5#$D2#$C5#$CA#$D4#$C9'', 3, False);
  DlgButton(Wm.SeedDlg, 8, 150, 72, #$E2#$CC#$C9#$D6#$DE#$C5'', 4, False);
  DlgButton(Wm.SeedDlg, 86, 150, 72, #$E4#$C1#$CC#$A6'', 5, False);
  DlgButton(Wm.SeedDlg, 8, 166, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 190, @Wm.SeedDlg, #$FA#$C5#$D2#$CE#$CF'', Wm.SeedId, Damage);
end;

procedure WmSeedTake(var Wm: TWm; var Damage: TRegion);
var
  I, Sel, Err: LongInt;
  V: Int64;
begin
  I := WinIndexById(Wm, Wm.SeedId);
  if I < 0 then
  begin
    Wm.SeedId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.SeedDlg) of
    1:
      begin
        Val(OsTrim(DlgFieldText(Wm.SeedDlg, 1)), V, Err);
        if (Err = 0) and SeedApply(V) then
        begin
          Wm.SeedDirty := True;
          RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
        end;
        RemoveWindow(Wm, I, Damage);          { список з╕р перерахувати за новим зерном }
        Wm.SeedId := 0;
        WmSeedOpen(Wm, Damage);
      end;
    3:
      begin
        Sel := Wm.SeedDlg.Ctl[3].Sel;
        if (Sel >= 0) and (Sel < Wm.SeedNearN) then
        begin
          if Wm.BgMode <> bgGalaxy then
            Exit;
          WmGoTo(Wm, Wm.SeedNear[Sel].WX, Wm.SeedNear[Sel].WY, 2, Damage);
          I := WinIndexById(Wm, Wm.SeedId);
          if I >= 0 then
          begin
            RemoveWindow(Wm, I, Damage);
            Wm.SeedId := 0;
            WmSeedOpen(Wm, Damage);
          end;
        end;
      end;
    4: WmZoomBy(Wm, -3, Damage);
    5: WmZoomBy(Wm, 3, Damage);
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SeedId := 0;
      end;
  end;
end;

procedure WmDeskOpen(var Wm: TWm; var Damage: TRegion);
var
  B, V, G, K, Zm, Near, Ic: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.DeskId, Damage) then
    Exit;
  DlgInit(Wm.DeskDlg);
  Wm.DeskDlg.CancelCmd := 2;
  DlgLabel(Wm.DeskDlg, 8, 6, #$E6#$CF#$CE'');
  B := DlgList(Wm.DeskDlg, 8, 16, 150, 44);
  DlgListAdd(Wm.DeskDlg, B, #$FA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CF#$CB'');
  DlgListAdd(Wm.DeskDlg, B, #$EE#$C1#$DB#$C1' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1'');
  DlgListAdd(Wm.DeskDlg, B, #$EF#$D2#$CE#$C1#$CD#$C5#$CE#$D4' SENS');
  DlgListAdd(Wm.DeskDlg, B, #$F3#$D7#$A6#$D4#$CC#$C9#$CA' ('#$D4#$C9#$D0#$CF#$D7#$C9#$CA')');
  Wm.DeskDlg.Ctl[B].Sel := BgMode;
  DlgLabel(Wm.DeskDlg, 8, 68, #$F7#$C9#$C7#$CC#$D1#$C4'');
  V := DlgList(Wm.DeskDlg, 8, 78, 150, 24);
  DlgListAdd(Wm.DeskDlg, V, #$F0#$CF#$DA#$C9#$D4#$C9#$D7' ('#$D3#$D7#$A6#$D4#$CC#$A6' '#$DA#$CF#$D2#$A6')');
  DlgListAdd(Wm.DeskDlg, V, #$EE#$C5#$C7#$C1#$D4#$C9#$D7' ('#$D4#$C5#$CD#$CE#$A6' '#$DA#$CF#$D2#$A6')');
  if BgNegative then
    Wm.DeskDlg.Ctl[V].Sel := 1
  else
    Wm.DeskDlg.Ctl[V].Sel := 0;
  DlgLabel(Wm.DeskDlg, 8, 108, #$ED#$C1#$D3#$DB#$D4#$C1#$C2'');
  Zm := DlgList(Wm.DeskDlg, 8, 118, 150, 64);
  Near := 0;
  for K := 0 to StarZoomCount - 1 do
  begin
    DlgListAdd(Wm.DeskDlg, Zm, StarZoomName[K]);
    if Abs(StarZoomLevel[K] - Wm.Zoom) < Abs(StarZoomLevel[Near] - Wm.Zoom) then
      Near := K;
  end;
  Wm.DeskDlg.Ctl[Zm].Sel := Near;
  DlgLabel(Wm.DeskDlg, 8, 188, #$FA#$CE#$C1#$DE#$CB#$C9'');
  Ic := DlgList(Wm.DeskDlg, 8, 198, 150, 24);
  DlgListAdd(Wm.DeskDlg, Ic, #$F0#$CC#$CF#$D3#$CB#$A6'');
  DlgListAdd(Wm.DeskDlg, Ic, #$FA' '#$C4#$C9#$DA#$C5#$D2#$C9#$CE#$C7#$CF#$CD' ('#$CF#$C2''''#$A4#$CD#$CE#$A6')');
  Wm.DeskDlg.Ctl[Ic].Sel := IconStyle;
  DlgLabel(Wm.DeskDlg, 8, 228, #$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF'');
  G := DlgList(Wm.DeskDlg, 8, 238, 150, 40);
  for K := 0 to GoCount - 1 do
    DlgListAdd(Wm.DeskDlg, G, GoNames[K]);
  DlgButton(Wm.DeskDlg, 8, 284, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.DeskDlg, 86, 284, 72, #$F0#$C5#$D2#$C5#$CA#$D4#$C9'', 3, False);
  DlgButton(Wm.DeskDlg, 8, 300, 72, #$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'', 4, False);
  DlgButton(Wm.DeskDlg, 86, 300, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 324, @Wm.DeskDlg, #$F3#$D4#$A6#$CC'', Wm.DeskId, Damage);
end;

procedure WmDeskTake(var Wm: TWm; var Damage: TRegion);
var
  I, Go, K: LongInt;
begin
  I := WinIndexById(Wm, Wm.DeskId);
  if I < 0 then
  begin
    Wm.DeskId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.DeskDlg) of
    1:
      begin
        Wm.DeskBgSel := Wm.DeskDlg.Ctl[1].Sel;
        Wm.DeskViewSel := Wm.DeskDlg.Ctl[3].Sel;
        Wm.DeskIconSel := Wm.DeskDlg.Ctl[7].Sel;
        Wm.DeskApply := True;
        K := Wm.DeskDlg.Ctl[5].Sel;
        if (K >= 0) and (K < StarZoomCount) and (Wm.Zoom <> StarZoomLevel[K]) then
        begin
          Wm.Zoom := StarZoomLevel[K];
          RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
        end;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    3:
      begin
        Go := Wm.DeskDlg.Ctl[9].Sel;
        if (Go >= 0) and (Go < GoCount) then
          WmGoToKpc(Wm, GoRight[Go], GoUp[Go], GoZoom[Go], Damage);
      end;
    4: WmPanHome(Wm, Damage);
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DeskId := 0;
      end;
  end;
end;

procedure WmAboutInfo(const Wm: TWm; out Info: TAboutInfo);
begin
  Info.Version := AboutVersion;
  Info.Canvas := OsIntToStr(Wm.ScreenW) + 'x' + OsIntToStr(Wm.ScreenH);
  if Wm.DisplayScale > 0 then
    Info.Scale := 'x' + OsIntToStr(Wm.DisplayScale)
  else
    Info.Scale := '?';
  Info.KeyboardMode := #$E6#$A6#$DA#$C9#$DE#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'';
  Info.Keyboard := LayoutName(LayoutCur);
  Info.Uptime := FormatUptime((FtNowUs - Wm.StartUs) div 1000000);
end;


procedure WmAboutOpen(var Wm: TWm; var Damage: TRegion);
var
  W, H: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.AboutId, Damage) then
    Exit;
  W := AboutW;
  H := AboutH;
  if W > Wm.ScreenW - 2 then
    W := Wm.ScreenW - 2;
  if H > Wm.ScreenH - MenuBarH - 2 then
    H := Wm.ScreenH - MenuBarH - 2;
  if WmAdd(Wm, (Wm.ScreenW - W - 2) div 2,
           MenuBarH + (Wm.ScreenH - MenuBarH - H - 2) div 2,
           W, H, 9, #$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'', 0) then
  begin
    Wm.AboutId := Wm.Win[Wm.Count - 1].Id;
    WmAboutInfo(Wm, Wm.Win[Wm.Count - 1].AboutInfo);
    Wm.Win[Wm.Count - 1].AnimFrame := 0;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmAboutTick(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.AboutId);
  if I < 0 then
  begin
    Wm.AboutId := 0;
    Exit;
  end;
  { Не витрача╓мо кадри й малювання, поки "Про систему" згорнуте або перекрите. }
  if Wm.Win[I].Minimized or (I <> ActiveTop(Wm)) then
    Exit;
  WmAboutInfo(Wm, Wm.Win[I].AboutInfo);
  Wm.Win[I].AnimFrame := (Wm.Win[I].AnimFrame + 1) mod AboutFrames;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmDockSettingsOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.DockId, Damage) then
    Exit;
  DlgInit(Wm.DockDlg);
  Wm.DockDlg.CancelCmd := 2;
  DlgLabel(Wm.DockDlg, 8, 6, #$E4#$CF#$CB'');
  L := DlgList(Wm.DockDlg, 8, 16, 150, 24);
  DlgListAdd(Wm.DockDlg, L, #$F7#$C9#$C4#$CE#$CF' '#$DA#$C1#$D7#$D6#$C4#$C9'');
  DlgListAdd(Wm.DockDlg, L, #$F3#$D0#$CC#$C9#$D7#$C1#$A4' '#$C2#$A6#$CC#$D1' '#$CB#$D2#$C1#$C0'');
  Wm.DockDlg.Ctl[L].Sel := DockShow;
  DlgLabel(Wm.DockDlg, 8, 46, #$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB' '#$A6' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'');
  L := DlgList(Wm.DockDlg, 8, 56, 150, 24);
  DlgListAdd(Wm.DockDlg, L, #$F5' '#$C4#$CF#$CB#$D5'');
  DlgListAdd(Wm.DockDlg, L, #$F5' '#$D3#$D4#$D2#$A6#$DE#$C3#$A6' '#$CD#$C5#$CE#$C0'');
  Wm.DockDlg.Ctl[L].Sel := DockInfo;
  DlgCheck(Wm.DockDlg, 8, 86, #$F0#$CF#$CB#$C1#$DA#$D5#$D7#$C1#$D4#$C9' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$D5'', DockLayoutShow);
  DlgButton(Wm.DockDlg, 8, 100, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.DockDlg, 86, 100, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 122, @Wm.DockDlg, #$E4#$CF#$CB'', Wm.DockId, Damage);
end;

procedure WmDockSettingsTake(var Wm: TWm; var Damage: TRegion);
var
  I, Layout: LongInt;
begin
  I := WinIndexById(Wm, Wm.DockId);
  if I < 0 then
  begin
    Wm.DockId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.DockDlg) of
    1:
      begin
        Layout := 0;
        if DlgChecked(Wm.DockDlg, 4) then
          Layout := 1;
        DockApply(Wm.DockDlg.Ctl[1].Sel, Wm.DockDlg.Ctl[3].Sel, Layout);
        Wm.DockDirty := True;
        WmDockApply(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DockId := 0;
      end;
  end;
end;

procedure WmClockOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.ClockId, Damage) then
    Exit;
  DlgInit(Wm.ClockDlg);
  Wm.ClockDlg.CancelCmd := 2;
  DlgLabel(Wm.ClockDlg, 8, 6, #$FA#$C1#$D2#$C1#$DA': ' + ClockNowDateText + ' ' + ClockNowTimeLong);
  DlgLabel(Wm.ClockDlg, 8, 16, #$F0#$CF#$D1#$D3': ' + ClockNowZoneText);
  DlgLabel(Wm.ClockDlg, 8, 30, #$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'');
  L := DlgList(Wm.ClockDlg, 8, 40, 150, 34);
  DlgListAdd(Wm.ClockDlg, L, '24 '#$C7#$CF#$C4#$C9#$CE#$C9'');
  DlgListAdd(Wm.ClockDlg, L, '12 '#$C7#$CF#$C4#$C9#$CE'');
  DlgListAdd(Wm.ClockDlg, L, #$EE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$D7#$C1#$D4#$C9'');
  Wm.ClockDlg.Ctl[L].Sel := ClockFmt;
  DlgButton(Wm.ClockDlg, 8, 80, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.ClockDlg, 86, 80, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 102, @Wm.ClockDlg, #$E4#$C1#$D4#$C1' '#$CA' '#$DE#$C1#$D3'', Wm.ClockId, Damage);
end;

procedure WmClockTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ClockId);
  if I < 0 then
  begin
    Wm.ClockId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.ClockDlg) of
    1:
      begin
        Wm.ClockSel := Wm.ClockDlg.Ctl[2].Sel;
        Wm.ClockApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ClockId := 0;
      end;
  end;
end;

const
  AccessRightUa: array[TAgentRight] of string =
    (#$E5#$CB#$D2#$C1#$CE'', #$F7#$D7#$A6#$C4'', #$F7#$A6#$CB#$CE#$C1'', #$E6#$C1#$CA#$CC#$C9'', #$F0#$C1#$CB#$C5#$D4#$C9'', #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', #$F3#$CC#$D5#$D6#$C2#$C9'', #$ED#$C5#$D2#$C5#$D6#$C1'');
  AccessLevelUa: array[TAccessLevel] of string = (#$EE#$A6#$DE#$CF#$C7#$CF'', #$FE#$C9#$D4#$C1#$CE#$CE#$D1'', #$F0#$C9#$D4#$C1#$D4#$C9'', #$F5#$D3#$C5'');

procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
var
  R: TAgentRight;
  L, M: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.AccessId, Damage) then
    Exit;
  DlgInit(Wm.AccessDlg);
  Wm.AccessDlg.CancelCmd := 2;
  DlgLabel(Wm.AccessDlg, 8, 6, #$FD#$CF' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF' '#$C1#$C7#$C5#$CE#$D4#$CF#$D7#$A6'');
  L := DlgList(Wm.AccessDlg, 8, 18, 140, 84);
  for R := Low(TAgentRight) to High(TAgentRight) do
    DlgListAdd(Wm.AccessDlg, L, AccessRightUa[R] + ': ' + AccessLevelUa[AgentProfile.Level[R]]);
  Wm.AccessDlg.Ctl[L].Sel := Wm.AccessSel;
  M := DlgList(Wm.AccessDlg, 156, 18, 66, 44);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alNone]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alRead]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alAsk]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alFull]);
  Wm.AccessDlg.Ctl[M].Sel := Ord(AgentProfile.Level[TAgentRight(Wm.AccessSel)]);
  DlgButton(Wm.AccessDlg, 8, 108, 72, #$F0#$D2#$C9#$DA#$CE#$C1#$DE#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.AccessDlg, 86, 108, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 232, 130, @Wm.AccessDlg, #$E4#$CF#$D3#$D4#$D5#$D0' '#$C1#$C7#$C5#$CE#$D4#$A6#$D7'', Wm.AccessId, Damage);
end;

procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);
var
  I, Sel, Lvl: LongInt;
begin
  I := WinIndexById(Wm, Wm.AccessId);
  if I < 0 then
  begin
    Wm.AccessId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.AccessDlg) of
    1:
      begin
        Sel := Wm.AccessDlg.Ctl[1].Sel;
        Lvl := Wm.AccessDlg.Ctl[2].Sel;
        if (Sel >= 0) and (Sel < AgentRightCount) and (Lvl >= 0) and (Lvl <= Ord(High(TAccessLevel))) then
        begin
          { ╓дине м╕сце, де проф╕ль м╕ня╓ться: джерело завжди "╕нтерфейс" }
          AccessSet(AgentProfile, TAgentRight(Sel), TAccessLevel(Lvl), asGui);
          Wm.AccessSel := Sel;
          Wm.AccessApply := True;
        end;
        { перев╕дкрива╓мо, щоб у списку було видно нов╕ р╕вн╕ }
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
        WmAccessOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
      end;
  end;
end;

{$IFDEF WSM_KERNEL}
{ У ядр╕ нема╓ н╕ мереж╕, н╕ служб: WmNetworkOpen там н╕чого не показу╓.
  Заглушка чесн╕ша за процедуру, яка тягне vy_net ╕ vy_shepherd
  у зб╕рку ядра. }
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
var
  Info: TNetInfo;
  L, K, H: LongInt;
  S: string;
begin
  if RaiseIfOpen(Wm, Wm.NetId, Damage) then
    Exit;
  NetRead(Info);
  DlgInit(Wm.NetDlg);
  Wm.NetDlg.CancelCmd := 2;
  DlgLabel(Wm.NetDlg, 8, 6, #$ED#$C5#$D2#$C5#$D6#$C5#$D7#$A6' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7'');
  H := 4 + 10 * 3;
  L := DlgList(Wm.NetDlg, 8, 16, 240, H);
  if Info.Count = 0 then
    DlgListAdd(Wm.NetDlg, L, '('#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF')')
  else
    for K := 0 to Info.Count - 1 do
      DlgListAdd(Wm.NetDlg, L, NetIfaceLine(Info.Iface[K]));
  S := #$E1#$C4#$D2#$C5#$D3#$C1': ';
  if Info.AddrCount = 0 then
    S := S + #$CE#$C5#$CD#$C1#$A4''
  else
    for K := 0 to Info.AddrCount - 1 do
    begin
      if K > 0 then
        S := S + ', ';
      S := S + string(Info.Addr[K]);
    end;
  DlgLabel(Wm.NetDlg, 8, 16 + H + 6, S);
  DlgButton(Wm.NetDlg, 8, 16 + H + 20, 72, #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', 1, True);
  DlgButton(Wm.NetDlg, 86, 16 + H + 20, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 264, 16 + H + 44, @Wm.NetDlg, #$ED#$C5#$D2#$C5#$D6#$C1'', Wm.NetId, Damage);
end;
{$ENDIF}

procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.NetId);
  if I < 0 then
  begin
    Wm.NetId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.NetDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
        WmNetworkOpen(Wm, Damage);       { перечитати стан }
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
      end;
  end;
end;

procedure WmMouseOpen(var Wm: TWm; var Damage: TRegion);
var
  D, P, K: LongInt;
const
  DblNames: array[0..DblCount - 1] of string = (#$FB#$D7#$C9#$C4#$CB#$C5' (0,3 '#$D3')', #$FA#$D7#$C9#$DE#$C1#$CA#$CE#$C5' (0,5 '#$D3')', #$F0#$CF#$D7#$A6#$CC#$D8#$CE#$C5' (0,7 '#$D3')', #$E4#$D5#$D6#$C5' '#$D0#$CF#$D7#$A6#$CC#$D8#$CE#$C5' (0,9 '#$D3')');
  PtrNames: array[0..PtrCount - 1] of string = (#$F0#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA'', #$FA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', #$FB#$D7#$C9#$C4#$CB#$C9#$CA'', #$E4#$D5#$D6#$C5' '#$DB#$D7#$C9#$C4#$CB#$C9#$CA'');
begin
  if RaiseIfOpen(Wm, Wm.MouseId, Damage) then
    Exit;
  DlgInit(Wm.MouseDlg);
  Wm.MouseDlg.CancelCmd := 2;
  DlgLabel(Wm.MouseDlg, 8, 6, #$F0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1'');
  D := DlgList(Wm.MouseDlg, 8, 16, 150, 44);
  for K := 0 to DblCount - 1 do
    DlgListAdd(Wm.MouseDlg, D, DblNames[K]);
  Wm.MouseDlg.Ctl[D].Sel := DblSel;
  DlgLabel(Wm.MouseDlg, 8, 66, #$FB#$D7#$C9#$C4#$CB#$A6#$D3#$D4#$D8' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB#$C1'');
  P := DlgList(Wm.MouseDlg, 8, 76, 150, 44);
  for K := 0 to PtrCount - 1 do
    DlgListAdd(Wm.MouseDlg, P, PtrNames[K]);
  Wm.MouseDlg.Ctl[P].Sel := PtrSel;
  DlgButton(Wm.MouseDlg, 8, 126, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.MouseDlg, 86, 126, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  OpenDlgWindow(Wm, 174, 148, @Wm.MouseDlg, #$ED#$C9#$DB#$C1'', Wm.MouseId, Damage);
end;

procedure WmMouseTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.MouseId);
  if I < 0 then
  begin
    Wm.MouseId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.MouseDlg) of
    1:
      begin
        Wm.MouseDblSel := Wm.MouseDlg.Ctl[1].Sel;
        Wm.MousePtrSel := Wm.MouseDlg.Ctl[3].Sel;
        Wm.MouseApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.MouseId := 0;
      end;
  end;
end;

procedure WmPointerDouble(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
const
  TitleButtonsW = 36;     { праворуч у назв╕ кнопки в╕кна: подв╕йне клацання по них не розгорта╓ }
var
  Top, OX, OY: LongInt;
begin
  Top := ActiveTop(Wm);
  if Top < 0 then
    Exit;
  if WmTopAt(Wm, X, Y) <> Top then
    Exit;
  if (Y >= Wm.Win[Top].Y) and (Y < Wm.Win[Top].Y + TitleH) and
     (X < Wm.Win[Top].X + Wm.Win[Top].W - TitleButtonsW) then
  begin
    Wm.Dragging := False;
    WmZoomTop(Wm, Damage);
    Exit;
  end;
  if Wm.Win[Top].Dlg = nil then
    Exit;
  if Wm.Win[Top].Maxed then
  begin
    OX := Wm.Win[Top].X;
    OY := Wm.Win[Top].Y;
  end
  else
  begin
    OX := Wm.Win[Top].X + 1;
    OY := Wm.Win[Top].Y + TitleH;
  end;
  if DlgDouble(Wm.Win[Top].Dlg^, X - OX, Y - OY) then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc, K: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  DlgInit(Wm.ScrDlg);
  Wm.ScrDlg.CancelCmd := 2;
  DlgLabel(Wm.ScrDlg, 8, 6, #$F0#$CF#$CC#$CF#$D4#$CE#$CF'');
  Cv := DlgList(Wm.ScrDlg, 8, 16, 150, 34);
  for K := 0 to CanvasCount - 1 do
    DlgListAdd(Wm.ScrDlg, Cv, CanvasNames[K]);
  Wm.ScrDlg.Ctl[Cv].Sel := ScreenCfg.Canvas;
  DlgLabel(Wm.ScrDlg, 8, 56, #$ED#$C1#$D3#$DB#$D4#$C1#$C2'');
  Sc := DlgList(Wm.ScrDlg, 8, 66, 150, 54);
  for K := 0 to ScaleSelCount - 1 do
    DlgListAdd(Wm.ScrDlg, Sc, ScaleSelName(K));
  Wm.ScrDlg.Ctl[Sc].Sel := ScreenCfg.ScaleSel;
  DlgButton(Wm.ScrDlg, 8, 126, 72, #$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'', 1, True);
  DlgButton(Wm.ScrDlg, 86, 126, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 2, False);
  if WmAddDialog(Wm, (Wm.ScreenW - 176) div 2, (Wm.ScreenH - 160) div 2, 174, 148,
                 @Wm.ScrDlg, #$E5#$CB#$D2#$C1#$CE'', 0) then
  begin
    Wm.ScrId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I < 0 then
  begin
    Wm.ScrId := 0;
    Exit;
  end;
  Cv := Wm.ScrDlg.Ctl[1].Sel;
  Sc := Wm.ScrDlg.Ctl[3].Sel;
  case DlgTakeResult(Wm.ScrDlg) of
    1:
      begin
        if (Cv >= 0) and (Cv < CanvasCount) and (Sc >= 0) and (Sc < ScaleSelCount) then
        begin
          Wm.ScreenCanvas := Cv;
          Wm.ScreenScale := Sc;
          Wm.ScreenApply := True;
        end;
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
  end;
end;

function ConfText(Seconds: LongInt): string;
begin
  Result := #$F0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' ' + OsIntToStr(Seconds) + ' '#$D3'';
end;

procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  Back: LongInt;
begin
  if WinIndexById(Wm, Wm.ConfId) >= 0 then
    Exit;
  DlgInit(Wm.ConfDlg);
  Wm.ConfDlg.CancelCmd := 2;
  DlgLabel(Wm.ConfDlg, 8, 6, #$EC#$C9#$DB#$C9#$D4#$C9' '#$C3#$C5#$CA' '#$D7#$C9#$C7#$CC#$D1#$C4' '#$C5#$CB#$D2#$C1#$CE#$C1'?');
  DlgLabel(Wm.ConfDlg, 8, 18, ConfText(Seconds));
  DlgButton(Wm.ConfDlg, 8, 34, 70, #$EC#$C9#$DB#$C9#$D4#$C9'', 1, False);
  Back := DlgButton(Wm.ConfDlg, 84, 34, 70, #$F0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$C9'', 2, True);
  Wm.ConfDlg.Focus := Back;
  if WmAddDialog(Wm, (Wm.ScreenW - 172) div 2, (Wm.ScreenH - 72) div 2, 170, 60,
                 @Wm.ConfDlg, #$E5#$CB#$D2#$C1#$CE'', 0) then
  begin
    Wm.ConfId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
  end;
end;

procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I < 0 then
    Exit;
  Wm.ConfDlg.Ctl[1].Text := ConfText(Seconds);
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I >= 0 then
    RemoveWindow(Wm, I, Damage);
  Wm.ConfId := 0;
end;

function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;
begin
  Result := -1;
  if WinIndexById(Wm, Wm.ConfId) < 0 then
  begin
    Wm.ConfId := 0;
    Exit;
  end;
  Result := DlgTakeResult(Wm.ConfDlg);
  if Result >= 0 then
    WmScreenConfirmClose(Wm, Damage)
  else
    Result := -1;
end;

procedure WmResize(var Wm: TWm; AWidth, AHeight: LongInt);
var
  I: LongInt;
begin
  Wm.ScreenW := AWidth;
  Wm.ScreenH := AHeight;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Maxed then
    begin
      Wm.Win[I].X := 0;
      Wm.Win[I].Y := MenuBarH;
      Wm.Win[I].W := AWidth;
      Wm.Win[I].H := AHeight - MenuBarH;
    end
    else
    begin
      if (Wm.Win[I].X >= AWidth) or (Wm.Win[I].Y >= AHeight) or
         (Wm.Win[I].X + Wm.Win[I].W <= 0) or (Wm.Win[I].Y + Wm.Win[I].H <= 0) then
        Continue;   { в╕кно далеко в╕д екрана на безк╕нечному стол╕: не ч╕па╓мо }
      if Wm.Win[I].X + Wm.Win[I].W + ShadowPx > AWidth then
        Wm.Win[I].X := AWidth - Wm.Win[I].W - ShadowPx;
      if Wm.Win[I].Y + Wm.Win[I].H + ShadowPx > AHeight then
        Wm.Win[I].Y := AHeight - Wm.Win[I].H - ShadowPx;
      if Wm.Win[I].X < 0 then
        Wm.Win[I].X := 0;
      if Wm.Win[I].Y < MenuBarH then
        Wm.Win[I].Y := MenuBarH;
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
  DlgButton(Wm.TaskDlg, 8, 70, 52, #$F0#$C5#$D2#$C5#$CA#$D4#$C9'', 1, False);
  DlgButton(Wm.TaskDlg, 64, 70, 80, #$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'', 2, False);
  DlgButton(Wm.TaskDlg, 148, 70, 44, #$E7#$CF#$D4#$CF#$D7#$CF'', 3, True);
  Wm.TaskDlg.Focus := 0;
  Wm.TaskId := 0;
  if WmAddDialog(Wm, (Wm.ScreenW - 202) div 2, (Wm.ScreenH - 108) div 2, 200, 92,
                 @Wm.TaskDlg, #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8'', 0) then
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
          { Тут закрива╓ться ДОВ╤ЛЬНЕ в╕кно, не обов'язково активне -
            тому перев╕рка прив'язана до Idx, а не до активност╕. }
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

{ Д╕╖ Командера оголошено в каркас╕ (ADR 0035): стр╕чка меню й вуса з одного м╕сця. }
procedure DeclareCommander(App: LongInt);
begin
  if AppDeclared(App) or (AppAdopt(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', App, 8) < 0) then
    Exit;
  AppCommand(App, 'fm.copy', #$E6#$C1#$CA#$CC'', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', '', cmFmCopy);
  AppCommand(App, 'fm.move', #$E6#$C1#$CA#$CC'', #$F0#$C5#$D2#$C5#$CD#$A6#$D3#$D4#$C9#$D4#$C9'', '', cmFmMove);
  AppCommand(App, 'fm.delete', #$E6#$C1#$CA#$CC'', #$F7#$C9#$C4#$C1#$CC#$C9#$D4#$C9'', '', cmFmDelete);
  AppCommand(App, 'fm.mkdir', #$E6#$C1#$CA#$CC'', #$EE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1'...', '', cmFmMkDir);
  AppCommand(App, 'fm.undo', #$E6#$C1#$CA#$CC'', #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9' '#$C4#$A6#$C0'', '', cmFmUndo);
  AppCommand(App, 'fm.empty-trash', #$E6#$C1#$CA#$CC'', #$F3#$D0#$CF#$D2#$CF#$D6#$CE#$C9#$D4#$C9' '#$EB#$CF#$DB#$C9#$CB'...', '', cmFmEmptyTrash);
  AppCommand(App, 'fm.swap', #$F0#$C1#$CE#$C5#$CC#$D8'', #$B6#$CE#$DB#$C1' '#$D0#$C1#$CE#$C5#$CC#$D8'', '', cmFmSwap);
  AppCommand(App, 'fm.up', #$F0#$C1#$CE#$C5#$CC#$D8'', #$EE#$C1#$C7#$CF#$D2#$D5'', '', cmFmUp);
  AppWhisker(App, 'fm.copy');
  AppWhisker(App, 'fm.move');
  AppWhisker(App, 'fm.delete');
  AppWhisker(App, 'fm.mkdir');
  AppWhisker(App, 'fm.up');
end;

procedure WmCommanderMenu(var Wm: TWm; App: LongInt);
begin
  if Wm.Apps[App].MenuCount[0] > 0 then
    Exit;                        { меню вже поставлено }
  DeclareCommander(App);
  AppBuildMenu(Wm, App);
end;

function FmCommanderIndex(const Wm: TWm; Fm: TCommander): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  for I := Wm.Count - 1 downto 0 do
    if (Wm.Win[I].Kind = 8) and (Wm.Win[I].Fm = Fm) then
      Exit(I);
end;

function FmNum(N: LongInt): string;
begin
  Str(N, Result);
end;

function FmShort(const S: string): string;
begin
  { 24 байти - це 12 кириличних л╕тер; р╕зати на байт╕ не можна. }
  Result := Utf8SafeTruncate(S, 24);
end;

function FmOpenDialog(var Wm: TWm; Fm: TCommander; Mode, W, H: LongInt; const Title: string;
  var Damage: TRegion): Boolean;
begin
  Result := WmAddDialog(Wm, (Wm.ScreenW - W - 2) div 2, (Wm.ScreenH - H - 8) div 2, W, H,
                        @Wm.FmDlg, Title, 0);
  if not Result then
    Exit;
  Wm.FmId := Wm.Win[Wm.Count - 1].Id;
  Wm.FmTarget := Fm;
  Wm.FmMode := Mode;
  RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  if Wm.Count > 1 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
  WmMenuSync(Wm, Damage);
end;

procedure FmConfirmDialog(var Wm: TWm; Fm: TCommander; var Damage: TRegion);
var
  Cancel: LongInt;
  Verb, Where: string;
begin
  case Fm.Pend.Kind of
    opCopy: begin Verb := #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9''; Where := #$F5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7': ' + FmShort(BaseName(Fm.Panel[Fm.Other].Path)); end;
    opMove: begin Verb := #$F0#$C5#$D2#$C5#$CD#$A6#$D3#$D4#$C9#$D4#$C9''; Where := #$F5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7': ' + FmShort(BaseName(Fm.Panel[Fm.Other].Path)); end;
    opDelete: begin Verb := #$F7#$C9#$C4#$C1#$CC#$C9#$D4#$C9''; Where := #$F7#$CF#$CE#$C9' '#$D0#$A6#$C4#$D5#$D4#$D8' '#$D5' '#$EB#$CF#$DB#$C9#$CB''; end;
    opEmptyTrash: begin Verb := #$F3#$D0#$CF#$D2#$CF#$D6#$CE#$C9#$D4#$C9' '#$EB#$CF#$DB#$C9#$CB''; Where := #$EE#$C1#$DA#$C1#$D7#$D6#$C4#$C9', '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1''; end;
  else
    Exit;
  end;
  DlgInit(Wm.FmDlg);
  Wm.FmDlg.CancelCmd := 2;
  if Fm.Pend.Kind = opEmptyTrash then
    DlgLabel(Wm.FmDlg, 8, 6, Verb + ': ' + FmNum(Fm.TrashCount) + ' '#$C5#$CC#$C5#$CD'.?')
  else
    DlgLabel(Wm.FmDlg, 8, 6, Verb + ': ' + FmNum(Fm.Pend.N) + ' '#$C5#$CC#$C5#$CD'.?');
  DlgLabel(Wm.FmDlg, 8, 18, Where);
  if Fm.Pend.Conflicts > 0 then
    DlgLabel(Wm.FmDlg, 8, 30, #$F5#$D6#$C5' '#$A6#$D3#$CE#$D5#$C0#$D4#$D8', '#$D0#$D2#$CF#$D0#$D5#$DD#$D5': ' + FmNum(Fm.Pend.Conflicts))
  else if Fm.Pend.Kind = opDelete then
    DlgLabel(Wm.FmDlg, 8, 30, #$E4#$A6#$C0' '#$CD#$CF#$D6#$CE#$C1' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'')
  else if Fm.Pend.Kind = opEmptyTrash then
    DlgLabel(Wm.FmDlg, 8, 30, #$F7#$C9#$C4#$C1#$CC#$C5#$CE#$C5' '#$DA#$CE#$C9#$CB#$CE#$C5' '#$CF#$D3#$D4#$C1#$D4#$CF#$DE#$CE#$CF'')
  else
    DlgLabel(Wm.FmDlg, 8, 30, #$B6#$D3#$CE#$D5#$C0#$DE#$C5' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1'');
  DlgButton(Wm.FmDlg, 20, 46, 60, #$F7#$C9#$CB#$CF#$CE#$C1#$D4#$C9'', 1, False);
  Cancel := DlgButton(Wm.FmDlg, 88, 46, 60, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 2, True);
  Wm.FmDlg.Focus := Cancel;      { безпечне значення за замовчуванням }
  if not FmOpenDialog(Wm, Fm, 1, 168, 64, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'', Damage) then
    Fm.Cancel;
end;

procedure WmCommanderCmd(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
var
  I: LongInt;
  Fm: TCommander;
  Ok: Boolean;
begin
  if Wm.FmId <> 0 then
    Exit;                        { д╕алог уже в╕дкритий }
  I := KeyTop(Wm);
  if (I < 0) or (Wm.Win[I].Kind <> 8) then
    Exit;
  Fm := Wm.Win[I].Fm;
  if Fm = nil then
    Exit;
  Ok := True;
  case Cmd of
    cmFmCopy: if Fm.RequestCopy then FmConfirmDialog(Wm, Fm, Damage);
    cmFmMove: if Fm.RequestMove then FmConfirmDialog(Wm, Fm, Damage);
    cmFmDelete: if Fm.RequestDelete then FmConfirmDialog(Wm, Fm, Damage);
    cmFmEmptyTrash: if Fm.RequestEmptyTrash then FmConfirmDialog(Wm, Fm, Damage);
    cmFmMkDir:
      begin
        DlgInit(Wm.FmDlg);
        Wm.FmDlg.CancelCmd := 2;
        DlgLabel(Wm.FmDlg, 8, 6, #$EE#$C1#$DA#$D7#$C1' '#$CE#$CF#$D7#$CF#$A7' '#$D4#$C5#$CB#$C9':');
        DlgField(Wm.FmDlg, 8, 18, 152, '');
        DlgButton(Wm.FmDlg, 20, 36, 60, #$F3#$D4#$D7#$CF#$D2#$C9#$D4#$C9'', 1, True);
        DlgButton(Wm.FmDlg, 88, 36, 60, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 2, False);
        Wm.FmDlg.Focus := 1;
        FmOpenDialog(Wm, Fm, 2, 168, 54, #$EE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1'', Damage);
      end;
    cmFmUndo:
      { Undo поверта╓ Boolean ╕з самого початку - просто н╕хто не дивився.
        Коли скасовувати н╕чого, команда мовчала, ╕ це виглядало як
        "н╕чого не сталося". Тепер кажемо про це в смуз╕ п╕дсумку. }
      if not Fm.Undo then
        Fm.LastFailText := #$CE#$C5#$CD#$C1#$A4' '#$DD#$CF' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$D7#$C1#$D4#$C9''
      else
        Fm.LastFailText := '';
    cmFmSwap: Fm.SwitchPanel;
    cmFmUp: Fm.Up(Fm.Active);
  else
    Ok := False;
  end;
  if Ok then
  begin
    I := FmCommanderIndex(Wm, Fm);
    if I >= 0 then
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
  end;
end;

procedure WmFmTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
  Fm: TCommander;
begin
  if Wm.FmId = 0 then
    Exit;
  I := WinIndexById(Wm, Wm.FmId);
  if I < 0 then
  begin
    Wm.FmId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.FmDlg);
  if R < 0 then
    Exit;
  Fm := Wm.FmTarget;
  if R = 1 then
  begin
    if Wm.FmMode = 1 then
      Fm.Confirm
    else if Wm.FmMode = 2 then
      if Fm.RequestMkDir(DlgFieldText(Wm.FmDlg, 1)) then
        Fm.Confirm;                     { сама назва в д╕алоз╕ ╓ п╕дтвердженням }
  end
  else
    Fm.Cancel;
  RemoveWindow(Wm, I, Damage);
  Wm.FmId := 0;
  Wm.FmTarget := nil;
  I := FmCommanderIndex(Wm, Fm);
  if I >= 0 then
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmOpenCommander(var Wm: TWm; Fm: TCommander; const Title: string; var Damage: TRegion);
var
  I: LongInt;
begin
  I := FmCommanderIndex(Wm, Fm);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  WmCommanderMenu(Wm, AppCommander);
  if WmAddCommander(Wm, 30, 24, 400, 200, Fm, Title, AppCommander) then
  begin
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
    WmMenuReload(Wm);
  end;
end;

function WmAddCommander(var Wm: TWm; X, Y, W, H: LongInt; Fm: TCommander; const Title: string; AppId: LongInt): Boolean;
begin
  Result := WmAdd(Wm, X, Y, W, H, 8, Title, AppId);
  if Result then
    Wm.Win[Wm.Count - 1].Fm := Fm;
end;

function WmCommanderKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Top: LongInt;
begin
  Result := False;
  Top := KeyTop(Wm);
  if (Top < 0) or (Wm.Win[Top].Fm = nil) then
    Exit;
  Result := Wm.Win[Top].Fm.KeyDown(Key, Mods);
  if Result then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

function WmDialogKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Top: LongInt;
begin
  Result := False;
  Top := KeyTop(Wm);
  if (Top < 0) or (Wm.Win[Top].Dlg = nil) then
    Exit;
  Result := DlgKey(Wm.Win[Top].Dlg^, Key, Mods);
  if Result then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

function WmDialogClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  Top, OX, OY: LongInt;
begin
  Result := False;
  Top := ActiveTop(Wm);
  if (Top < 0) or (Wm.Win[Top].Dlg = nil) then
    Exit;
  if Wm.Win[Top].Maxed then
  begin
    OX := Wm.Win[Top].X;
    OY := Wm.Win[Top].Y;
  end
  else
  begin
    OX := Wm.Win[Top].X + 1;
    OY := Wm.Win[Top].Y + TitleH;
  end;
  Result := DlgClick(Wm.Win[Top].Dlg^, X - OX, Y - OY);
  if Result then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

function WmAppSetName(var Wm: TWm; App: LongInt; const Name: string): Boolean;
begin
  Result := (App >= 0) and (App < AppMax);
  if Result then
    Wm.Apps[App].Name := Name;
end;

function WmAppSetMenuName(var Wm: TWm; App, Menu: LongInt; const Name: string): Boolean;
begin
  Result := (App >= 0) and (App < AppMax) and (Menu >= 0) and (Menu < MenuTitles);
  if Result then
    Wm.Apps[App].MenuName[Menu] := Name;
end;

function WmAppAddItem(var Wm: TWm; App, Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
begin
  Result := False;
  if (App < 0) or (App >= AppMax) or (Menu < 0) or (Menu >= MenuTitles) or
     (Wm.Apps[App].MenuCount[Menu] >= MenuItemMax) then
    Exit;
  with Wm.Apps[App] do
  begin
    MenuItems[Menu, MenuCount[Menu]].Text := Text;
    MenuItems[Menu, MenuCount[Menu]].Hint := Hint;
    MenuItems[Menu, MenuCount[Menu]].Cmd := Cmd;
    MenuItems[Menu, MenuCount[Menu]].Checked := False;
    Inc(MenuCount[Menu]);
  end;
  Result := True;
end;

function ActiveApp(const Wm: TWm): LongInt;
var
  Top: LongInt;
begin
  Top := KeyTop(Wm);
  if Top < 0 then
    Exit(0);
  Result := Wm.Win[Top].AppId;
  if (Result < 0) or (Result >= AppMax) then
    Result := 0;
end;

function WmPostAppCmd(var Wm: TWm; App, Cmd: LongInt): Boolean;
begin
  Result := Wm.AppCmdN < AppCmdMax;
  if not Result then
    Exit;
  Wm.AppCmdApp[Wm.AppCmdN] := App;
  Wm.AppCmdId[Wm.AppCmdN] := Cmd;
  Inc(Wm.AppCmdN);
end;

function WmTakeAppCmd(var Wm: TWm; out App, Cmd: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := Wm.AppCmdN > 0;
  App := 0;
  Cmd := 0;
  if not Result then
    Exit;
  App := Wm.AppCmdApp[0];
  Cmd := Wm.AppCmdId[0];
  for I := 1 to Wm.AppCmdN - 1 do
  begin
    Wm.AppCmdApp[I - 1] := Wm.AppCmdApp[I];
    Wm.AppCmdId[I - 1] := Wm.AppCmdId[I];
  end;
  Dec(Wm.AppCmdN);
end;

procedure WmMenuReload(var Wm: TWm);
var
  A, I, J, K: LongInt;
begin
  A := ActiveApp(Wm);
  Wm.MenuApp := A;
  K := 0;
  for I := 0 to MenuTitles - 1 do
  begin
    Wm.MenuName[I] := '';
    Wm.MenuCount[I] := 0;
  end;
  { порожн╕ заголовки (програма без "Правки") випадають, решта зсува╓ться вл╕во }
  for I := 0 to MenuTitles - 1 do
    if Wm.Apps[A].MenuName[I] <> '' then
    begin
      Wm.MenuName[K] := Wm.Apps[A].MenuName[I];
      Wm.MenuCount[K] := Wm.Apps[A].MenuCount[I];
      for J := 0 to MenuItemMax - 1 do
        Wm.MenuItems[K, J] := Wm.Apps[A].MenuItems[I, J];
      Inc(K);
    end;
  Wm.MenuOpen := False;
  Wm.MenuSel := -1;
  Wm.MenuItem := -1;
end;

function WmMenuAddItem(var Wm: TWm; Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
begin
  Result := False;
  if (Menu < 0) or (Menu >= MenuTitles) or (Wm.MenuCount[Menu] >= MenuItemMax) then
    Exit;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Text := Text;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Hint := Hint;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Cmd := Cmd;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Checked := False;
  Inc(Wm.MenuCount[Menu]);
  Result := True;
end;

{ Ск╕льки заголовк╕в у стр╕чц╕: риски, поки меню без тексту, ╕накше заголовки з назвою. }
function MenuTitleCount(const Wm: TWm): LongInt;
begin
  if Wm.MenuName[0] = '' then
    Exit(DashTitles);
  Result := 0;
  while (Result < MenuTitles) and (Wm.MenuName[Result] <> '') do
    Inc(Result);
end;

function MenuTitleX(const Wm: TWm; Menu: LongInt): LongInt;
var
  I: LongInt;
begin
  if Wm.MenuName[0] = '' then
    Exit(18 + Menu * 16);   { без тексту: риски через 16 п╕ксел╕в }
  Result := 18;
  for I := 0 to Menu - 1 do
    Inc(Result, TextWidth(Wm.MenuName[I]) + 12);
end;

function DropVisible(const Wm: TWm): Boolean;
begin
  Result := Wm.MenuOpen and (Wm.MenuSel >= 0) and (Wm.MenuCount[Wm.MenuSel] > 0);
end;

{ Ширина т╕ла списку без т╕н╕. }
function DropBodyW(const Wm: TWm; Menu: LongInt): LongInt;
var
  I, Tw, Hw: LongInt;
begin
  Tw := 0;
  Hw := 0;
  for I := 0 to Wm.MenuCount[Menu] - 1 do
  begin
    if TextWidth(Wm.MenuItems[Menu, I].Text) > Tw then
      Tw := TextWidth(Wm.MenuItems[Menu, I].Text);
    if TextWidth(Wm.MenuItems[Menu, I].Hint) > Hw then
      Hw := TextWidth(Wm.MenuItems[Menu, I].Hint);
  end;
  Result := 6 + Tw + 6;
  if Hw > 0 then
    Inc(Result, 10 + Hw);
end;

function DropBodyH(const Wm: TWm; Menu: LongInt): LongInt;
begin
  Result := 4 + Wm.MenuCount[Menu] * MenuItemH;
end;

{ Л╕вий край т╕ла: п╕д заголовком, але не за правий край екрана. }
function DropBodyX(const Wm: TWm; Menu: LongInt): LongInt;
begin
  Result := MenuTitleX(Wm, Menu) - 3;
  if Result + DropBodyW(Wm, Menu) + ShadowPx > Wm.ScreenW then
    Result := Wm.ScreenW - DropBodyW(Wm, Menu) - ShadowPx;
  if Result < 0 then
    Result := 0;
end;

function DropRect(const Wm: TWm): TRect;
var
  X: LongInt;
begin
  if not DropVisible(Wm) then
    Exit(MakeRect(0, 0, 0, 0));
  X := DropBodyX(Wm, Wm.MenuSel);
  Result := MakeRect(X, MenuBarH, X + DropBodyW(Wm, Wm.MenuSel) + ShadowPx,
    MenuBarH + DropBodyH(Wm, Wm.MenuSel) + ShadowPx);
end;

{ Галочка 4x5 у л╕вому пол╕ пункту; на чорному (вибраному) пункт╕ б╕ла. }
procedure DrawCheckMark(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  LineF(F, X, Y + 5, X + 1, Y + 7, not Inverse);
  LineF(F, X + 1, Y + 7, X + 4, Y + 2, not Inverse);
end;

procedure DrawDropdown(var F: TFrame; const Wm: TWm);
var
  M, X, Y, W, H, I, Top: LongInt;
  It: TMenuItem;
begin
  if not DropVisible(Wm) then
    Exit;
  M := Wm.MenuSel;
  X := DropBodyX(Wm, M);
  Y := MenuBarH;
  W := DropBodyW(Wm, M);
  H := DropBodyH(Wm, M);
  FillRect(F, X + ShadowPx, Y + ShadowPx, X + W + ShadowPx, Y + H + ShadowPx, PatBlack);   { т╕нь }
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  for I := 0 to Wm.MenuCount[M] - 1 do
  begin
    It := Wm.MenuItems[M, I];
    Top := Y + 2 + I * MenuItemH;
    if It.Cmd = MiSeparator then
    begin
      HLine(F, X + 3, X + W - 3, Top + MenuItemH div 2, True);
      Continue;
    end;
    if I = Wm.MenuItem then
    begin
      FillRect(F, X + 1, Top, X + W - 1, Top + MenuItemH, PatBlack);
      DrawText(F, X + 6, Top + 1, It.Text, False);
      if It.Hint <> '' then
        DrawText(F, X + W - 6 - TextWidth(It.Hint), Top + 1, It.Hint, False);
    end
    else if It.Cmd = MiDisabled then
    begin
      DrawTextDim(F, X + 6, Top + 1, It.Text);
      if It.Hint <> '' then
        DrawTextDim(F, X + W - 6 - TextWidth(It.Hint), Top + 1, It.Hint);
    end
    else
    begin
      DrawText(F, X + 6, Top + 1, It.Text, True);
      if It.Hint <> '' then
        DrawText(F, X + W - 6 - TextWidth(It.Hint), Top + 1, It.Hint, True);
    end;
    if It.Checked then
      DrawCheckMark(F, X + 2, Top + 1, I = Wm.MenuItem);
  end;
end;

procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
end;

{ Зор╕ "Зерна" у видим╕й частин╕: чим ближче, тим докладн╕ше (крапка, хрестик, назва). }
procedure DrawSeedStars(var F: TFrame; const Wm: TWm; const R: TRect; Z: LongInt; GX0, GY0: Int64;
  CX, CY: LongInt);
var
  Cell: array[0..1] of TStar;
  CellPx, WX0, WY0, WX1, WY1, CXa, CYa, CXb, CYb, X, Y: Int64;
  N, K, SX, SY, Mx, My: LongInt;
  W: Int64;
  Ink: Boolean;
begin
  if Z > 13 then
    Exit;
  Ink := Wm.BgNegative;                 { б╕лим у позитив╕, чорним у негатив╕ }
  CellPx := Int64(1) shl CellShift;
  W := Int64(1) shl Z;
  { св╕тов╕ меж╕ област╕, з запасом на хрестик л╕воруч-вгору й на назву праворуч }
  WX0 := (GX0 + (R.L - CX) - 6) * W;
  WY0 := (GY0 + (R.T - CY) - 6) * W;
  WX1 := (GX0 + (R.R - CX) + 100) * W;
  WY1 := (GY0 + (R.B - CY) + 8) * W;
  CXa := WX0 div CellPx; if WX0 < 0 then Dec(CXa);
  CYa := WY0 div CellPx; if WY0 < 0 then Dec(CYa);
  CXb := WX1 div CellPx; if WX1 < 0 then Dec(CXb);
  CYb := WY1 div CellPx; if WY1 < 0 then Dec(CYb);
  for Y := CYa to CYb do
    for X := CXa to CXb do
    begin
      N := SeedCellStars(X, Y, Cell);
      for K := 0 to N - 1 do
      begin
        SX := CX + LongInt(SarInt64(Cell[K].WX, Z) - GX0);
        SY := CY + LongInt(SarInt64(Cell[K].WY, Z) - GY0);
        FrameSet(F, SX, SY, Ink);
        if Z <= 11 then
        begin
          FrameSet(F, SX - 1, SY, Ink);
          FrameSet(F, SX + 1, SY, Ink);
          FrameSet(F, SX, SY - 1, Ink);
          FrameSet(F, SX, SY + 1, Ink);
        end;
        if Z <= 8 then
        begin
          Mx := SX + 5;
          My := SY - 4;
          DrawText(F, Mx, My, string(Cell[K].Name) + ' ' + Cell[K].Cls, Ink);
        end;
      end;
    end;
end;

{ Фон-галактика: лише те, що потрапля╓ в область малювання, точка за точкою.
  Точка екрана (x, y) це кл╕тинка с╕тки р╕вня Z: GX0 + (x - CX), GY0 + (y - CY). }
procedure DrawGalaxy(var F: TFrame; const Wm: TWm);
var
  I, X, Y, CX, CY, Z: LongInt;
  GX0, GY0: Int64;
  R: TRect;
  Lit: Boolean;
  Rects: TRegion;
begin
  CX := Wm.ScreenW div 2;
  CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  Z := WmZoomEff(Wm);
  GX0 := SarInt64(Wm.CamX, Z);
  GY0 := SarInt64(Wm.CamY, Z);
  if F.ClipOn then
    Rects := F.Clip
  else
  begin
    SetLength(Rects, 1);
    Rects[0] := MakeRect(0, 0, FrameW(F), FrameH(F));
  end;
  for I := 0 to High(Rects) do
  begin
    R := Rects[I];
    if R.L < 0 then R.L := 0;
    if R.T < 0 then R.T := 0;
    if R.R > FrameW(F) then R.R := FrameW(F);
    if R.B > FrameH(F) then R.B := FrameH(F);
    for Y := R.T to R.B - 1 do
      for X := R.L to R.R - 1 do
      begin
        Lit := GalaxyLitAt(GX0 + (X - CX), GY0 + (Y - CY), Z);
        if Wm.BgNegative then
          FrameSetFast(F, X, Y, Lit)
        else
          FrameSetFast(F, X, Y, not Lit);
      end;
    DrawSeedStars(F, Wm, R, Z, GX0, GY0, CX, CY);
  end;
end;

{ Орнамент SENS (vy_ornament): трит 0 чорний, 1 червоний (на чорно-б╕лому екран╕ шах╕вниця), 2 б╕лий.
  Один п╕ксель орнаменту це одна точка екрана на домашньому р╕вн╕ масштабу; р╕вн╕ дал╕ й ближче
  масштабують степенями дв╕йки. Орнамент в╕дбива╓ться в╕д кра╖в ╕ заповню╓ всю площину. }
procedure DrawOrnament(var F: TFrame; const Wm: TWm);
const
  HomeZ = 10;
var
  I, X, Y, CX, CY, Z, T: LongInt;
  GX0, GY0, OX, OY: Int64;
  R: TRect;
  Lit: Boolean;
  Rects: TRegion;
begin
  CX := Wm.ScreenW div 2;
  CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  Z := WmZoomEff(Wm);
  GX0 := SarInt64(Wm.CamX, Z);
  GY0 := SarInt64(Wm.CamY, Z);
  if F.ClipOn then
    Rects := F.Clip
  else
  begin
    SetLength(Rects, 1);
    Rects[0] := MakeRect(0, 0, FrameW(F), FrameH(F));
  end;
  for I := 0 to High(Rects) do
  begin
    R := Rects[I];
    if R.L < 0 then R.L := 0;
    if R.T < 0 then R.T := 0;
    if R.R > FrameW(F) then R.R := FrameW(F);
    if R.B > FrameH(F) then R.B := FrameH(F);
    for Y := R.T to R.B - 1 do
      for X := R.L to R.R - 1 do
      begin
        OX := GX0 + (X - CX);
        OY := GY0 + (Y - CY);
        if Z >= HomeZ then
        begin
          OX := OX shl (Z - HomeZ);
          OY := OY shl (Z - HomeZ);
        end
        else
        begin
          OX := SarInt64(OX, HomeZ - Z);
          OY := SarInt64(OY, HomeZ - Z);
        end;
        T := OrnamentTritWorld(OX, OY);
        Lit := (T = OrnWhite) or ((T = OrnRed) and (((X + Y) and 1) = 1));
        if Wm.BgNegative then
          FrameSetFast(F, X, Y, Lit)
        else
          FrameSetFast(F, X, Y, not Lit);
      end;
  end;
end;

const
  IconCellW = 84;             { п╕дпис з рамкою не виходить за кл╕тинку }
  IconCellH = 48;

{ Початкове м╕сце: колонка б╕ля правого краю. }
procedure WmIconsHome(var Wm: TWm);
var
  I, Rows: LongInt;
begin
  Rows := (Wm.ScreenH - DockH - MenuBarH - 8) div IconCellH;   { ск╕льки вм╕ща╓ться в стовпчик }
  if Rows < 1 then
    Rows := 1;
  for I := 0 to IconCount - 1 do
  begin
    Wm.IconX[I] := Wm.ScreenW - IconCellW - 4 - (I div Rows) * IconCellW;
    Wm.IconY[I] := MenuBarH + 8 + (I mod Rows) * IconCellH;
  end;
end;

function WmIconRect(const Wm: TWm; I: LongInt): TRect;
var
  X0, Y0: LongInt;
begin
  X0 := Wm.IconX[I] - Wm.ViewX;      { ╕конки ╖дуть разом з╕ столом }
  Y0 := Wm.IconY[I] - Wm.ViewY;
  Result := MakeRect(X0, Y0, X0 + IconCellW, Y0 + IconCellH - 2);
end;

procedure WmDeskPackagesLoad(var Wm: TWm; Fs: TFs; const Root: string);
begin
  DeskPackagesLoad(Fs, Root, Wm.DeskPackages);
  Wm.DeskPackageSel := -1;
  Wm.DeskPackageOpenIndex := -1;
end;

function DeskPackageSlot(const Wm: TWm; Index: LongInt): LongInt;
var
  I, Slot: LongInt;
begin
  Result := -1;
  if (Index < 0) or (Index >= Wm.DeskPackages.Count) then
    Exit;
  Slot := 0;
  for I := 0 to Index do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    begin
      if I = Index then
        Exit(Slot);
      Inc(Slot);
    end;
end;

function WmDeskPackageRect(const Wm: TWm; I: LongInt): TRect;
var
  Slot, Rows, X0, Y0: LongInt;
begin
  Result := MakeRect(0, 0, 0, 0);
  Slot := DeskPackageSlot(Wm, I);
  if Slot < 0 then
    Exit;
  Rows := (Wm.ScreenH - DockH - MenuBarH - 8) div IconCellH;
  if Rows < 1 then
    Rows := 1;
  X0 := 4 + (Slot div Rows) * IconCellW - Wm.ViewX;
  Y0 := MenuBarH + 8 + (Slot mod Rows) * IconCellH - Wm.ViewY;
  Result := MakeRect(X0, Y0, X0 + IconCellW, Y0 + IconCellH - 2);
end;

function WmDeskPackageAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if (not Wm.IconsShown) or (Y < MenuBarH) or (Y >= Wm.ScreenH - DockH) then
    Exit;
  if WmTopAt(Wm, X, Y) >= 0 then
    Exit;
  for I := 0 to Wm.DeskPackages.Count - 1 do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) and
       RectContains(WmDeskPackageRect(Wm, I), X, Y) then
      Exit(I);
end;

procedure WmDeskPackageSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
begin
  if (I < 0) or (I >= Wm.DeskPackages.Count) or
     not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    I := -1;
  if I = Wm.DeskPackageSel then
    Exit;
  if Wm.DeskPackageSel >= 0 then
    RgnAddRect(Damage, WmDeskPackageRect(Wm, Wm.DeskPackageSel));
  Wm.DeskPackageSel := I;
  if I >= 0 then
    RgnAddRect(Damage, WmDeskPackageRect(Wm, I));
end;

function DeskPackageUtf8Short(const S: string; MaxBytes: LongInt): string;
var
  N: LongInt;
begin
  if Length(S) <= MaxBytes then
    Exit(S);
  N := MaxBytes;
  while (N > 0) and ((Ord(S[N + 1]) and $C0) = $80) do
    Dec(N);
  Result := Copy(S, 1, N);
end;

procedure WmDeskPackageOpen(var Wm: TWm; I: LongInt; var Damage: TRegion);
var
  Existing, M, J, W, H, X, Y, Kind, Cmd: LongInt;
  P: TDeskPackage;
  WinTitle, LabelText: string;
begin
  if (I < 0) or (I >= Wm.DeskPackages.Count) then
    Exit;
  if not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    Exit;
  Existing := WmFindApp(Wm, AppDeskPackage);
  if (Existing >= 0) and (Wm.DeskPackageOpenIndex = I) then
  begin
    WmRaiseApp(Wm, AppDeskPackage, Damage);
    Exit;
  end;
  if Existing >= 0 then
    WmCloseApp(Wm, AppDeskPackage, Damage);

  P := Wm.DeskPackages.Items[I];
  FillChar(Wm.Apps[AppDeskPackage], SizeOf(Wm.Apps[AppDeskPackage]), 0);
  WmAppSetName(Wm, AppDeskPackage, DeskPackageUtf8Short(P.Card.Title, 31));
  for M := 0 to P.Card.MenuCount - 1 do
  begin
    WmAppSetMenuName(Wm, AppDeskPackage, M, P.Card.Menu[M].Title);
    for J := 0 to P.Card.Menu[M].Count - 1 do
    begin
      if P.Card.Menu[M].Items[J].Separator then
        Cmd := MiSeparator
      else if P.Card.Menu[M].Items[J].Command = 'window.close' then
        Cmd := cmClose
      else
        Cmd := MiDisabled; { команди програми потребують виконавця WASM }
      WmAppAddItem(Wm, AppDeskPackage, M, P.Card.Menu[M].Items[J].Text,
        P.Card.Menu[M].Items[J].Hint, Cmd);
    end;
  end;

  W := 240;
  H := 144;
  WinTitle := P.Card.Title;
  if P.Card.WinCount > 0 then
  begin
    W := P.Card.Win[0].W;
    H := P.Card.Win[0].H;
    if P.Card.Win[0].Title <> '' then
      WinTitle := P.Card.Win[0].Title;
  end;
  if W < 96 then W := 96;
  if H < 96 then H := 96;
  DlgInit(Wm.DeskPackageDlg);
  Wm.DeskPackageDlg.CancelCmd := 1;
  DlgLabel(Wm.DeskPackageDlg, 8, 6, #$F0#$C1#$CB#$C5#$D4': ' + P.Card.Id);
  DlgLabel(Wm.DeskPackageDlg, 8, 18, #$F7#$C5#$D2#$D3#$A6#$D1': ' + P.Card.Version);
  DlgLabel(Wm.DeskPackageDlg, 8, 30, #$EC#$A6#$C3#$C5#$CE#$DA#$A6#$D1': ' + P.Card.Licence);
  if P.Card.Run = '' then
    LabelText := #$F7#$C9#$CB#$CF#$CE#$C1#$D7#$DE#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1' '#$DD#$C5' '#$CE#$C5#$CD#$C1#$A4'.'
  else
    LabelText := #$FA#$C1#$D0#$D5#$D3#$CB' '#$CF#$DE#$A6#$CB#$D5#$A4' '#$CE#$C1' WASM-'#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C5#$C3#$D8'.';
  DlgLabel(Wm.DeskPackageDlg, 8, 42, LabelText);
  DlgLabel(Wm.DeskPackageDlg, 8, 54, #$F0#$D5#$CE#$CB#$D4#$C9' '#$CD#$C5#$CE#$C0' '#$CF#$D0#$C9#$D3#$C1#$CE#$A6' '#$CB#$C1#$D2#$D4#$CB#$CF#$C0' '#$D0#$C1#$CB#$C5#$D4#$C1'.');
  DlgButton(Wm.DeskPackageDlg, 8, H - 22, 72, #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', 1, True);
  X := (Wm.ScreenW - W - 2) div 2;
  Y := (Wm.ScreenH - TitleH - H - 1) div 2;
  if X < 0 then X := 0;
  if Y < MenuBarH then Y := MenuBarH;
  Kind := 7;
  if (P.Card.WinCount > 0) and P.Card.Win[0].Resize then
    Kind := 10;
  if Kind = 10 then
  begin
    if WmAdd(Wm, X, Y, W + 2, TitleH + H + 1, Kind, WinTitle, AppDeskPackage) then
      Wm.Win[Wm.Count - 1].Dlg := @Wm.DeskPackageDlg
    else
      Exit;
  end
  else if not WmAddDialog(Wm, X, Y, W, H, @Wm.DeskPackageDlg, WinTitle, AppDeskPackage) then
    Exit;
  Wm.DeskPackageOpenIndex := I;
  WmMenuReload(Wm);
  RgnAddRect(Damage, MakeRect(X, Y, X + W + 4, Y + TitleH + H + 3));
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, MenuBarH));
end;

procedure WmDeskPackageTake(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.DeskPackageOpenIndex < 0 then
    Exit;
  if WmFindApp(Wm, AppDeskPackage) < 0 then
  begin
    Wm.DeskPackageOpenIndex := -1;  { в╕кно закрили кнопкою заголовка або системною командою }
    DlgInit(Wm.DeskPackageDlg);
    Exit;
  end;
  if DlgTakeResult(Wm.DeskPackageDlg) = 1 then
  begin
    WmCloseApp(Wm, AppDeskPackage, Damage);
    Wm.DeskPackageOpenIndex := -1;
    WmMenuReload(Wm);
  end;
end;

function WmIconAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if (not Wm.IconsShown) or (Y < MenuBarH) or (Y >= Wm.ScreenH - DockH) then
    Exit;
  if WmTopAt(Wm, X, Y) >= 0 then
    Exit;
  for I := 0 to IconCount - 1 do
    if RectContains(WmIconRect(Wm, I), X, Y) then
      Exit(I);
end;

procedure WmIconSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
begin
  if I = Wm.IconSel then
    Exit;
  if Wm.IconSel >= 0 then
    RgnAddRect(Damage, WmIconRect(Wm, Wm.IconSel));
  Wm.IconSel := I;
  if I >= 0 then
    RgnAddRect(Damage, WmIconRect(Wm, I));
end;

{ М╕сце ╕конок ╕з налаштувань (за потреби втиска╓ться в екран). }
procedure WmIconsRestore(var Wm: TWm);
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if (IconSavedX[I] >= 0) and (IconSavedY[I] >= 0) then
    begin
      Wm.IconX[I] := IconSavedX[I];
      Wm.IconY[I] := IconSavedY[I];
      if Wm.IconX[I] > Wm.ScreenW - IconCellW then Wm.IconX[I] := Wm.ScreenW - IconCellW;
      if Wm.IconY[I] > Wm.ScreenH - DockH - IconCellH + 2 then
        Wm.IconY[I] := Wm.ScreenH - DockH - IconCellH + 2;
      if Wm.IconY[I] < MenuBarH then Wm.IconY[I] := MenuBarH;
    end;
end;

procedure WmIconsStore(var Wm: TWm);
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
  begin
    IconSavedX[I] := Wm.IconX[I] - Wm.ViewX;
    IconSavedY[I] := Wm.IconY[I] - Wm.ViewY;
  end;
end;

{ Чи кл╕тинка (X, Y) на екран╕ перекрива╓ ╕ншу ╕конку (кр╕м Skip). }
function IconOverlaps(const Wm: TWm; Skip, X, Y: LongInt): Boolean;
var
  I, PackageIndex: LongInt;
  R, PackageRect: TRect;
begin
  Result := False;
  for I := 0 to IconCount - 1 do
    if I <> Skip then
    begin
      R := WmIconRect(Wm, I);
      if (X < R.R) and (X + IconCellW > R.L) and (Y < R.B + 2) and (Y + IconCellH > R.T) then
        Exit(True);
    end;

  for PackageIndex := 0 to Wm.DeskPackages.Count - 1 do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[PackageIndex]) then
    begin
      PackageRect := WmDeskPackageRect(Wm, PackageIndex);
      if (X < PackageRect.R) and (X + IconCellW > PackageRect.L) and
         (Y < PackageRect.B + 2) and (Y + IconCellH > PackageRect.T) then
        Exit(True);
    end;

end;

{ В╕дпускання: якщо м╕сце зайняте, шука╓мо найближче в╕льне, обходячи сп╕раллю в╕д точки
  в╕дпускання; сама ╕конка в перев╕рц╕ не бере участ╕. В╕льного нема╓: ╕конка верта╓ться. }
procedure WmIconDrop(var Wm: TWm; var Damage: TRegion);
const
  HInc = 6;
  VInc = 4;
var
  I, R, DX, DY, BX, BY, SX, SY, D, BestD, MaxX, MaxY: LongInt;
  Found: Boolean;
begin
  I := Wm.IconSel;
  Wm.IconDrag := False;
  if (not Wm.IconMoved) or (I < 0) then
    Exit;
  Wm.IconMoved := False;
  Wm.IconsDirty := True;
  SX := Wm.IconX[I] - Wm.ViewX;
  SY := Wm.IconY[I] - Wm.ViewY;
  MaxX := Wm.ScreenW - IconCellW;
  MaxY := Wm.ScreenH - DockH - IconCellH + 2;
  Found := False;
  BX := 0;
  BY := 0;
  BestD := 0;
  for R := 0 to 60 do
  begin
    for DX := -R to R do
      for DY := -R to R do
        if (Abs(DX) = R) or (Abs(DY) = R) then
          if (SX + DX * HInc >= 0) and (SX + DX * HInc <= MaxX) and
             (SY + DY * VInc >= MenuBarH) and (SY + DY * VInc <= MaxY) and
             (not IconOverlaps(Wm, I, SX + DX * HInc, SY + DY * VInc)) then
          begin
            D := DX * DX * HInc * HInc + DY * DY * VInc * VInc;
            if (not Found) or (D < BestD) then
            begin
              Found := True;
              BestD := D;
              BX := SX + DX * HInc;
              BY := SY + DY * VInc;
            end;
          end;
    if Found then
      Break;      { ближч╕ к╕льця вже перев╕рен╕ }
  end;
  RgnAddRect(Damage, WmIconRect(Wm, I));
  if Found then
  begin
    Wm.IconX[I] := BX + Wm.ViewX;
    Wm.IconY[I] := BY + Wm.ViewY;
  end
  else
  begin
    Wm.IconX[I] := Wm.IconOX;
    Wm.IconY[I] := Wm.IconOY;
  end;
  RgnAddRect(Damage, WmIconRect(Wm, I));
end;

{ ╤конки програм: значок, п╕д ним п╕дпис. Вибрана ╕конка в ╕нверс╕╖, як у першого Mac. }
procedure DrawDeskIcons(var F: TFrame; const Wm: TWm);
var
  I, X, Y, W: LongInt;
  R: TRect;
  T: string;
  Sel: Boolean;
begin
  if not Wm.IconsShown then
    Exit;
  for I := 0 to IconCount - 1 do
  begin
    R := WmIconRect(Wm, I);
    Sel := I = Wm.IconSel;
    X := (R.L + R.R) div 2 - IconSize div 2;
    Y := R.T;
    DrawIcon(F, X, Y, I, Sel);
    T := FitText(IconName(I), R.R - R.L - 8);
    W := TextWidth(T);
    X := (R.L + R.R) div 2 - W div 2;
    Y := R.T + IconSize + 3;
    if Sel then
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatBlack);
      DrawText(F, X, Y, T, False);
    end
    else
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatWhite);
      DrawText(F, X, Y, T, True);
    end;
  end;
end;

procedure DrawDeskPackages(var F: TFrame; const Wm: TWm);
var
  I, X, Y, W: LongInt;
  R: TRect;
  T: string;
  Sel: Boolean;
begin
  if not Wm.IconsShown then
    Exit;
  for I := 0 to Wm.DeskPackages.Count - 1 do
  begin
    if not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
      Continue;
    R := WmDeskPackageRect(Wm, I);
    if (R.R <= 0) or (R.B <= MenuBarH) or
       (R.L >= FrameW(F)) or (R.T >= FrameH(F)) then
      Continue;
    Sel := I = Wm.DeskPackageSel;
    X := (R.L + R.R) div 2 - DeskPackageIconSize div 2;
    Y := R.T;
    DeskPackageDrawIcon(F, Wm.DeskPackages.Items[I], X, Y, Sel);
    T := FitText(Wm.DeskPackages.Items[I].Card.Title, R.R - R.L - 8);
    W := TextWidth(T);
    X := (R.L + R.R) div 2 - W div 2;
    Y := R.T + DeskPackageIconSize + 3;
    if Sel then
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatBlack);
      DrawText(F, X, Y, T, False);
    end
    else
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatWhite);
      DrawText(F, X, Y, T, True);
    end;
  end;
end;

procedure DrawDesktop(var F: TFrame; const Wm: TWm);
var
  I, W, XT, XR: LongInt;
  T: string;
begin
  if Wm.BgMode = bgGalaxy then
    DrawGalaxy(F, Wm)
  else if Wm.BgMode = bgOrnament then
    DrawOrnament(F, Wm)
  else if Wm.BgMode = bgCalm then
    FillRect(F, 0, 0, FrameW(F), FrameH(F), CalmPattern)
  else
    FillRect(F, 0, 0, FrameW(F), FrameH(F), DeskPattern);
  DrawDeskIcons(F, Wm);
  DrawDeskPackages(F, Wm);
  if Wm.EggGarden then
    EggDrawGarden(F, MenuBarH);   { на стол╕, п╕д в╕кнами: не заважа╓ }
  FillRect(F, 0, 0, FrameW(F), 10, PatWhite);
  HLine(F, 0, FrameW(F), 10, True);
  DrawCherry(F, 3, 0);
  if Wm.MenuName[0] <> '' then
  begin
    { назви меню текстом }
    for I := 0 to MenuTitleCount(Wm) - 1 do
    begin
      XT := MenuTitleX(Wm, I);
      W := TextWidth(Wm.MenuName[I]);
      if I = Wm.MenuSel then
      begin
        FillRect(F, XT - 3, 0, XT + W + 3, 10, PatBlack);   { вибраний заголовок: ╕нверс╕я }
        DrawText(F, XT, 1, Wm.MenuName[I], False);
      end
      else
        DrawText(F, XT, 1, Wm.MenuName[I], True);
    end;
  end
  else
    for I := 0 to DashTitles - 1 do
      if I = Wm.MenuSel then
      begin
        { вибраний заголовок: ╕нверс╕я }
        FillRect(F, 16 + I * 16, 1, 32 + I * 16, 9, PatBlack);
        HLine(F, 18 + I * 16, 18 + I * 16 + 12, 4, False);
      end
      else
        HLine(F, 18 + I * 16, 18 + I * 16 + 12, 4, True);
  { розгорнуте активне в╕кно в╕дда╓ назву й кнопки у стр╕чку меню }
  if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
  begin
    if Wm.Win[Wm.Count - 1].Title <> '' then
    begin
      T := FitText(Wm.Win[Wm.Count - 1].Title, 110);
      DrawText(F, FrameW(F) - 31 - TextWidth(T), 1, T, True);
    end
    else
      HLine(F, FrameW(F) - 50, FrameW(F) - 30, 4, True);
    DrawButtons(F, FrameW(F) - 3, 2);
  end;
  { ╕ндикатор розкладки: праворуч у стр╕чц╕, л╕в╕ше назви розгорнутого в╕кна }
  XR := FrameW(F) - 5;
  if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
  begin
    XR := FrameW(F) - 36;
    if Wm.Win[Wm.Count - 1].Title <> '' then
      XR := XR - TextWidth(FitText(Wm.Win[Wm.Count - 1].Title, 110)) - 6;
  end;
  if DockHasInfo(Wm) then
    Exit;
  if DockLayoutShow then
  begin
    T := LayoutName(LayoutCur);
    DrawText(F, XR - TextWidth(T), 1, T, True);
    XR := XR - TextWidth(T) - 8;
  end;
  if Wm.ClockText <> '' then
    DrawText(F, XR - TextWidth(string(Wm.ClockText)), 1, string(Wm.ClockText), True);
end;

procedure DrawDock(var F: TFrame; const Wm: TWm);
var
  Y0, Slot, Idx, X, Act, P: LongInt;
  LX, LW, CX, CW: LongInt;
  L: string;
begin
  Y0 := Wm.ScreenH - DockH;
  FillRect(F, 0, Y0, Wm.ScreenW, Wm.ScreenH, PatWhite);
  HLine(F, 0, Wm.ScreenW, Y0, True);
  if DockHasInfo(Wm) then
  begin
    DockInfoLayout(Wm, LX, LW, CX, CW);
    if LW > 0 then
      DrawText(F, LX, Y0 + 3, LayoutName(LayoutCur), True);
    if CW > 0 then
      DrawText(F, CX, Y0 + 3, string(Wm.ClockText), True);
  end;
  Act := ActiveTop(Wm);
  for Slot := 0 to Wm.Count - 1 do
  begin
    X := 4 + Slot * DockPitch;
    if X + DockTileW > DockTilesRight(Wm) then
      Break;   { на кадр╕ вм╕ща╓ться лише частина плиток }
    Idx := DockWindowAt(Wm, Slot);
    FrameRect(F, X, Y0 + 2, X + DockTileW, Y0 + 12, True);
    if Wm.Win[Idx].Minimized then
      FillRect(F, X + 1, Y0 + 3, X + DockTileW - 1, Y0 + 11, PatGray50)
    else if Idx = Act then
      FillRect(F, X + 1, Y0 + 3, X + DockTileW - 1, Y0 + 11, PatBlack);
    if Wm.Win[Idx].Title <> '' then
    begin
      { перша л╕тера назви посередин╕ плитки }
      P := 1;
      NextCodePoint(Wm.Win[Idx].Title, P);
      L := Copy(Wm.Win[Idx].Title, 1, P - 1);
      if Wm.Win[Idx].Minimized then
        FillRect(F, X + 3, Y0 + 3, X + DockTileW - 3, Y0 + 11, PatWhite);
      DrawText(F, X + (DockTileW - TextWidth(L)) div 2, Y0 + 3, L, Idx <> Act);
    end
    else if (not Wm.Win[Idx].Minimized) and (Idx <> Act) then
      HLine(F, X + 3, X + DockTileW - 3, Y0 + 7, True);
  end;
end;

procedure PaintLayers(const Wm: TWm; var F: TFrame; const Damage: TRegion);
var
  Covered, V, T, Parts: TRegion;
  I, K, M: LongInt;
begin
  SetLength(Covered, 0);
  F.ClipOn := True;
  for I := Wm.Count - 1 downto 0 do
  begin
    if Wm.Win[I].Minimized then
      Continue;
    WinFootprint(Wm.Win[I], Parts);
    { V = Damage  сл╕д в╕кна; частини сл╕ду не перетинаються }
    SetLength(V, 0);
    for K := 0 to High(Parts) do
    begin
      T := Copy(Damage, 0, Length(Damage));
      RgnIntersectRect(T, Parts[K]);
      for M := 0 to High(T) do
      begin
        SetLength(V, Length(V) + 1);
        V[High(V)] := T[M];
      end;
    end;
    RgnSubtractRegion(V, Covered);
    RgnSubtractRect(V, MenuBarRect(Wm));    { стр╕чка меню лежить над в╕кнами, що зсунулись угору (ADR 0020) }
    if Length(V) > 0 then
    begin
      F.Clip := V;
      DrawWindow(F, Wm.Win[I], I = KeyTop(Wm));
    end;
    for K := 0 to High(Parts) do
    begin
      SetLength(T, 0);
      RgnAddRect(T, Parts[K]);
      RgnSubtractRect(T, MenuBarRect(Wm));
      for M := 0 to High(T) do
        RgnAddRect(Covered, T[M]);
    end;
  end;
  V := Copy(Damage, 0, Length(Damage));
  RgnSubtractRegion(V, Covered);
  if Length(V) > 0 then
  begin
    F.Clip := V;
    DrawDesktop(F, Wm);
  end;
  F.ClipOn := False;
  SetLength(F.Clip, 0);
end;

{ Док лежить над ус╕м: решту малю╓мо поза ним, сам док окремо. }
{ К╕нець вуса Dir в╕д носика CX, CY. }
procedure StarTip(CX, CY, Dir: LongInt; out TX, TY: LongInt);
begin
  TX := CX + StarTipDX[Dir];
  TY := CY + StarTipDY[Dir];
end;

{ Вигнутий вус: квадратична крива ц╕лими числами. Б╕ла облям╕вка в╕дд╕ля╓ його
  в╕д с╕рого столу; вибраний вус товщий. }
procedure DrawWhisker(var F: TFrame; CX, CY, TX, TY: LongInt; Bold: Boolean);
const
  N = 8;
var
  K, Pass, SX, SY, MX, MY, X, Y, PX, PY, Side: LongInt;
begin
  if TX > CX then Side := 1 else Side := -1;
  SX := CX + Side * 5;
  SY := CY + (TY - CY) div 8;
  MX := CX + (TX - CX) * 55 div 100;
  MY := CY + (TY - CY) * 3 div 4 - 8;
  for Pass := 0 to 1 do
  begin
    PX := SX;
    PY := SY;
    for K := 1 to N do
    begin
      X := (SX * (N - K) * (N - K) + 2 * MX * K * (N - K) + TX * K * K) div (N * N);
      Y := (SY * (N - K) * (N - K) + 2 * MY * K * (N - K) + TY * K * K) div (N * N);
      if Pass = 0 then
      begin
        LineF(F, PX, PY - 1, X, Y - 1, False);
        LineF(F, PX, PY + 1, X, Y + 1, False);
        if Bold then LineF(F, PX, PY + 2, X, Y + 2, False);
      end
      else
      begin
        LineF(F, PX, PY, X, Y, True);
        if Bold then LineF(F, PX, PY + 1, X, Y + 1, True);
      end;
      PX := X;
      PY := Y;
    end;
  end;
end;

procedure DrawNose(var F: TFrame; CX, CY: LongInt);
var
  R: LongInt;
begin
  FillRect(F, CX - 5, CY - 4, CX + 6, CY + 5, PatWhite);
  for R := 0 to 4 do
    HLine(F, CX - 4 + R, CX + 5 - R, CY - 2 + R, True);
end;

{ Котяче око: щ╕линна з╕ниця, а п╕д вказ╕вником з╕ниця кругла й широка. }
procedure DrawEye(var F: TFrame; CX, CY: LongInt; Wide: Boolean);
const
  Slit: array[0..8] of string = (
    '....#####....',
    '..##..#..##..',
    '.#...###...#.',
    '#....###....#',
    '#....###....#',
    '#....###....#',
    '.#...###...#.',
    '..##..#..##..',
    '....#####....');
  Round_: array[0..8] of string = (
    '....#####....',
    '..#########..',
    '.##########..',
    '###..########',
    '###..########',
    '#############',
    '.###########.',
    '..#########..',
    '....#####....');
var
  R, C, X0, Y0, A, B: LongInt;
  Row: string;
begin
  X0 := CX - 6;
  Y0 := CY - 4;
  for R := 0 to 8 do
  begin
    if Wide then Row := Round_[R] else Row := Slit[R];
    { б╕ле тло по контуру ока, щоб воно не зливалося з в╕зерунком столу }
    A := Pos('#', Slit[R]);
    B := Length(Slit[R]);
    while Slit[R][B] <> '#' do Dec(B);
    FillRect(F, X0 + A - 2, Y0 + R - 1, X0 + B + 1, Y0 + R + 2, PatWhite);
  end;
  for R := 0 to 8 do
  begin
    if Wide then Row := Round_[R] else Row := Slit[R];
    for C := 1 to Length(Row) do
      if Row[C] = '#' then
        HLine(F, X0 + C - 1, X0 + C, Y0 + R, True);
  end;
end;

procedure DrawStar(var F: TFrame; const Wm: TWm);
var
  L, K, N, TX, TY, W, X1, Y1, X2, Y2: LongInt;
  It: TStarItem;
  Selected: Boolean;
begin
  if not Wm.StarOpen then
    Exit;
  { Видно лише вуса поточного р╕вня: попередн╕ т╕льки заважали б читати. }
  L := Wm.StarLevel;
  N := StarItemCount(Wm.StarMenu[L]);
  for K := 0 to N - 1 do
  begin
    It := StarItem(Wm.StarMenu[L], K);
    StarTip(Wm.StarCX[L], Wm.StarCY[L], It.Dir, TX, TY);
    Selected := Wm.StarSel[L] = K;
    DrawWhisker(F, Wm.StarCX[L], Wm.StarCY[L], TX, TY, Selected);
    W := TextWidth(It.Text) + 8;
    if TX > Wm.StarCX[L] then X1 := TX else X1 := TX - W;
    Y1 := TY - 7;
    X2 := X1 + W;
    Y2 := Y1 + 13;
    if X1 < 0 then begin X2 := X2 - X1; X1 := 0; end;
    if X2 >= Wm.ScreenW then begin X1 := X1 - (X2 - Wm.ScreenW + 1); X2 := Wm.ScreenW - 1; end;
    if Y1 < MenuBarH then begin Y2 := Y2 + MenuBarH - Y1; Y1 := MenuBarH; end;
    if Selected then
    begin
      FillRect(F, X1, Y1, X2, Y2, PatBlack);
      DrawText(F, X1 + 4, Y1 + 3, It.Text, False);
    end
    else
    begin
      FillRect(F, X1, Y1, X2, Y2, PatWhite);
      DrawText(F, X1 + 4, Y1 + 3, It.Text, True);
    end;
  end;
  DrawNose(F, Wm.StarCX[L], Wm.StarCY[L]);
  if L = 0 then
  begin
    DrawEye(F, Wm.StarCX[0] - StarEyeDX, Wm.StarCY[0] + StarEyeDY, Wm.StarEyeOn = seLeft);
    DrawEye(F, Wm.StarCX[0] + StarEyeDX, Wm.StarCY[0] + StarEyeDY, Wm.StarEyeOn = seRight);
  end;
end;

procedure PaintBase(const Wm: TWm; var F: TFrame; const Damage: TRegion);
var
  Rest, InDock, InDrop: TRegion;
begin
  Rest := Copy(Damage, 0, Length(Damage));
  if Wm.DockOpen then
    RgnSubtractRect(Rest, DockRect(Wm));
  PaintLayers(Wm, F, Rest);
  if DropVisible(Wm) then
  begin
    { випадаючий список лежить над в╕кнами, але п╕д доком }
    InDrop := Copy(Rest, 0, Length(Rest));
    RgnIntersectRect(InDrop, DropRect(Wm));
    if Length(InDrop) > 0 then
    begin
      F.ClipOn := True;
      F.Clip := InDrop;
      DrawDropdown(F, Wm);
      F.ClipOn := False;
      SetLength(F.Clip, 0);
    end;
  end;
  if not Wm.DockOpen then
    Exit;
  InDock := Copy(Damage, 0, Length(Damage));
  RgnIntersectRect(InDock, DockRect(Wm));
  if Length(InDock) > 0 then
  begin
    F.ClipOn := True;
    F.Clip := InDock;
    DrawDock(F, Wm);
    F.ClipOn := False;
    SetLength(F.Clip, 0);
  end;
end;

procedure WmPaint(const Wm: TWm; var F: TFrame; const Damage: TRegion);
var
  InStar: TRegion;
begin
  PaintBase(Wm, F, Damage);
  if Wm.Egg.Kind <> eeNone then
  begin
    F.ClipOn := True;
    F.Clip := Copy(Damage, 0, Length(Damage));
    EggDraw(F, Wm.Egg, MenuBarH);
    F.ClipOn := False;
    SetLength(F.Clip, 0);
  end;
  if not Wm.StarOpen then
    Exit;
  InStar := Copy(Damage, 0, Length(Damage));
  F.ClipOn := True;
  F.Clip := InStar;
  DrawStar(F, Wm);
  F.ClipOn := False;
  SetLength(F.Clip, 0);
end;

procedure WmDedicationOpen(var Wm: TWm; var Damage: TRegion);
begin
  if RaiseIfOpen(Wm, Wm.DedicationId, Damage) then
    Exit;
  DlgInit(Wm.DedicationDlg);
  Wm.DedicationDlg.CancelCmd := 1;
  DlgLabel(Wm.DedicationDlg, 8, 8, #$F0#$D2#$C9#$D3#$D7#$D1#$DE#$D5#$A4#$D4#$D8#$D3#$D1' '#$CD#$CF#$A7#$CA'');
  DlgLabel(Wm.DedicationDlg, 8, 20, #$D5#$CC#$C0#$C2#$CC#$C5#$CE#$A6#$CA' '#$CB#$A6#$DB#$C3#$A6'');
  DlgLabel(Wm.DedicationDlg, 8, 32, #$FB#$CF#$CB#$CF#$CC#$C1#$C4#$C3#$A6'.');
  DlgButton(Wm.DedicationDlg, 68, 52, 72, #$E7#$C1#$D2#$C1#$DA#$C4'', 1, True);
  OpenDlgWindow(Wm, 208, 74, @Wm.DedicationDlg, #$F0#$D2#$C9#$D3#$D7#$D1#$D4#$C1' '#$FB#$CF#$CB#$CF#$CC#$C1#$C4#$C3#$A6'',
    Wm.DedicationId, Damage);
end;

procedure WmDedicationTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.DedicationId);
  if I < 0 then
  begin
    Wm.DedicationId := 0;
    Exit;
  end;
  if DlgTakeResult(Wm.DedicationDlg) >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.DedicationId := 0;
  end;
end;

procedure WmWishOpen(var Wm: TWm; var Damage: TRegion);
const
  WishCount = 5;
  Wishes: array[0..WishCount - 1, 0..1] of string = (
    (#$ED#$D5#$D2'. '#$F5#$D3#$C5' '#$D7#$C9#$CA#$C4#$C5',', #$CB#$D2#$CF#$CB' '#$DA#$C1' '#$CB#$D2#$CF#$CB#$CF#$CD'.'),
    (#$F7#$C9#$D0#$C9#$CA' '#$D7#$CF#$C4#$C9'', #$A6' '#$D0#$CF#$D4#$D1#$C7#$CE#$C9#$D3#$D1'.'),
    (#$E7#$CC#$D1#$CE#$D8' '#$D5' '#$C4#$C1#$CC#$C5#$DE#$A6#$CE#$D8':', #$CF#$DE#$C1#$CD' '#$D4#$D2#$C5#$C2#$C1' '#$D3#$D0#$CF#$DE#$C9#$D4#$C9'.'),
    (#$FA#$D2#$CF#$C2#$CC#$C5#$CE#$CF' '#$D7#$D6#$C5' '#$C2#$C1#$C7#$C1#$D4#$CF'.', #$ED#$CF#$D6#$CE#$C1' '#$CA' '#$D0#$C5#$D2#$C5#$D0#$CF#$DE#$C9#$D4#$C9'.'),
    (#$F0#$CF#$C7#$CC#$C1#$C4#$D8' '#$CB#$CF#$C7#$CF#$D3#$D8'', #$D0#$D5#$C8#$CE#$C1#$D3#$D4#$CF#$C7#$CF'.'));
var
  K: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.WishId, Damage) then
    Exit;
  K := Wm.WishNext mod WishCount;
  Wm.WishNext := K + 1;
  DlgInit(Wm.WishDlg);
  Wm.WishDlg.CancelCmd := 1;
  DlgLabel(Wm.WishDlg, 8, 10, Wishes[K, 0]);
  DlgLabel(Wm.WishDlg, 8, 24, Wishes[K, 1]);
  DlgButton(Wm.WishDlg, 68, 44, 72, #$ED#$D5#$D2'', 1, True);
  OpenDlgWindow(Wm, 208, 66, @Wm.WishDlg, #$EB#$A6#$D4' '#$CB#$C1#$D6#$C5'', Wm.WishId, Damage);
end;

procedure WmWishTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.WishId);
  if I < 0 then
  begin
    Wm.WishId := 0;
    Exit;
  end;
  if DlgTakeResult(Wm.WishDlg) >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.WishId := 0;
  end;
end;

procedure StarDamage(var Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmStarOpen(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
const
  MarginX = 64;    { вус ма╓ вм╕ститися ц╕лим }
  MarginY = 36;
begin
  if (Y < MenuBarH) or Wm.StarOpen then
    Exit;
  Wm.Panning := False;
  if X < MarginX then X := MarginX;
  if X > Wm.ScreenW - MarginX then X := Wm.ScreenW - MarginX;
  if Y < MenuBarH + MarginY then Y := MenuBarH + MarginY;
  if Y > Wm.ScreenH - MarginY then Y := Wm.ScreenH - MarginY;
  Wm.StarOpen := True;
  Wm.StarLevel := 0;
  Wm.StarCX[0] := X;
  Wm.StarCY[0] := Y;
  Wm.StarMenu[0] := stMenuRoot;
  Wm.StarSel[0] := -1;
  Wm.StarEyeOn := 0;
  StarDamage(Wm, Damage);
end;

procedure WmStarMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  L, D, K, TX, TY: LongInt;
  It: TStarItem;
  Old: LongInt;
begin
  if not Wm.StarOpen then
    Exit;
  L := Wm.StarLevel;
  Old := Wm.StarSel[L];
  if L = 0 then
  begin
    { оч╕ лежать м╕ж вусами, тож перев╕ряються ран╕ше за напрямок }
    K := StarEye(X - Wm.StarCX[0], Y - Wm.StarCY[0]);
    if K <> Wm.StarEyeOn then
    begin
      Wm.StarEyeOn := K;
      StarDamage(Wm, Damage);
    end;
    if K <> 0 then
    begin
      Wm.StarSel[0] := -1;
      if Old >= 0 then
        StarDamage(Wm, Damage);
      Exit;
    end;
  end;
  D := StarDirection(X - Wm.StarCX[L], Y - Wm.StarCY[L]);
  if D < 0 then
    K := -1
  else
    K := StarFind(Wm.StarMenu[L], D);
  Wm.StarSel[L] := K;
  if K >= 0 then
  begin
    It := StarItem(Wm.StarMenu[L], K);
    StarTip(Wm.StarCX[L], Wm.StarCY[L], It.Dir, TX, TY);
    { д╕йшли до к╕нця вуса з п╕дменю або пройшли дал╕: на цьому к╕нц╕ виростають нов╕ вуса;
      рух розгляда╓мо вже в них, тож р╕зкий кидок курсора теж вибира╓ пункт п╕дменю }
    if (It.Sub >= 0) and (L < 2) and (Abs(X - Wm.StarCX[L]) >= StarReach) then
    begin
      Wm.StarLevel := L + 1;
      Wm.StarCX[L + 1] := TX;
      Wm.StarCY[L + 1] := TY;
      Wm.StarMenu[L + 1] := It.Sub;
      Wm.StarSel[L + 1] := -1;
      StarDamage(Wm, Damage);
      WmStarMove(Wm, X, Y, Damage);
      Exit;
    end;
  end;
  if K <> Old then
    StarDamage(Wm, Damage);
end;

procedure WmStarRelease(var Wm: TWm; var Damage: TRegion);
var
  L, K, Act: LongInt;
begin
  if not Wm.StarOpen then
    Exit;
  L := Wm.StarLevel;
  K := Wm.StarSel[L];
  Act := saNone;
  if K >= 0 then
    Act := StarItem(Wm.StarMenu[L], K).Act;
  Wm.StarOpen := False;
  Wm.StarLevel := 0;
  StarDamage(Wm, Damage);
  if (L = 0) and (Wm.StarEyeOn = seLeft) then
    WmDedicationOpen(Wm, Damage)
  else if (L = 0) and (Wm.StarEyeOn = seRight) then
    WmWishOpen(Wm, Damage);
  Wm.StarEyeOn := 0;
  if (Act >= saZoom) and (Act < saZoom + StarZoomCount) then
    Wm.Zoom := StarZoomLevel[Act - saZoom]
  else if (Act >= saGo) and (Act < saGo + GoCount) then
    WmGoToKpc(Wm, GoRight[Act - saGo], GoUp[Act - saGo], GoZoom[Act - saGo], Damage)
  else if Act = saHome then
    WmPanHome(Wm, Damage)
  else if Act = saDesk then
    WmDeskOpen(Wm, Damage)
  else if Act >= saApp then
    Wm.StarCmd := Act - saApp;
end;

procedure WmPaintAll(const Wm: TWm; var F: TFrame);
var
  All: TRegion;
begin
  SetLength(All, 0);
  RgnAddRect(All, MakeRect(0, 0, FrameW(F), FrameH(F)));
  WmPaint(Wm, F, All);
end;

procedure WmPaintReference(const Wm: TWm; var F: TFrame);
var
  I: LongInt;
begin
  F.ClipOn := False;
  DrawDesktop(F, Wm);
  for I := 0 to Wm.Count - 1 do
    if not Wm.Win[I].Minimized then
      DrawWindow(F, Wm.Win[I], I = KeyTop(Wm));
  DrawDropdown(F, Wm);
  if Wm.DockOpen then
    DrawDock(F, Wm);
  EggDraw(F, Wm.Egg, MenuBarH);
  DrawStar(F, Wm);
end;

procedure EggDamage(const Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmEggWatch(var Wm: TWm; const E: TEvent; NowMs: Int64; var Damage: TRegion);
begin
  case E.Kind of
    evMouseDown, evMouseDouble:
      if (E.Y >= 0) and (E.Y < MenuBarH) and (E.X >= 0) and (E.X < CherryHitW) then
        if EggCherryClick(Wm.Egg, NowMs) then
          EggDamage(Wm, Damage);
    evKey:
      if EggType(Wm.Egg, KeyText(LayoutCur, E.Key, E.Mods)) then
        EggDamage(Wm, Damage);
  end;
end;

procedure WmEggTick(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.Egg.Kind = eeNone then
    Exit;
  EggTick(Wm.Egg);
  EggDamage(Wm, Damage);    { ╕ п╕сля останнього кадру: прибрати сюрприз }
end;

{ Стр╕лка у справжн╕х п╕кселях: контур завтовшки в два ф╕зичн╕ п╕ксел╕ навколо б╕ло╖
  середини; в╕стря в (X, Y). Форма це наш власний багатокутник у одиницях 1/19 висоти. }
procedure DrawCursor(var F: TFrame; X, Y: LongInt);
const
  N = 7;
  PtX: array[0..N - 1] of Double = (0, 0, 4.2, 7.2, 9.6, 6.8, 11.6);
  PtY: array[0..N - 1] of Double = (0, 16.5, 12.8, 19.2, 18.0, 11.6, 11.6);
var
  Unit_, EdgeD, BestD, DX, DY, L2, T, QX, QY, AX, AY, BX, BY, PXf, PYf: Double;
  PX, PY, I, J, X0, Y0, W, H: LongInt;
  Inside: Boolean;
begin
  F.ClipOn := False;
  if F.Scale <= 1 then
  begin
    DrawSprite(F, X, Y, CursorRows);
    Exit;
  end;
  Unit_ := F.Scale * 0.3;
  X0 := X * F.Scale;
  Y0 := Y * F.Scale;
  W := Trunc(12.5 * Unit_) + 3;
  H := Trunc(20 * Unit_) + 3;
  for PY := -1 to H do
    for PX := -1 to W do
    begin
      PXf := (PX + 0.5) / Unit_;
      PYf := (PY + 0.5) / Unit_;
      { усередин╕ багатокутника: непарне число перетин╕в променя праворуч }
      Inside := False;
      J := N - 1;
      for I := 0 to N - 1 do
      begin
        if ((PtY[I] > PYf) <> (PtY[J] > PYf)) and
           (PXf < (PtX[J] - PtX[I]) * (PYf - PtY[I]) / (PtY[J] - PtY[I]) + PtX[I]) then
          Inside := not Inside;
        J := I;
      end;
      { в╕дстань до найближчого ребра, у ф╕зичних п╕кселях }
      BestD := 1E9;
      J := N - 1;
      for I := 0 to N - 1 do
      begin
        AX := PtX[J] * Unit_; AY := PtY[J] * Unit_;
        BX := PtX[I] * Unit_; BY := PtY[I] * Unit_;
        DX := BX - AX; DY := BY - AY;
        L2 := DX * DX + DY * DY;
        T := ((PX + 0.5 - AX) * DX + (PY + 0.5 - AY) * DY) / L2;
        if T < 0 then T := 0;
        if T > 1 then T := 1;
        QX := AX + T * DX - (PX + 0.5);
        QY := AY + T * DY - (PY + 0.5);
        EdgeD := Sqrt(QX * QX + QY * QY);
        if EdgeD < BestD then BestD := EdgeD;
        J := I;
      end;
      if BestD <= 1.0 then
        FrameSetPhys(F, X0 + PX, Y0 + PY, True)
      else if Inside then
        FrameSetPhys(F, X0 + PX, Y0 + PY, False);
    end;
end;

{ ---- под╕╖ ---- }

function MenuBarRect(const Wm: TWm): TRect;
begin
  Result := MakeRect(0, 0, Wm.ScreenW, MenuBarH);
end;

function WmMenuSync(var Wm: TWm; var Damage: TRegion): Boolean;
var
  Drop: TRect;
  WasOpen: Boolean;
begin
  Result := ActiveApp(Wm) <> Wm.MenuApp;
  if not Result then
    Exit;
  WasOpen := DropVisible(Wm);
  if WasOpen then
    Drop := DropRect(Wm);
  WmMenuReload(Wm);
  RgnAddRect(Damage, MenuBarRect(Wm));
  if WasOpen then
    RgnAddRect(Damage, Drop);
end;

procedure WmAppReplaceMenu(var Wm: TWm; App: LongInt; const M: TAppMenu; var Damage: TRegion);
var
  Drop: TRect;
  WasOpen: Boolean;
begin
  if (App < 0) or (App >= AppMax) then
    Exit;
  Wm.Apps[App].MenuName := M.MenuName;
  Wm.Apps[App].MenuCount := M.MenuCount;
  Wm.Apps[App].MenuItems := M.MenuItems;
  if ActiveApp(Wm) = App then
  begin
    WasOpen := DropVisible(Wm);
    if WasOpen then
      Drop := DropRect(Wm);
    WmMenuReload(Wm);
    RgnAddRect(Damage, MenuBarRect(Wm));
    if WasOpen then
      RgnAddRect(Damage, Drop);
  end;
end;

procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  Saved: TWindow;
  I, Under: LongInt;
  OldTopMaxed: Boolean;
begin
  if Idx = Wm.Count - 1 then
    Exit;
  { шари: д╕алоги (Kind 7) лежать над звичайними в╕кнами. Звичайне в╕кно п╕дн╕ма╓ться лише до
    них, тож д╕алог н╕коли не хова╓ться за ним ╕ не лиша╓ться в╕дкритим невидимим. }
  if Wm.Win[Idx].Kind <> 7 then
  begin
    Under := Wm.Count - 1;
    while (Under > Idx) and (Wm.Win[Under].Kind = 7) do
      Dec(Under);
    if Under < Wm.Count - 1 then
    begin
      if Under = Idx then
        Exit;                       { вище нього сам╕ д╕алоги }
      Saved := Wm.Win[Idx];
      for I := Idx to Under - 1 do
        Wm.Win[I] := Wm.Win[I + 1];
      Wm.Win[Under] := Saved;
      for I := Idx to Under do
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      Exit;
    end;
  end;
  OldTopMaxed := Wm.Win[Wm.Count - 1].Maxed;
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));   { п╕дсв╕тка активного в╕кна в доку }
  { зм╕ню╓ться активн╕сть: заголовок колишнього переднього в╕кна теж треба перемалювати }
  RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
  Saved := Wm.Win[Idx];
  for I := Idx to Wm.Count - 2 do
    Wm.Win[I] := Wm.Win[I + 1];
  Wm.Win[Wm.Count - 1] := Saved;
  RgnAddRect(Damage, WinExtent(Saved));
  { кнопки розгорнутого в╕кна живуть у стр╕чц╕ меню }
  if OldTopMaxed or Saved.Maxed then
    RgnAddRect(Damage, MenuBarRect(Wm));
  WmMenuSync(Wm, Damage);
end;

procedure RemoveWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  RgnAddRect(Damage, WinExtent(Wm.Win[Idx]));
  for I := Idx to Wm.Count - 2 do
    Wm.Win[I] := Wm.Win[I + 1];
  Dec(Wm.Count);
  Wm.Dragging := False;
  Wm.Resizing := False;
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  if Wm.Count > 0 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
  WmMenuSync(Wm, Damage);
end;

function WmAppKeyCommand(const Wm: TWm; App, Key, Mods: LongInt): LongInt;
var
  M, I, K, Md: LongInt;
begin
  Result := -1;
  if (App < 0) or (App >= AppMax) or (not AppSpecApproved(Key, Mods)) then
    Exit;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if (Wm.Apps[App].MenuItems[M, I].Cmd <> MiSeparator) and
         ParseBinding(Wm.Apps[App].MenuItems[M, I].Hint, K, Md) and (K = Key) and (Md = Mods) then
      begin
        if Wm.Apps[App].MenuItems[M, I].Cmd >= CmdAppBase then
          Exit(Wm.Apps[App].MenuItems[M, I].Cmd - CmdAppBase);
        Result := -2;
      end;
end;

function WmFindApp(const Wm: TWm; App: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if Wm.Win[I].AppId = App then
      Exit(I);
  Result := -1;
end;

function WmRaiseApp(var Wm: TWm; App: LongInt; var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WmFindApp(Wm, App);
  Result := I >= 0;
  if Result then
    Raise_(Wm, I, Damage);
end;


function WmRaiseWindow(var Wm: TWm; WindowId: LongInt;
  var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WinIndexById(Wm, WindowId);
  Result := I >= 0;
  if not Result then
    Exit;
  if Wm.Win[I].Minimized then
    RestoreWindow(Wm, I, Damage)
  else
    Raise_(Wm, I, Damage);
end;
procedure WmCloseApp(var Wm: TWm; App: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WmFindApp(Wm, App);
  while I >= 0 do
  begin
    RemoveWindow(Wm, I, Damage);
    I := WmFindApp(Wm, App);
  end;
end;

{ Згорта╓ ПЕРЕДН╢ видиме в╕кно: воно йде в самий низ порядку (згорнут╕ лежать унизу). }
procedure MinimizeTop(var Wm: TWm; var Damage: TRegion);
var
  Saved: TWindow;
  I, Top: LongInt;
begin
  Top := ActiveTop(Wm);
  if Top < 0 then
    Exit;
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
  RgnAddRect(Damage, MenuBarRect(Wm));   { кнопки розгорнутого в╕кна лишають стр╕чку }
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  Saved := Wm.Win[Top];
  Saved.Minimized := True;
  for I := Top downto 1 do
    Wm.Win[I] := Wm.Win[I - 1];
  Wm.Win[0] := Saved;
  Wm.Dragging := False;
  Wm.Resizing := False;
  { нове активне в╕кно: заголовок м╕ня╓ вигляд }
  if ActiveTop(Wm) >= 0 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
  WmMenuSync(Wm, Damage);
end;

{ Поверта╓ згорнуте в╕кно на екран поверх ус╕х. }
procedure RestoreWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
begin
  Wm.Win[Idx].Minimized := False;
  Raise_(Wm, Idx, Damage);
  RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  WmMenuSync(Wm, Damage);
end;

{ Розгорта╓ або в╕дновлю╓ ПЕРЕДН╢ в╕кно. }
function MaxedHeight(const Wm: TWm): LongInt;
begin
  Result := Wm.ScreenH - MenuBarH;
  if Wm.DockPinned then
    Dec(Result, DockH);
end;

procedure ToggleMax(var Wm: TWm; var Damage: TRegion);
var
  Top: LongInt;
begin
  Top := Wm.Count - 1;
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
  if not Wm.Win[Top].Maxed then
  begin
    Wm.Win[Top].SX := Wm.Win[Top].X;
    Wm.Win[Top].SY := Wm.Win[Top].Y;
    Wm.Win[Top].SW := Wm.Win[Top].W;
    Wm.Win[Top].SH := Wm.Win[Top].H;
    Wm.Win[Top].X := 0;
    Wm.Win[Top].Y := MenuBarH;
    Wm.Win[Top].W := Wm.ScreenW;
    Wm.Win[Top].H := MaxedHeight(Wm);
    Wm.Win[Top].Maxed := True;
  end
  else
  begin
    Wm.Win[Top].X := Wm.Win[Top].SX;
    Wm.Win[Top].Y := Wm.Win[Top].SY;
    Wm.Win[Top].W := Wm.Win[Top].SW;
    Wm.Win[Top].H := Wm.Win[Top].SH;
    Wm.Win[Top].Maxed := False;
  end;
  Wm.Dragging := False;
  Wm.Resizing := False;
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
  RgnAddRect(Damage, MenuBarRect(Wm));
end;

procedure DockRecompute(var Wm: TWm; var Damage: TRegion); forward;

procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  Idx, Slot, PackageIndex: LongInt;
  LX, LW, CX, CW: LongInt;
  Win: TWindow;
  Right: LongInt;
begin
  { стр╕чка меню: кнопки розгорнутого переднього в╕кна }
  if Y < MenuBarH then
  begin
    if (X >= 0) and (X < 16) then
    begin
      WmAboutOpen(Wm, Damage);
      Exit;
    end;
    if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
    begin
      Right := Wm.ScreenW - 3;
      if (Y >= 2) and (Y < 9) then
      begin
        if (X >= Right - 8) and (X < Right - 1) then
        begin
          if CloseAllowed(Wm, Wm.Count - 1, Damage) then
            RemoveWindow(Wm, Wm.Count - 1, Damage);
        end
        else if (X >= Right - 16) and (X < Right - 9) then
          ToggleMax(Wm, Damage)
        else if (X >= Right - 24) and (X < Right - 17) then
          MinimizeTop(Wm, Damage);
      end;
    end;
    Exit;
  end;
  { док лежить над ус╕м ╕ забира╓ вс╕ кл╕ки у сво╖й смуз╕ }
  if Wm.DockOpen and RectContains(DockRect(Wm), X, Y) then
  begin
    if DockHasInfo(Wm) and (X >= DockTilesRight(Wm)) then
    begin
      DockInfoLayout(Wm, LX, LW, CX, CW);
      if (LW > 0) and (X >= LX - 3) and (X < LX + LW + 3) then
      begin
        LayoutToggle;
        WmLayoutDamage(Wm, Damage);
      end
      else if (CW > 0) and (X >= CX - 3) then
        WmClockOpen(Wm, Damage);
      Exit;
    end;
    Slot := (X - 4) div DockPitch;
    if (X >= 4) and ((X - 4) mod DockPitch < DockTileW) and (Slot < Wm.Count) and
       (Y >= Wm.ScreenH - DockH + 2) and (Y < Wm.ScreenH - DockH + 12) and
       (4 + Slot * DockPitch + DockTileW <= DockTilesRight(Wm)) then
    begin
      Idx := DockWindowAt(Wm, Slot);
      if Wm.Win[Idx].Minimized then
        RestoreWindow(Wm, Idx, Damage)
      else
        Raise_(Wm, Idx, Damage);
      WmReveal(Wm, Wm.Count - 1, Damage);   { в╕кно далеко на стол╕: показу╓мо його }
    end;
    Exit;
  end;
  Idx := WmTopAt(Wm, X, Y);
  if Idx < 0 then
  begin
    PackageIndex := WmDeskPackageAt(Wm, X, Y);
    if PackageIndex >= 0 then
    begin
      WmIconSelect(Wm, -1, Damage);
      WmDeskPackageSelect(Wm, PackageIndex, Damage);
      Wm.Panning := False;
      Wm.IconDrag := False;
      Wm.IconMoved := False;
      Exit;
    end;
    WmDeskPackageSelect(Wm, -1, Damage);
    Slot := WmIconAt(Wm, X, Y);
    if Slot >= 0 then
    begin
      WmIconSelect(Wm, Slot, Damage);       { кл╕к по ╕конц╕ вид╕ля╓ ╖╖, рух переносить }
      Wm.IconDrag := True;
      Wm.IconMoved := False;
      Wm.IconDownX := X;
      Wm.IconDownY := Y;
      Wm.IconDX := X - Wm.IconX[Slot] + Wm.ViewX;
      Wm.IconDY := Y - Wm.IconY[Slot] + Wm.ViewY;
      Wm.IconOX := Wm.IconX[Slot];
      Wm.IconOY := Wm.IconY[Slot];
      Exit;
    end;
    WmIconSelect(Wm, -1, Damage);           { кл╕к по порожньому м╕сцю зн╕ма╓ вид╕лення }
    Wm.Panning := True;     { порожн╓ м╕сце столу тягнеться як "рука" }
    Wm.PanLX := X;
    Wm.PanLY := Y;
    Exit;
  end;
  Win := Wm.Win[Idx];
  if not Win.Maxed then
  begin
    { кнопка "закрити" }
    if (X >= Win.X + Win.W - 11) and (X < Win.X + Win.W - 4) and
       (Y >= Win.Y + 1) and (Y < Win.Y + 8) then
    begin
      { Той самий захист, що й на cmClose. Без нього хрестик губив
        незбережену роботу, а клав╕атурний шлях - н╕. }
      if CloseAllowed(Wm, Idx, Damage) then
        RemoveWindow(Wm, Idx, Damage);
      Exit;
    end;
    { кнопка "згорнути" }
    if (X >= Win.X + Win.W - 27) and (X < Win.X + Win.W - 20) and
       (Y >= Win.Y + 1) and (Y < Win.Y + 8) then
    begin
      Raise_(Wm, Idx, Damage);
      MinimizeTop(Wm, Damage);
      Exit;
    end;
    { кнопка "розгорнути" }
    if (X >= Win.X + Win.W - 19) and (X < Win.X + Win.W - 12) and
       (Y >= Win.Y + 1) and (Y < Win.Y + 8) then
    begin
      Raise_(Wm, Idx, Damage);
      ToggleMax(Wm, Damage);
      Exit;
    end;
  end;
  Raise_(Wm, Idx, Damage);
  Win := Wm.Win[Wm.Count - 1];
  { кут зм╕ни розм╕ру }
  if CanResize(Win) and (X >= Win.X + Win.W - GrowPx) and (X < Win.X + Win.W) and
     (Y >= Win.Y + Win.H - GrowPx) and (Y < Win.Y + Win.H) then
  begin
    Wm.Resizing := True;
    Wm.DragDX := Win.X + Win.W - X;
    Wm.DragDY := Win.Y + Win.H - Y;
    Exit;
  end;
  { заголовок без плашки кнопок: початок перетягування (розгорнуте не тягнеться) }
  if (not Win.Maxed) and (Y >= Win.Y + 1) and (Y < Win.Y + TitleH) and
     (X >= Win.X + 1) and (X < Win.X + Win.W - 27) then
  begin
    Wm.Dragging := True;
    Wm.DragDX := X - Win.X;
    Wm.DragDY := Y - Win.Y;
  end;
end;

procedure WmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  Top, NX, NY, MaxX, MaxY: LongInt;
  OldE: TRect;
begin
  if Wm.IconDrag and (Wm.IconSel >= 0) then
  begin
    if (not Wm.IconMoved) and (Abs(X - Wm.IconDownX) < 4) and (Abs(Y - Wm.IconDownY) < 4) then
      Exit;       { легке тремт╕ння руки це ще кл╕к }
    Wm.IconMoved := True;
    RgnAddRect(Damage, WmIconRect(Wm, Wm.IconSel));
    NX := X - Wm.IconDX;
    NY := Y - Wm.IconDY;
    if NX < 0 then NX := 0;
    if NX > Wm.ScreenW - IconCellW then NX := Wm.ScreenW - IconCellW;
    if NY < MenuBarH then NY := MenuBarH;
    if NY > Wm.ScreenH - DockH - IconCellH + 2 then NY := Wm.ScreenH - DockH - IconCellH + 2;
    Wm.IconX[Wm.IconSel] := NX + Wm.ViewX;
    Wm.IconY[Wm.IconSel] := NY + Wm.ViewY;
    RgnAddRect(Damage, WmIconRect(Wm, Wm.IconSel));
    Exit;
  end;
  if Wm.Panning then
  begin
    WmPan(Wm, X - Wm.PanLX, Y - Wm.PanLY, Damage);
    Wm.PanLX := X;
    Wm.PanLY := Y;
    Exit;
  end;
  if not (Wm.Dragging or Wm.Resizing) then
  begin
    { спливання: вказ╕вник б╕ля нижнього краю розкрива╓ док, у доку трима╓ його }
    Wm.DockHover := (Y >= Wm.ScreenH - DockEdgePx) or
                    (Wm.DockHover and RectContains(DockRect(Wm), X, Y));
    DockRecompute(Wm, Damage);
  end;
  if Wm.Resizing and (Wm.Count > 0) then
  begin
    Top := Wm.Count - 1;
    NX := X + Wm.DragDX - Wm.Win[Top].X;
    NY := Y + Wm.DragDY - Wm.Win[Top].Y;
    MaxX := Wm.ScreenW - Wm.Win[Top].X - ShadowPx;
    MaxY := Wm.ScreenH - Wm.Win[Top].Y - ShadowPx;
    if NX > MaxX then NX := MaxX;
    if NY > MaxY then NY := MaxY;
    if NX < MinWinW then NX := MinWinW;
    if NY < MinWinH then NY := MinWinH;
    if (NX <> Wm.Win[Top].W) or (NY <> Wm.Win[Top].H) then
    begin
      OldE := WinExtent(Wm.Win[Top]);
      Wm.Win[Top].W := NX;
      Wm.Win[Top].H := NY;
      RgnAddRect(Damage, OldE);
      RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
    end;
    Exit;
  end;
  if (not Wm.Dragging) or (Wm.Count = 0) then
    Exit;
  Top := Wm.Count - 1;
  NX := X - Wm.DragDX;
  NY := Y - Wm.DragDY;
  MaxX := Wm.ScreenW - Wm.Win[Top].W - ShadowPx;
  MaxY := Wm.ScreenH - Wm.Win[Top].H - ShadowPx;
  if MaxX < 0 then MaxX := 0;
  if MaxY < MenuBarH then MaxY := MenuBarH;
  if NX < 0 then NX := 0;
  if NX > MaxX then NX := MaxX;
  if NY < MenuBarH then NY := MenuBarH;
  if NY > MaxY then NY := MaxY;
  if (NX = Wm.Win[Top].X) and (NY = Wm.Win[Top].Y) then
    Exit;
  OldE := WinExtent(Wm.Win[Top]);
  Wm.Win[Top].X := NX;
  Wm.Win[Top].Y := NY;
  RgnAddRect(Damage, OldE);
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

procedure WmPointerUp(var Wm: TWm);
begin
  Wm.Dragging := False;
  Wm.Resizing := False;
  Wm.Panning := False;
end;

const
  ViewLimit = 1000000000;    { дал╕ зсуву не робимо: ц╕л╕ числа мають запас }

procedure PanWindows(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  if (DX = 0) and (DY = 0) then
    Exit;
  if (Abs(Int64(Wm.ViewX) - DX) > ViewLimit) or (Abs(Int64(Wm.ViewY) - DY) > ViewLimit) then
    Exit;
  Wm.ViewX := Wm.ViewX - DX;
  Wm.ViewY := Wm.ViewY - DY;
  for I := 0 to Wm.Count - 1 do
  begin
    if Wm.Win[I].Dlg <> nil then
      Continue;                        { системн╕ д╕алоги лишаються на екран╕ }
    if not Wm.Win[I].Maxed then
    begin
      Wm.Win[I].X := Wm.Win[I].X + DX;
      Wm.Win[I].Y := Wm.Win[I].Y + DY;
    end;
    Wm.Win[I].SX := Wm.Win[I].SX + DX;     { збережена геометр╕я до розгортання теж ╖де з╕ столом }
    Wm.Win[I].SY := Wm.Win[I].SY + DY;
  end;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmPan(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
var
  Z: LongInt;
  NX, NY: Int64;
begin
  if (DX = 0) and (DY = 0) then
    Exit;
  { камера ╖де на DX точок екрана, а точка екрана це 2^Z п╕ксел╕в св╕ту }
  Z := WmZoomEff(Wm);
  NX := Wm.CamX - Int64(DX) * (Int64(1) shl Z);
  NY := Wm.CamY - Int64(DY) * (Int64(1) shl Z);
  if (Abs(NX) > ViewMax) or (Abs(NY) > ViewMax) then
    Exit;
  if (Abs(Int64(Wm.ViewX) - DX) > ViewLimit) or (Abs(Int64(Wm.ViewY) - DY) > ViewLimit) then
    Exit;
  Wm.CamX := NX;
  Wm.CamY := NY;
  PanWindows(Wm, DX, DY, Damage);
end;

procedure WmPanHome(var Wm: TWm; var Damage: TRegion);
begin
  PanWindows(Wm, Wm.ViewX, Wm.ViewY, Damage);
  WmGoTo(Wm, 0, 0, ZoomHome, Damage);
end;

procedure WmReveal(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  W: TWindow;
  DX, DY: LongInt;
begin
  W := Wm.Win[Idx];
  if W.Maxed or W.Minimized then
    Exit;
  if (W.X >= 0) and (W.Y >= MenuBarH) and (W.X + W.W + ShadowPx <= Wm.ScreenW) and
     (W.Y + W.H + ShadowPx <= Wm.ScreenH) then
    Exit;
  DX := (Wm.ScreenW - W.W) div 2 - W.X;
  DY := MenuBarH + (Wm.ScreenH - MenuBarH - W.H) div 2 - W.Y;
  PanWindows(Wm, DX, DY, Damage);
end;

procedure WmSetCloseGuard(Guard: TCloseGuard);
begin
  CloseGuard := Guard;
end;

{ Чи дозволено закрити в╕кно Idx. Порожн╕й гачок - дозволено. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  Result := (not Assigned(CloseGuard)) or CloseGuard(Wm, Idx, Damage);
end;

procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
begin
  if ActiveTop(Wm) >= 0 then
    RemoveWindow(Wm, Wm.Count - 1, Damage);
end;

procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
begin
  if ActiveTop(Wm) >= 0 then
    ToggleMax(Wm, Damage);
end;

{ Найдальше видиме в╕кно ста╓ передн╕м: виклики обходять незгорнут╕ в╕кна по колу. }
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);
var
  First: LongInt;
begin
  First := 0;
  while (First < Wm.Count) and Wm.Win[First].Minimized do
    Inc(First);
  if Wm.Count - First > 1 then
    Raise_(Wm, First, Damage);
end;

procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);
begin
  MinimizeTop(Wm, Damage);
end;

procedure DockRecompute(var Wm: TWm; var Damage: TRegion);
var
  Open: Boolean;
begin
  Open := Wm.DockPinned or Wm.DockHover;
  if Open <> Wm.DockOpen then
  begin
    Wm.DockOpen := Open;
    RgnAddRect(Damage, DockRect(Wm));
  end;
end;

{ Закр╕плення зм╕ню╓ м╕сце для розгорнутих в╕кон ╕ д╕м годинника та розкладки. }
procedure DockPin(var Wm: TWm; Pinned: Boolean; var Damage: TRegion);
var
  I: LongInt;
begin
  Wm.DockPinned := Pinned;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Maxed then
    begin
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      Wm.Win[I].H := MaxedHeight(Wm);
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    end;
  DockRecompute(Wm, Damage);
  WmLayoutDamage(Wm, Damage);
end;

{ Super закр╕плю╓ або в╕дкр╕плю╓ док. Спливання при наведенн╕ д╕╓ окремо. }
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);
begin
  DockPin(Wm, not Wm.DockPinned, Damage);
end;

procedure WmDockApply(var Wm: TWm; var Damage: TRegion);
begin
  DockPin(Wm, DockShow = dockAlways, Damage);
  RgnAddRect(Damage, DockRect(Wm));   { зм╕ст дока м╕г зм╕нитися й без в╕дкриття }
end;

{ ---- випадаючий список ---- }

{ Дода╓ у Damage стр╕чку меню й список (якщо в╕дкритий). }
procedure MenuDamage(const Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MenuBarRect(Wm));
  if DropVisible(Wm) then
    RgnAddRect(Damage, DropRect(Wm));
end;

{ Наступний придатний пункт у напрямку Dir в╕д From (по колу); -1, якщо нема╓. }
function NextItem(const Wm: TWm; Menu, From, Dir: LongInt): LongInt;
var
  K, N, Idx: LongInt;
begin
  N := Wm.MenuCount[Menu];
  Result := -1;
  if N = 0 then
    Exit;
  if (From < 0) and (Dir < 0) then
    From := 0;
  for K := 1 to N do
  begin
    Idx := ((From + Dir * K) mod N + N) mod N;
    if Wm.MenuItems[Menu, Idx].Cmd >= 0 then
      Exit(Idx);
  end;
end;

procedure OpenDrop(var Wm: TWm; var Damage: TRegion);
begin
  if (Wm.MenuSel < 0) or (Wm.MenuCount[Wm.MenuSel] = 0) then
    Exit;
  MenuDamage(Wm, Damage);
  Wm.MenuOpen := True;
  Wm.MenuItem := NextItem(Wm, Wm.MenuSel, -1, 1);
  MenuDamage(Wm, Damage);
end;

procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
begin
  MenuDamage(Wm, Damage);
  if Wm.MenuSel < 0 then
    Wm.MenuSel := 0
  else
    Wm.MenuSel := -1;
  Wm.MenuOpen := False;
  Wm.MenuItem := -1;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  MenuDamage(Wm, Damage);
  Wm.MenuSel := (Wm.MenuSel + Dir + MenuTitleCount(Wm)) mod MenuTitleCount(Wm);
  if Wm.MenuOpen then
  begin
    if Wm.MenuCount[Wm.MenuSel] > 0 then
      Wm.MenuItem := NextItem(Wm, Wm.MenuSel, -1, 1)
    else
    begin
      Wm.MenuOpen := False;
      Wm.MenuItem := -1;
    end;
  end;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  MenuDamage(Wm, Damage);
  Wm.MenuSel := -1;
  Wm.MenuOpen := False;
  Wm.MenuItem := -1;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuItemMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  if not Wm.MenuOpen then
  begin
    if Dir > 0 then
      OpenDrop(Wm, Damage);
    Exit;
  end;
  MenuDamage(Wm, Damage);
  Wm.MenuItem := NextItem(Wm, Wm.MenuSel, Wm.MenuItem, Dir);
  MenuDamage(Wm, Damage);
end;

procedure WmMenuEnter(var Wm: TWm; out Action: LongInt; var Damage: TRegion);
begin
  Action := -1;
  if Wm.MenuSel < 0 then
    Exit;
  if Wm.MenuOpen then
  begin
    if Wm.MenuItem >= 0 then
    begin
      Action := Wm.MenuItems[Wm.MenuSel, Wm.MenuItem].Cmd;
      WmMenuClose(Wm, Damage);
    end;
  end
  else if Wm.MenuCount[Wm.MenuSel] > 0 then
    OpenDrop(Wm, Damage)
  else
    WmMenuClose(Wm, Damage);
end;

procedure WmMenuEsc(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuOpen then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuOpen := False;
    Wm.MenuItem := -1;
    MenuDamage(Wm, Damage);
  end
  else
    WmMenuClose(Wm, Damage);
end;

{ Заголовок ╕з пунктами п╕д вказ╕вником у стр╕чц╕ або -1. }
function TitleAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I, XT, W: LongInt;
begin
  Result := -1;
  if (Y < 0) or (Y >= MenuBarH - 1) or (Wm.MenuName[0] = '') then
    Exit;
  for I := 0 to MenuTitleCount(Wm) - 1 do
  begin
    XT := MenuTitleX(Wm, I);
    W := TextWidth(Wm.MenuName[I]);
    if (X >= XT - 3) and (X < XT + W + 3) then
    begin
      if Wm.MenuCount[I] > 0 then
        Result := I;
      Exit;
    end;
  end;
end;

{ Пункт п╕д вказ╕вником у т╕л╕ списку; -1 поза пунктами, -2 поза т╕лом. }
function ItemAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  BX, BW, BH, Idx: LongInt;
begin
  Result := -2;
  if not DropVisible(Wm) then
    Exit;
  BX := DropBodyX(Wm, Wm.MenuSel);
  BW := DropBodyW(Wm, Wm.MenuSel);
  BH := DropBodyH(Wm, Wm.MenuSel);
  if (X < BX) or (X >= BX + BW) or (Y < MenuBarH) or (Y >= MenuBarH + BH) then
    Exit;
  Idx := (Y - MenuBarH - 2) div MenuItemH;
  if (Y - MenuBarH - 2 < 0) or (Idx >= Wm.MenuCount[Wm.MenuSel]) then
    Exit(-1);
  Result := Idx;
end;

function WmMenuPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; out Action: LongInt): Boolean;
var
  T, It: LongInt;
begin
  Action := -1;
  Result := False;
  Wm.MenuPress := False;
  T := TitleAt(Wm, X, Y);
  if T >= 0 then
  begin
    Result := True;
    MenuDamage(Wm, Damage);
    if Wm.MenuOpen and (Wm.MenuSel = T) then
    begin
      Wm.MenuSel := -1;       { повторний кл╕к по тому самому заголовку закрива╓ }
      Wm.MenuOpen := False;
      Wm.MenuItem := -1;
    end
    else
    begin
      Wm.MenuSel := T;
      Wm.MenuOpen := True;
      Wm.MenuPress := True;
      Wm.MenuItem := -1;
    end;
    MenuDamage(Wm, Damage);
    Exit;
  end;
  if not Wm.MenuOpen then
    Exit;
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    Exit;                      { кл╕к поза списком: нехай закри╓ ядро й передасть в╕кнам }
  Result := True;
  if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
  begin
    Action := Wm.MenuItems[Wm.MenuSel, It].Cmd;
    WmMenuClose(Wm, Damage);
  end;
end;

function WmMenuPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; out Action: LongInt): Boolean;
var
  It: LongInt;
begin
  Action := -1;
  Result := False;
  if not Wm.MenuPress then
    Exit;
  Wm.MenuPress := False;
  if not Wm.MenuOpen then
    Exit;
  Result := True;
  if TitleAt(Wm, X, Y) >= 0 then
    Exit;                      { в╕дпустили на заголовку: список лиша╓ться в╕дкритим }
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    WmMenuClose(Wm, Damage)    { поза меню: закрити }
  else if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
  begin
    Action := Wm.MenuItems[Wm.MenuSel, It].Cmd;
    WmMenuClose(Wm, Damage);
  end;
end;

procedure WmAppCheckItem(var Wm: TWm; App, Menu, Item: LongInt; Checked: Boolean);
begin
  if (App < 0) or (App >= AppMax) or (Menu < 0) or (Menu >= MenuTitles) or
     (Item < 0) or (Item >= MenuItemMax) then
    Exit;
  Wm.Apps[App].MenuItems[Menu, Item].Checked := Checked;
  if App = Wm.MenuApp then
    Wm.MenuItems[Menu, Item].Checked := Checked;
end;

procedure WmMenuHover(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  T, It, NewItem: LongInt;
begin
  if not Wm.MenuOpen then
    Exit;
  T := TitleAt(Wm, X, Y);
  if (T >= 0) and (T <> Wm.MenuSel) then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuSel := T;
    Wm.MenuItem := -1;
    MenuDamage(Wm, Damage);
    Exit;
  end;
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    Exit;
  NewItem := -1;
  if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
    NewItem := It;
  if NewItem <> Wm.MenuItem then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuItem := NewItem;
    MenuDamage(Wm, Damage);
  end;
end;

end.
