{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Типи й сталі менеджера вікон: TWm, TWindow, меню програм, вікна "Про систему".

  Винесено з vy_wm, щоб модуль вікна брав TWm і не тягнув увесь менеджер:
  без цього будь-який винос вікна в окремий unit дав би циклічну залежність.
}
unit vy_wm_types;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_region, vy_cells, vy_ctrl, vy_fm, vy_star, vy_easter, vy_desk_packages,
  vy_galaxy, vy_icons, vy_seed;

const
  WinMax = 16;
  MenuBarH = 11;   { рядки 0..10: стрічка меню й нижня лінія }
  CherryHitW = 14; { вишня зліва в стрічці: до першого заголовка меню }
  ShadowPx = 2;
  TitleH = 10;
  MenuTitles = 10;
  DashTitles = 3;     { риски на місці заголовків, поки меню без тексту }
  { Пошук дій (ADR 0034): вікно показує ActionSearchRows рядків із тих, що дає
    спільна модель дій (AppSearchMax = 64). Більше не влізає в список
    (ListMax = 16), тому решта позначається рядком-позначкою обрізки.
    Text рядка списку це string[47] у vy_ctrl. }
  ActionSearchRows = 12;
  ActionSearchRowMax = 47;
  AppCommander = 5;    { номер програми Командера в TWm.Apps }
  AppDeskPackage = 7;  { картка встановленого пакета; одне вікно картки одночасно }
  cmFmCopy = 200;      { команди Вишні Командера; система виконує їх сама }
  cmFmMove = 201;
  cmFmDelete = 202;
  cmFmMkDir = 203;
  cmFmUndo = 204;
  cmFmSwap = 205;
  cmFmUp = 206;
  cmFmEmptyTrash = 207;
  cmFmLast = 207;
  cmPowerOff = 208;    { пункти «Вимкнути» й «Перезавантажити» меню «Файл» }
  cmPowerReboot = 209;
  CmdAppBase = 100;   { Cmd >= 100: команда самої програми, система лише доставляє її }
  AppCmdMax = 16;
  AppMax = 16;        { програм із власним меню; 0 це стіл (немає вікон) }
  MenuItemMax = 16;   { пунктів у випадаючому списку }
  MenuItemH = 11;     { висота пункту }
  MiDisabled = -1;    { Cmd пункту: вимкнений }
  MiSeparator = -2;   { Cmd пункту: розділювач }
  DockH = 14;         { висота дока: верхня лінія, відступ, плитки 10 пікселів }
  DockTileW = 12;
  DockPitch = 14;
  GrowPx = 8;         { кут зміни розміру: квадрат у правому нижньому куті вікна }
  MinWinW = 64;
  MinWinH = 32;
  DockEdgePx = 2;     { смуга внизу екрана, наведення на яку розкриває док }

var
  { Заголовок вікна налаштувань. Ядро без диска стану не зберігає нічого, тож
    починає з чесного напису й міняє його, коли диск знайдено. }
{$IFDEF WSM_KERNEL}
  WmSettingsTitleText: string = 'Лише до перезапуску';
{$ELSE}
  WmSettingsTitleText: string = 'Налаштування системи';
{$ENDIF}

type
  TMenuItem = record
    { Довжини в БАЙТАХ, а українська літера це 2 байти: з запасом, щоб рядки не обрізались. }
    Text: string[63];
    Hint: string[31];   { підказка клавіші праворуч }
    Cmd: LongInt;             { дія для CoreHandle (>= 0), MiDisabled або MiSeparator }
    Checked: Boolean;         { біля пункту галочка (стан "увімкнено") }
  end;

  TAboutInfo = record
    Version: string[15];
    Canvas: string[15];
    Scale: string[7];
    KeyboardMode: string[31];
    Keyboard: string[7];
    Uptime: string[31];
    Cherry: string[79];   { вишенька з гілки; порожньо, доки її не зірвано }
  end;

  { Рядок вікна "Знайти дію": дія з моделі плюс готовий підпис для списку. }
  TActionSearchEntry = record
    App, ActionIndex, Command: LongInt;
    Enabled: Boolean;
    Text: string[ActionSearchRowMax];
  end;

  { Стан вікна пошуку. Порожній Query це ще не пошук: список показує підказку. }
  TActionSearchModel = record
    Query: string[63];
    Count: LongInt;      { скільки дій у Entries }
    Matched: LongInt;    { скільки дій знайшов пошук до обрізки }
    Truncated: Boolean;  { Matched > Count: список показано не повністю }
    Note: string[ActionSearchRowMax];   { рядок-позначка під діями або '' }
    Entries: array[0..ActionSearchRows - 1] of TActionSearchEntry;
  end;

  TWindow = record
    X, Y, W, H: LongInt;
    Kind: LongInt;   { вміст: 0 порожнє, 1 сіра плашка, 2 рядки тексту }
    Maxed: Boolean;  { розгорнуте на весь екран під стрічкою меню }
    SX, SY, SW, SH: LongInt;   { збережена геометрія до розгортання }
    Title: string[127];  { назва; порожня: у сценах без тексту малюється риска }
    Minimized: Boolean; { згорнуте: на екрані його немає, лише плитка в доку }
    NoKey: Boolean;     { піднімається, але клавіш не бере: фокус лишається в нижчому вікні (панелі) }
    Id: LongInt;        { незмінний номер: плитки дока не міняються місцями при підніманні }
    AppId: LongInt;     { чия програма: від неї береться меню, поки вікно активне }
    Grid: PCellGrid;    { Kind 6: сітка клітинок програми; належить програмі, не вікну }
    Dlg: PDialog;       { Kind 7: діалог з елементів керування; належить тому, хто його створив }
    Fm: PCommander;     { Kind 8: Вишня Командер; належить тому, хто його створив }
    AboutInfo: TAboutInfo;
    AnimFrame: LongInt; { Kind 9: кадр анімації "Про систему" }
  end;

  { Меню програми як дані. Показується в стрічці, поки активне її вікно. }
  TAppMenu = record
    Name: string[31];
    MenuName: array[0..MenuTitles - 1] of string[31];
    MenuCount: array[0..MenuTitles - 1] of LongInt;
    MenuItems: array[0..MenuTitles - 1, 0..MenuItemMax - 1] of TMenuItem;
  end;

  TWm = record
    ScreenW, ScreenH: LongInt;
    DisplayScale: LongInt; { фактичний масштаб логічного полотна }
    Count: LongInt;
    Win: array[0..WinMax - 1] of TWindow;   { 0 = найдальше, Count-1 = переднє }
    ViewX, ViewY: LongInt;  { де початок початкового екрана відносно вікна огляду: 0,0 це дім (ADR 0020) }
    Panning: Boolean;       { тягнеться порожнє місце столу }
    PanLX, PanLY: LongInt;
    Dragging: Boolean;
    Resizing: Boolean;   { тягнеться кут зміни розміру переднього вікна }
    DragDX, DragDY: LongInt;
    MenuSel: LongInt;   { -1 меню закрите, 0..MenuTitles-1 вибраний заголовок }
    DockOpen: Boolean;    { док показано: закріплений або спливає }
    DockPinned: Boolean;  { закріплено клавішею Super: стоїть, поки не натиснуть знову }
    DockHover: Boolean;   { спливає, поки вказівник біля нижнього краю або в доку }
    DockDlg: TDialog;     { сторінка "Док" }
    DockId: LongInt;      { Id вікна "Док" або 0 }
    DockDirty: Boolean;   { вибір змінено: оболонці час зберегти }
    NextId: LongInt;
    AttId: LongInt;       { Id вікна "Увага" або 0, якщо його немає }
    AttDlg: TDialog;      { вміст вікна "Увага": його власник система }
    ScrId: LongInt;       { Id вікна "Екран" або 0 }
    ScrDlg: TDialog;      { вміст вікна "Екран": два списки й кнопки }
    SetId: LongInt;       { Id вікна "Налаштування" (список сторінок) або 0 }
    SetDlg: TDialog;
    KeyId: LongInt;       { Id вікна "Клавіатура" або 0 }
    KeyDlg: TDialog;
    BgMode: LongInt;        { фон столу: 0 візерунок, 1 галактика }
    BgNegative: Boolean;    { негатив: темні зорі на світлому }
    DeskId: LongInt;        { Id вікна "Стіл" або 0 }
    DeskDlg: TDialog;
    DeskApply: Boolean;
    DeskBgSel, DeskViewSel, DeskIconSel: LongInt;
    StarCmd: LongInt;       { команда, вибрана вусом програми; -1 нема }
    StarOpen: Boolean;      { зоря відкрита (ADR 0030) }
    StarLevel: LongInt;     { 0 перша зоря, далі підзорі }
    StarCX, StarCY, StarMenu, StarSel: array[0..2] of LongInt;   { центр, меню й вибраний промінь кожного рівня }
    CamX, CamY: Int64;      { центр огляду у світі, пікселі (ADR 0022); 0,0 це центр галактики }
    Zoom: LongInt;          { рівень масштабу 0..ZoomMax: одна точка екрана це 2^Zoom пікселів світу }
    SeedId: LongInt;        { Id вікна "Зерно" або 0 }
    SeedDlg: TDialog;
    SeedDirty: Boolean;     { зерно змінено: оболонка зберігає налаштування }
    SeedNear: array[0..NearMax - 1] of TStar;
    SeedNearN: LongInt;
    FrmId: LongInt;         { Id вікна "Кадр" або 0 }
    DashId: LongInt;        { Id вікна "Щиток" або 0 }
    SvcId: LongInt;         { Id вікна "Служби" або 0 }
    SvcDlg: TDialog;
    SvcSocket: string;      { сокет Shepherd (ADR 0026) }
    SysId: LongInt;         { Id вікна "Система" або 0 }
    AboutId: LongInt;       { Id вікна "Про систему" або 0 }
    AboutPicked: LongInt;   { скільки разів вікно покликали вже відкритим }
    DedicationId: LongInt; { Id вікна-присвяти Шоколадці або 0 }
    DedicationDlg: TDialog;
    PowerId: LongInt;     { Id вікна підтвердження вимкнення або 0 }
    PowerDlg: TDialog;
    PowerCmd: LongInt;    { що підтверджують: cmPowerOff чи cmPowerReboot }
    WishId: LongInt;       { Id вікна "Кіт каже" або 0 }
    WishDlg: TDialog;
    WishNext: LongInt;     { яке слово буде наступним }
    StarEyeOn: LongInt;    { око під вказівником: 0, seLeft, seRight }
    SysDlg: TDialog;
    BootDlg: TDialog;                { "Наступний запуск" }
    BootId: LongInt;
    HwId: LongInt;          { Id вікна "Залізо" або 0 }
    HwPage: LongInt;        { сторінка переліку, з нуля }
    HwDlg: TDialog;
    SysRoot: string;        { корінь, з якого читається система Guix (ADR 0027); '' у живій системі }
    DashDlg: TDialog;
    StartUs: Int64;         { коли система запущена (годинник кадрів), для часу роботи }
    IconsShown: Boolean;    { іконки програм на столі (ADR 0024) }
    IconSel: LongInt;       { вибрана іконка або -1 }
    IconX, IconY: array[0..IconCount - 1] of LongInt;   { місце іконок на столі (ADR 0024) }
    IconDrag: Boolean;      { кнопка натиснута на іконці }
    IconMoved: Boolean;     { іконку справді потягнули }
    IconsDirty: Boolean;    { місце іконок змінено: оболонка зберігає налаштування }
    DeskPackages: TDeskPackages; { перевірені картки з /bazar }
    DeskPackageSel: LongInt;     { вибраний пакет або -1 }
    DeskPackageOpenIndex: LongInt; { пакет у єдиному вікні картки або -1 }
    DeskPackageDlg: TDialog;
    IconDX, IconDY: LongInt;            { зсув вказівника відносно кута іконки }
    IconDownX, IconDownY: LongInt;      { де натиснули }
    IconOX, IconOY: LongInt;            { де іконка стояла до перетягування }
    FrmDlg: TDialog;
    ClockText: string[8]; { час у стрічці меню; порожній не малюється (задає оболонка) }
    Egg: TEgg;            { "Вишня на торті": поточний сюрприз }
    EggGarden: Boolean;   { 9 березня: рядок під годинником (задає оболонка) }
    ClockId: LongInt;     { Id вікна "Дата й час" або 0 }
    ClockDlg: TDialog;
    ClockApply: Boolean;
    AccessId: LongInt;      { Id вікна "Доступ агентів" або 0 }
    AccessDlg: TDialog;
    AccessApply: Boolean;   { профіль змінено людиною: оболонка зберігає налаштування }
    AccessSel: LongInt;     { яке право було обране (для повторного відкриття) }
    ClockSel: LongInt;
    ClockZoneSel: LongInt;
    NetId: LongInt;       { Id вікна "Мережа" або 0 }
    NetDlg: TDialog;
    MouseId: LongInt;     { Id вікна "Миша" або 0 }
    MouseDlg: TDialog;
    MouseApply: Boolean;  { "Застосувати" на сторінці миші }
    MouseDblSel, MousePtrSel, MouseModeSel: LongInt;
    KeyApply: Boolean;    { людина натиснула "Застосувати" на сторінці клавіатури }
    KeyDelaySel, KeyRateSel: LongInt;
    ConfId: LongInt;      { Id вікна "Лишити цей вигляд?" або 0 }
    ConfDlg: TDialog;
    ScreenApply: Boolean; { людина натиснула "Застосувати": оболонка має перекласти екран }
    ScreenCanvas, ScreenScale: LongInt;   { що обрано: номер полотна й вибір масштабу }
    TaskId: LongInt;      { Id вікна диспетчера завдань або 0 }
    TaskDlg: TDialog;     { вміст диспетчера: список вікон і кнопки }
    TaskIds: array[0..15] of LongInt;   { Id вікна для кожного рядка списку }
    TaskCount: LongInt;
    ActionSearchId: LongInt;  { Id вікна "Знайти дію" або 0 }
    ActionSearchDlg: TDialog;
    ActionSearch: TActionSearchModel;
    FmId: LongInt;        { Id діалогу Командера (підтвердження або нова тека) або 0 }
    FmDlg: TDialog;
    FmTarget: PCommander; { чий це діалог }
    FmDragId: LongInt;    { вікно Командера, з якого тягнуть; 0 - не тягнуть }
    FmDragPanel, FmDragIdx, FmDragX, FmDragY: LongInt;
    FmMode: LongInt;      { 1 підтвердження дії, 2 назва нової теки }
    QuitRequested: Boolean;   { стандартна команда "вийти": цикл показу завершується чисто }
    MenuName: array[0..MenuTitles - 1] of string[31];   { порожні: малюються риски }
    MenuOpen: Boolean;   { випадаючий список відкрито під вибраним заголовком }
    MenuPress: Boolean;  { кнопку натиснуто на заголовку й ще не відпущено: відпускання на пункті виконує його }
    MenuItem: LongInt;   { вибраний пункт або -1 }
    MenuCount: array[0..MenuTitles - 1] of LongInt;
    MenuItems: array[0..MenuTitles - 1, 0..MenuItemMax - 1] of TMenuItem;
    { поточне меню вище це копія меню програми MenuApp; самі меню лежать тут }
    Apps: array[0..AppMax - 1] of TAppMenu;
    MenuApp: LongInt;
    { черга команд програм: пункт меню Cmd >= CmdAppBase іде активній програмі }
    AppCmdN: LongInt;
    AppCmdApp: array[0..AppCmdMax - 1] of LongInt;
    AppCmdId: array[0..AppCmdMax - 1] of LongInt;
  end;

  { Покажчик на TWm для гачка, яким пошук питає, чи живе вікно-власник дії. }
  TWmPtr = ^TWm;

  { Вето на закриття вікна. Менеджер вікон НЕ знає, хто його
    ставить: він не може імпортувати vy_editor (той імпортує його).
    Тому рішення приходить гачком. Порожній гачок = можна закривати
    (fail-open): без нього поведінка точно така, як була. }
  TCloseGuard = function(var Wm: TWm; Idx: LongInt;
    var Damage: TRegion): Boolean;

implementation

end.
