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


{ Сторінка "Миша": інтервал подвійного клацання й швидкість вказівника. }
{ Сторінка "Мережа" (ADR 0019): лише читання, "Оновити" перечитує стан. }
{ Після зміни розкладки: стрічка меню з індикатором перемальовується. }
procedure WmLayoutDamage(const Wm: TWm; var Damage: TRegion);
{ Підставляє меню програми (після повного опису); якщо вона активна, стрічка перемикається. }


{ Клавіатурні дії (стандартні команди, M2). Нічого не роблять, якщо вікон немає. }
{ Поставити вето на закриття вікна. nil - зняти. }
procedure WmSetCloseGuard(Guard: TCloseGuard);
{ Чи дозволено закрити вікно Idx. Порожній гачок - дозволено. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;

procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);

procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);


{ Ними користуються модулі вікон (vy_wm_settings). }
function MenuBarRect(const Wm: TWm): TRect;
procedure OpenDlgWindow(var Wm: TWm; W, H: LongInt; Dlg: PDialog; const Title: string;
  var Id: LongInt; var Damage: TRegion);
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;

implementation

uses
  vy_wm_about, vy_wm_pages, vy_wm_menu, vy_wm_dock, vy_wm_star, vy_wm_commander, vy_wm_syswin,
  vy_wm_desk, vy_wm_paint, vy_wm_events, vy_wm_windows, vy_wm_core,
  vy_app,   { взаємне використання лише в реалізації: оголошення дій Командера }
  vy_action_search_window,
  vy_wm_settings, vy_bootlist;  { логіка вікна "Знайти дію": адаптер над моделлю дій }

{ Змінна юніта, а не поле TWm: WmInit ініціалізує поля поштучно
  й не робить FillChar, тож поле-покажчик у свіжому TWm було б
  сміттям - і перший же хрестик стрибнув би на випадкову адресу. }
var CloseGuard: TCloseGuard = nil;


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
