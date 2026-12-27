{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Менеджер вікон (віха M1, #948).

  Правила (описані в docs/UI-SYSTEM.md, розділ 3a):
    * вікна впорядковані від заднього до переднього; переднє вікно активне;
    * кнопки "згорнути, розгорнути, закрити" стоять справа в заголовку;
    * клік по вікну піднімає його; тягнути можна за заголовок; кнопка
      "закрити" прибирає вікно (згортання й розгортання ще не зроблені);
    * малювання без заднього буфера: кожне вікно малюється лише у свою ВИДИМУ
      область = прямокутник вікна (разом із тінню) мінус вікна попереду.
      Кожен піксель записується один раз, а перемальовується лише пошкоджена
      область.

  Еталон правильності: результат перемальовування по областях має збігатися
  побайтово з повним малюванням "від заднього до переднього" (WmPaintReference).
}
unit vy_wm;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_os, vy_region, vy_frame, vy_text, vy_cells, vy_ctrl, vy_fm, vy_events, vy_cmd, vy_layout, vy_screen, {$IFNDEF WSM_KERNEL}vy_net,{$ENDIF} vy_clock, vy_galaxy, vy_star, vy_ornament, vy_seed, vy_frametime, vy_icons, {$IFNDEF WSM_KERNEL}vy_shepherd,{$ENDIF} vy_sysinfo, vy_access, vy_easter, vy_theme, vy_desk_packages, vy_dock,
  vy_cherry, vy_star_art, vy_backdrop;


procedure WmInit(var Wm: TWm; AWidth, AHeight: LongInt);
function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string;
  AppId: LongInt): Boolean;
{ Вікно з сіткою клітинок (Kind 6): розмір береться з сітки. }
function WmAddSurface(var Wm: TWm; X, Y: LongInt; Grid: PCellGrid; const Title: string; AppId: LongInt): Boolean;
{ Вікно-діалог (Kind 7): W і H це розмір вмісту. Елементи керування малює й обробляє vy_ctrl. }
function WmAddDialog(var Wm: TWm; X, Y, W, H: LongInt; Dlg: PDialog; const Title: string; AppId: LongInt): Boolean;
{ Сторінка "Миша": інтервал подвійного клацання й швидкість вказівника. }
{ Сторінка "Мережа" (ADR 0019): лише читання, "Оновити" перечитує стан. }
{ Подвійне клацання: на назві вікна (поза кнопками) розгортає або повертає вікно, на списку діалогу
  натискає кнопку за замовчуванням. Перше натискання пари оброблено як звичайне. }
procedure WmPointerDouble(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
{ Нове логічне полотно: вікна лишаються на місці, але вміщаються в нього; розгорнуті розтягуються. }
procedure WmResize(var Wm: TWm; AWidth, AHeight: LongInt);
{ Клавіша активному діалогу; True, якщо він її обробив (його вікно додано в Damage). }
function WmDialogKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Клік у вміст діалогу; True, якщо потрапив в елемент (Damage оновлено). }
function WmDialogClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Після зміни розкладки: стрічка меню з індикатором перемальовується. }
procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
{ Підставляє меню програми (після повного опису); якщо вона активна, стрічка перемикається. }
{ Три вікна еталонної сцени M0. }
procedure WmDemoScene(var Wm: TWm);

function WinExtent(const Win: TWindow): TRect;   { описаний прямокутник разом із тінню }
{ Точний слід вікна: тіло й L-подібна тінь (три прямокутники без перетину). }
procedure WinFootprint(const Win: TWindow; var Parts: TRegion);
function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;


{ Події вказівника в координатах кадру. Пошкоджена область додається в Damage. }
procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerUp(var Wm: TWm);

{ Клавіатурні дії (стандартні команди, M2). Нічого не роблять, якщо вікон немає. }
{ Поставити вето на закриття вікна. nil - зняти. }
procedure WmSetCloseGuard(Guard: TCloseGuard);
{ Чи дозволено закрити вікно Idx. Порожній гачок - дозволено. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;

procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
{ Вікно програми App (останнє зверху): його номер або -1. }
function WmFindApp(const Wm: TWm; App: LongInt): LongInt;
{ Команда програми App для сполучення Key+Mods (без CmdAppBase), якщо сполучення з затвердженої
  таблиці і воно стоїть підказкою доступного пункту її меню; -2, якщо такий пункт є, але вимкнений
  (сполучення належить системі: програмі воно не віддається); інакше -1. }
function WmAppKeyCommand(const Wm: TWm; App, Key, Mods: LongInt): LongInt;
{ Прибирає вікно програми App, якщо воно є. }
procedure WmCloseApp(var Wm: TWm; App: LongInt; var Damage: TRegion);
{ Виносить вікно програми App наперед; False, якщо його немає. }
function WmRaiseApp(var Wm: TWm; App: LongInt; var Damage: TRegion): Boolean;
{ Підіймає вікно за стабільним Id; відновлює його зі згортання, False якщо не знайдено. }
function WmRaiseWindow(var Wm: TWm; WindowId: LongInt; var Damage: TRegion): Boolean;
procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);

{ Згортання й док (M3, #948). Згорнуті вікна лежать унизу порядку, активне це
  найвище незгорнуте; ActiveTop = -1, якщо видимих вікон немає. }
function ActiveTop(const Wm: TWm): LongInt;
{ Вікно, що бере клавіші й чиє меню в стрічці: найвище незгорнуте без NoKey. Збігається з
  ActiveTop, поки жодне вікно не позначене NoKey; -1, якщо такого нема. Ідея з Lisa:
  "зверху" і "отримує клавіші" це різні речі. }
function KeyTop(const Wm: TWm): LongInt;
{ Позначає вікно за Id як "без клавіш" чи повертає йому клавіші; перемальовує заголовки,
  що змінили вигляд, і синхронізує меню. }
procedure WmSetNoKey(var Wm: TWm; Id: LongInt; Value: Boolean; var Damage: TRegion);
procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);


{ Ними користуються модулі вікон (vy_wm_settings). }
function MenuBarRect(const Wm: TWm): TRect;
procedure OpenDlgWindow(var Wm: TWm; W, H: LongInt; Dlg: PDialog; const Title: string;
  var Id: LongInt; var Damage: TRegion);
procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;
procedure RemoveWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
procedure RestoreWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
function WinIndexById(const Wm: TWm; Id: LongInt): LongInt;
function WinTitleRect(const Win: TWindow): TRect;

implementation

uses
  vy_wm_about, vy_wm_pages, vy_wm_menu, vy_wm_dock, vy_wm_star, vy_wm_commander, vy_wm_syswin,
  vy_wm_desk, vy_wm_paint,
  vy_app,   { взаємне використання лише в реалізації: оголошення дій Командера }
  vy_action_search_window,
  vy_wm_settings, vy_bootlist;  { логіка вікна "Знайти дію": адаптер над моделлю дій }

{ Змінна юніта, а не поле TWm: WmInit ініціалізує поля поштучно
  й не робить FillChar, тож поле-покажчик у свіжому TWm було б
  сміттям - і перший же хрестик стрибнув би на випадкову адресу. }
var CloseGuard: TCloseGuard = nil;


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
  { У ядрі сокета служб немає: поле лишається порожнім, і це видно. }
  Wm.SvcSocket := '';
  {$ELSE}
  Wm.SvcSocket := ShSocketPath;
  {$ENDIF}
  Wm.SysId := 0;
  Wm.HwId := 0;
  Wm.HwPage := 0;
  Wm.AboutId := 0;
  Wm.AboutPicked := 0;
  Wm.DedicationId := 0;
  Wm.WishId := 0;
  Wm.WishNext := 0;
  Wm.PowerId := 0;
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
  Wm.ActionSearchId := 0;
  ActionSearchModelInit(Wm.ActionSearch);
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

function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string;
  AppId: LongInt): Boolean;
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
  WmAdd := True;
end;

function WmAddSurface(var Wm: TWm; X, Y: LongInt; Grid: PCellGrid; const Title: string; AppId: LongInt): Boolean;
begin
  WmAddSurface := WmAdd(Wm, X, Y, GridPixelW(Grid^) + 2, TitleH + GridPixelH(Grid^) + 1, 6, Title, AppId);
  if WmAddSurface then
    Wm.Win[Wm.Count - 1].Grid := Grid;
end;

procedure WmDemoScene(var Wm: TWm);
begin
  WmAdd(Wm, 8, 16, 52, 36, 0, '', 0);
  WmAdd(Wm, 40, 28, 56, 40, 1, '', 0);
  WmAdd(Wm, 22, 44, 44, 30, 2, '', 0);
end;

function WinExtent(const Win: TWindow): TRect;
begin
  if Win.Maxed then
    WinExtent := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H)
  else
    WinExtent := MakeRect(Win.X, Win.Y, Win.X + Win.W + ShadowPx, Win.Y + Win.H + ShadowPx);
end;

procedure WinFootprint(const Win: TWindow; var Parts: TRegion);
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
  WinRect := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H);
end;

function WinTitleRect(const Win: TWindow): TRect;
begin
  WinTitleRect := MakeRect(Win.X, Win.Y, Win.X + Win.W, Win.Y + TitleH);
end;

function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (not Wm.Win[I].Minimized) and RectContains(WinRect(Wm.Win[I]), X, Y) then
      Exit(I);
  WmTopAt := -1;
end;

function ActiveTop(const Wm: TWm): LongInt;
begin
  if (Wm.Count > 0) and (not Wm.Win[Wm.Count - 1].Minimized) then
    ActiveTop := Wm.Count - 1
  else
    ActiveTop := -1;
end;

function KeyTop(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if (not Wm.Win[I].Minimized) and (not Wm.Win[I].NoKey) then
      Exit(I);
  KeyTop := -1;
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


function WmAddDialog(var Wm: TWm; X, Y, W, H: LongInt; Dlg: PDialog; const Title: string; AppId: LongInt): Boolean;
begin
  WmAddDialog := WmAdd(Wm, X, Y, W + 2, TitleH + H + 1, 7, Title, AppId);
  if WmAddDialog then
    Wm.Win[Wm.Count - 1].Dlg := Dlg;
end;


function WinIndexById(const Wm: TWm; Id: LongInt): LongInt;
var
  I: LongInt;
begin
  WinIndexById := -1;
  if Id = 0 then
    Exit;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Id then
      Exit(I);
end;


procedure WmPointerDouble(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
const
  TitleButtonsW = 36;     { праворуч у назві кнопки вікна: подвійне клацання по них не розгортає }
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

procedure WmResize(var Wm: TWm; AWidth, AHeight: LongInt);
var
  I: LongInt;
begin
  { Інше полотно: значки стають заново, інакше лишаються за краєм. }
  if (Wm.ScreenW <> AWidth) or (Wm.ScreenH <> AHeight) then
  begin
    Wm.ScreenW := AWidth;
    Wm.ScreenH := AHeight;
    WmIconsHome(Wm);
    WmIconsRestore(Wm);
  end;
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
        Continue;   { вікно далеко від екрана на безкінечному столі: не чіпаємо }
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


function WmDialogKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Top: LongInt;
begin
  WmDialogKey := False;
  Top := KeyTop(Wm);
  if (Top < 0) or (Wm.Win[Top].Dlg = nil) then
    Exit;
  WmDialogKey := DlgKey(Wm.Win[Top].Dlg^, Key, Mods);
  if WmDialogKey then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;

function WmDialogClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  Top, OX, OY: LongInt;
begin
  WmDialogClick := False;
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
  WmDialogClick := DlgClick(Wm.Win[Top].Dlg^, X - OX, Y - OY);
  if WmDialogClick then
    RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
end;


procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
end;


{ ---- події ---- }

function MenuBarRect(const Wm: TWm): TRect;
begin
  MenuBarRect := MakeRect(0, 0, Wm.ScreenW, MenuBarH);
end;


procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  Saved: TWindow;
  I, Under: LongInt;
  OldTopMaxed: Boolean;
begin
  if Idx = Wm.Count - 1 then
    Exit;
  { шари: діалоги (Kind 7) лежать над звичайними вікнами. Звичайне вікно піднімається лише до
    них, тож діалог ніколи не ховається за ним і не лишається відкритим невидимим. }
  if Wm.Win[Idx].Kind <> 7 then
  begin
    Under := Wm.Count - 1;
    while (Under > Idx) and (Wm.Win[Under].Kind = 7) do
      Dec(Under);
    if Under < Wm.Count - 1 then
    begin
      if Under = Idx then
        Exit;                       { вище нього самі діалоги }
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
    RgnAddRect(Damage, DockRect(Wm));   { підсвітка активного вікна в доку }
  { змінюється активність: заголовок колишнього переднього вікна теж треба перемалювати }
  RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
  Saved := Wm.Win[Idx];
  for I := Idx to Wm.Count - 2 do
    Wm.Win[I] := Wm.Win[I + 1];
  Wm.Win[Wm.Count - 1] := Saved;
  RgnAddRect(Damage, WinExtent(Saved));
  { кнопки розгорнутого вікна живуть у стрічці меню }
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
  WmAppKeyCommand := -1;
  if (App < 0) or (App >= AppMax) or (not AppSpecApproved(Key, Mods)) then
    Exit;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if (Wm.Apps[App].MenuItems[M, I].Cmd <> MiSeparator) and
         ParseBinding(Wm.Apps[App].MenuItems[M, I].Hint, K, Md) and (K = Key) and (Md = Mods) then
      begin
        if Wm.Apps[App].MenuItems[M, I].Cmd >= CmdAppBase then
          Exit(Wm.Apps[App].MenuItems[M, I].Cmd - CmdAppBase);
        WmAppKeyCommand := -2;
      end;
end;

function WmFindApp(const Wm: TWm; App: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := Wm.Count - 1 downto 0 do
    if Wm.Win[I].AppId = App then
      Exit(I);
  WmFindApp := -1;
end;

function WmRaiseApp(var Wm: TWm; App: LongInt; var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WmFindApp(Wm, App);
  WmRaiseApp := I >= 0;
  if WmRaiseApp then
    Raise_(Wm, I, Damage);
end;


function WmRaiseWindow(var Wm: TWm; WindowId: LongInt;
  var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WinIndexById(Wm, WindowId);
  WmRaiseWindow := I >= 0;
  if not WmRaiseWindow then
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

{ Згортає ПЕРЕДНЄ видиме вікно: воно йде в самий низ порядку (згорнуті лежать унизу). }
procedure MinimizeTop(var Wm: TWm; var Damage: TRegion);
var
  Saved: TWindow;
  I, Top: LongInt;
begin
  Top := ActiveTop(Wm);
  if Top < 0 then
    Exit;
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
  RgnAddRect(Damage, MenuBarRect(Wm));   { кнопки розгорнутого вікна лишають стрічку }
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  Saved := Wm.Win[Top];
  Saved.Minimized := True;
  for I := Top downto 1 do
    Wm.Win[I] := Wm.Win[I - 1];
  Wm.Win[0] := Saved;
  Wm.Dragging := False;
  Wm.Resizing := False;
  { нове активне вікно: заголовок міняє вигляд }
  if ActiveTop(Wm) >= 0 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
  WmMenuSync(Wm, Damage);
end;

{ Повертає згорнуте вікно на екран поверх усіх. }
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


procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  Idx, Slot, PackageIndex: LongInt;
  LX, LW, CX, CW: LongInt;
  Win: TWindow;
  Right: LongInt;
begin
  { стрічка меню: кнопки розгорнутого переднього вікна }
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
  { док лежить над усім і забирає всі кліки у своїй смузі }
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
      WmReveal(Wm, Wm.Count - 1, Damage);   { вікно далеко на столі: показуємо його }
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
      WmIconSelect(Wm, Slot, Damage);       { клік по іконці виділяє її, рух переносить }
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
    WmIconSelect(Wm, -1, Damage);           { клік по порожньому місцю знімає виділення }
    Wm.Panning := True;     { порожнє місце столу тягнеться як "рука" }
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
        незбережену роботу, а клавіатурний шлях - ні. }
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
  { кут зміни розміру }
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
      Exit;       { легке тремтіння руки це ще клік }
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
    { спливання: вказівник біля нижнього краю розкриває док, у доку тримає його }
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


procedure WmSetCloseGuard(Guard: TCloseGuard);
begin
  CloseGuard := Guard;
end;

{ Чи дозволено закрити вікно Idx. Порожній гачок - дозволено. }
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

{ Піднімає вікно, якщо воно вже відкрите; True, якщо піднято (нове відкривати не треба). }
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Id);
  RaiseIfOpen := I >= 0;
  if not RaiseIfOpen then
    Exit;
  if Wm.Win[I].Minimized then
    RestoreWindow(Wm, I, Damage)
  else
    Raise_(Wm, I, Damage);
end;

function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  CloseAllowed := (not Assigned(CloseGuard)) or CloseGuard(Wm, Idx, Damage);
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

{ Найдальше видиме вікно стає переднім: виклики обходять незгорнуті вікна по колу. }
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


end.
