{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікна «Вишні»: порядок, підняття, закриття, згортання й розгортання.

  Винесено з vy_wm (крок 13 #1585), щоб менеджер вікон не тримав ще й роботу з
  порядком вікон. Типи беруться з vy_wm_types, vy_region, vy_app і vy_cmd;
  хелпери (WmAdd, WinExtent, WinIndexById, MenuBarRect, DockRect, WmMenuSync,
  WmRaiseWindow і решта) — зі своїх unit-ів у реалізації.
}
unit vy_wm_windows;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_ctrl, vy_wm_core;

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
{ Згорнути переднє вікно / розгорнути або відновити переднє вікно. }
procedure MinimizeTop(var Wm: TWm; var Damage: TRegion);
procedure ToggleMax(var Wm: TWm; var Damage: TRegion);
procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
procedure RemoveWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
procedure RestoreWindow(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
{ Поставити вето на закриття вікна. nil - зняти. }
procedure WmSetCloseGuard(Guard: TCloseGuard);
{ Чи дозволено закрити вікно Idx. Порожній гачок - дозволено. }
function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
{ Відкриває діалогове вікно по центру екрана; Id - його Id, якщо відкрилось. }
procedure OpenDlgWindow(var Wm: TWm; W, H: LongInt; Dlg: PDialog; const Title: string;
  var Id: LongInt; var Damage: TRegion);
{ Піднімає вікно, якщо воно вже відкрите; True, якщо піднято. }
function RaiseIfOpen(var Wm: TWm; Id: LongInt; var Damage: TRegion): Boolean;
procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
{ Найдальше видиме вікно стає переднім. }
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);
procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_app, vy_cmd, vy_events, vy_frame, vy_text, vy_cells, vy_wm_menu, vy_wm_dock,
  vy_wm_commander, vy_wm_paint, vy_wm_star, vy_layout;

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

{ Змінна юніта, а не поле TWm: WmInit ініціалізує поля поштучно
  й не робить FillChar, тож поле-покажчик у свіжому TWm було б
  сміттям - і перший же хрестик стрибнув би на випадкову адресу. }
var CloseGuard: TCloseGuard = nil;

procedure WmSetCloseGuard(Guard: TCloseGuard);
begin
  CloseGuard := Guard;
end;

function CloseAllowed(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  CloseAllowed := (not Assigned(CloseGuard)) or CloseGuard(Wm, Idx, Damage);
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
