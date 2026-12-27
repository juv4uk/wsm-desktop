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
{ Після зміни розкладки: стрічка меню з індикатором перемальовується. }
procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
{ Підставляє меню програми (після повного опису); якщо вона активна, стрічка перемикається. }
{ Три вікна еталонної сцени M0. }
procedure WmDemoScene(var Wm: TWm);

function WinExtent(const Win: TWindow): TRect;   { описаний прямокутник разом із тінню }
{ Точний слід вікна: тіло й L-подібна тінь (три прямокутники без перетину). }
procedure WinFootprint(const Win: TWindow; var Parts: TRegion);
function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;


{ Клавіатурні дії (стандартні команди, M2). Нічого не роблять, якщо вікон немає. }
{ Поставити вето на закриття вікна. nil - зняти. }
procedure WmSetCloseGuard(Guard: TCloseGuard);
{ Чи дозволено закрити вікно Idx. Порожній гачок - дозволено. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;

procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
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
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;
function WinIndexById(const Wm: TWm; Id: LongInt): LongInt;
function WinTitleRect(const Win: TWindow): TRect;

implementation

uses
  vy_wm_about, vy_wm_pages, vy_wm_menu, vy_wm_dock, vy_wm_star, vy_wm_commander, vy_wm_syswin,
  vy_wm_desk, vy_wm_paint, vy_wm_events, vy_wm_windows,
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
