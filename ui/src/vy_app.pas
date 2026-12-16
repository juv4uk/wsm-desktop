{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Каркас програми (ADR 0035). Програма оголошує назву, дії та як себе намалювати;
  вікно, стрічку меню, клавіші й вуса дає система. Той самий код працює у «Вишні»
  на хості й у власному ядрі: файлів, SysUtils і динамічної пам'яті тут нема.

  Зразок: vy_lichylnyk. Нова програма реєструється у vy_programs.
}
unit vy_app;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_cells, vy_actions, vy_wm;

const
  AppFirstUser = 8;      { номери програм у TWm.Apps: перші вісім зайняті системою }
  AppUserMax = AppMax - AppFirstUser;
  AppActionMax = 32;     { дій у однієї програми }
  CmdLaunch = 300;       { CmdLaunch + P: відкрити програму P }

type
  TAppProc = procedure;
  TAppDraw = procedure(var G: TCellGrid);
  { True, якщо програма взяла клавішу (набір тексту, стрілки). Дії з меню сюди не входять. }
  TAppKey = function(Key, Mods: LongInt): Boolean;

{ Нова програма: її номер або -1, якщо місця нема чи назва порожня. }
function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
procedure AppOnKey(P: LongInt; OnKey: TAppKey);
{ Дія програми. Menu це заголовок у стрічці, Shortcut '' або затверджена комбінація
  (docs/UI-SHORTCUTS.md). False і пояснення в AppError, якщо оголошення негодяще. }
function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
{ Вмикає або вимикає дію; для вимкненої потрібна причина. }
function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
function AppError: string;

function AppCount: LongInt;
function AppTitle(P: LongInt): string;
{ Чи належить вікно з цим AppId каркасу. }
function AppOwns(App: LongInt): Boolean;

{ Відкриває вікно програми або виносить наявне наперед. }
function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
{ Клавіша для активної програми каркасу: дія з меню або власна клавіша. }
function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Права кнопка в активному вікні програми: вуса з її доступними діями. }
function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Виконує команди програм каркасу з черги віконного менеджера. }
procedure AppDispatch(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_frame, vy_events, vy_cmd, vy_star;

type
  TProgram = record
    Name: string[31];
    Draw: TAppDraw;
    OnKey: TAppKey;
    Grid: TCellGrid;
    Actions: TActionRegistry;
    Run: array[0..AppActionMax - 1] of TAppProc;
    Menu: array[0..AppActionMax - 1] of string[31];
    Changed: Boolean;    { стан дій змінився: меню треба скласти наново }
  end;

var
  Programs: array[0..AppUserMax - 1] of TProgram;
  Count: LongInt = 0;
  LastError: string[127] = '';

function AppError: string;
begin
  Result := LastError;
end;

function Valid(P: LongInt): Boolean;
begin
  Result := (P >= 0) and (P < Count);
end;

function AppCount: LongInt;
begin
  Result := Count;
end;

function AppTitle(P: LongInt): string;
begin
  if Valid(P) then Result := Programs[P].Name else Result := '';
end;

function AppOwns(App: LongInt): Boolean;
begin
  Result := Valid(App - AppFirstUser);
end;

function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
begin
  LastError := '';
  if (Name = '') or (not Assigned(Draw)) then
    LastError := 'програмі потрібні назва й малювання'
  else if Count >= AppUserMax then
    LastError := 'немає місця для ще однієї програми';
  if LastError <> '' then
    Exit(-1);
  Result := Count;
  Inc(Count);
  Programs[Result].Name := Name;
  Programs[Result].Draw := Draw;
  Programs[Result].OnKey := nil;
  GridInit(Programs[Result].Grid, Cols, Rows);
  ActionRegistryInit(Programs[Result].Actions);
  Programs[Result].Changed := False;
end;

procedure AppOnKey(P: LongInt; OnKey: TAppKey);
begin
  if Valid(P) then
    Programs[P].OnKey := OnKey;
end;

function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
var
  Spec: TActionSpec;
  Err: TActionError;
  Key, Mods, I: LongInt;
begin
  Result := False;
  LastError := '';
  if (not Valid(P)) or (not Assigned(Run)) or (Menu = '') or (Menu = 'Вікно') then
    LastError := 'дії потрібні програма, обробник і власний заголовок меню'
  else if Programs[P].Actions.Count >= AppActionMax then
    LastError := 'забагато дій в одній програмі';
  if LastError <> '' then
    Exit;
  Spec := Default(TActionSpec);
  Spec.Identifier := Id;
  Spec.Caption := Caption;
  Spec.Group := 'app';
  Spec.Order := Programs[P].Actions.Count;
  Spec.Contexts := [acWindow];
  if Shortcut <> '' then
  begin
    if not (ParseBinding(Shortcut, Key, Mods) and AppSpecApproved(Key, Mods)) then
    begin
      LastError := 'незатверджена комбінація клавіш: ' + Shortcut;
      Exit;
    end;
    Spec.Shortcut.Present := True;
    Spec.Shortcut.Key := Key;
    Spec.Shortcut.Modifiers := Mods;
  end;
  I := Programs[P].Actions.Count;
  if not ActionRegistryRegister(Programs[P].Actions, Spec, Err) then
  begin
    LastError := Err;
    Exit;
  end;
  Programs[P].Run[I] := Run;
  Programs[P].Menu[I] := Menu;
  Result := True;
end;

function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
var
  Err: TActionError;
  A: TActionAvailability;
  I: LongInt;
begin
  Result := False;
  if not Valid(P) then
    Exit;
  I := ActionRegistryFindId(Programs[P].Actions, Id);
  if Enabled then A := aaEnabled else A := aaDisabled;
  if (I >= 0) and (Programs[P].Actions.Items[I].Availability = A) then
    Exit(True);
  if Enabled then
    Result := ActionRegistrySetState(Programs[P].Actions, Id, A, '', False, Err)
  else
    Result := ActionRegistrySetState(Programs[P].Actions, Id, A, Reason, False, Err);
  if Result then
    Programs[P].Changed := True
  else
    LastError := Err;
end;

{ Стрічка: «Файл», далі заголовки програми в порядку оголошення, останнім «Вікно». }
procedure BuildMenu(var Wm: TWm; P: LongInt);
var
  Titles: array[0..MenuTitles - 1] of string[31];
  N, I, M, App, Cmd: LongInt;
  Hint: string;
begin
  App := AppFirstUser + P;
  Wm.Apps[App] := Default(TAppMenu);
  WmAppSetName(Wm, App, Programs[P].Name);
  Titles[0] := 'Файл';
  N := 1;
  WmAppSetMenuName(Wm, App, 0, Titles[0]);
  for I := 0 to Programs[P].Actions.Count - 1 do
  begin
    M := 0;
    while (M < N) and (Titles[M] <> Programs[P].Menu[I]) do
      Inc(M);
    if M = N then
    begin
      if N >= MenuTitles - 1 then
        M := 0        { забагато заголовків: дія не губиться, а йде у «Файл» }
      else
      begin
        Titles[N] := Programs[P].Menu[I];
        WmAppSetMenuName(Wm, App, N, Titles[N]);
        Inc(N);
      end;
    end;
    with Programs[P].Actions.Items[I] do
    begin
      if Shortcut.Present then Hint := BindingText(Shortcut.Key, Shortcut.Modifiers) else Hint := '';
      if Availability = aaEnabled then Cmd := CmdAppBase + I else Cmd := MiDisabled;
      WmAppAddItem(Wm, App, M, Caption, Hint, Cmd);
    end;
  end;
  if Wm.Apps[App].MenuCount[0] > 0 then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, 'Закрити вікно', 'Alt+F4', cmClose);
  WmAppSetMenuName(Wm, App, N, 'Вікно');
  WmAppAddItem(Wm, App, N, 'Розгорнути', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, N, 'Наступне вікно', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, N, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, N, 'Увага...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, N, 'Стіл на місце', '', cmHomeView);
  Programs[P].Changed := False;
end;

procedure Redraw(P: LongInt);
begin
  GridClear(Programs[P].Grid);
  Programs[P].Draw(Programs[P].Grid);
end;

{ Після дії чи клавіші: вікно малюється наново, меню складається, якщо змінився стан. }
procedure Refresh(var Wm: TWm; P: LongInt; var Damage: TRegion);
var
  W: LongInt;
begin
  Redraw(P);
  if Programs[P].Changed then
  begin
    BuildMenu(Wm, P);
    if ActiveApp(Wm) = AppFirstUser + P then
      WmMenuReload(Wm);
  end;
  W := WmFindApp(Wm, AppFirstUser + P);
  if W >= 0 then
      RgnAddRect(Damage, MakeRect(Wm.Win[W].X, Wm.Win[W].Y,
        Wm.Win[W].X + Wm.Win[W].W + ShadowPx, Wm.Win[W].Y + Wm.Win[W].H + ShadowPx));
end;

function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
var
  X, Y: LongInt;
begin
  if not Valid(P) then
    Exit(False);
  Redraw(P);
  BuildMenu(Wm, P);
  if WmRaiseApp(Wm, AppFirstUser + P, Damage) then
    Result := True
  else
  begin
    X := (Wm.ScreenW - GridPixelW(Programs[P].Grid)) div 2 + 12 * P;
    Y := (Wm.ScreenH - GridPixelH(Programs[P].Grid)) div 3 + 12 * P;
    Result := WmAddSurface(Wm, X, Y, @Programs[P].Grid, Programs[P].Name, AppFirstUser + P);
  end;
  WmMenuReload(Wm);
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
end;

procedure RunAction(var Wm: TWm; P, I: LongInt; var Damage: TRegion);
begin
  if (I < 0) or (I >= Programs[P].Actions.Count) or
     (Programs[P].Actions.Items[I].Availability <> aaEnabled) then
    Exit;
  Programs[P].Run[I]();
  Refresh(Wm, P, Damage);
end;

function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  P, I: LongInt;
begin
  Result := False;
  P := ActiveApp(Wm) - AppFirstUser;
  if not Valid(P) then
    Exit;
  I := ActionRegistryFindShortcut(Programs[P].Actions, Key, Mods);
  if I >= 0 then
  begin
    RunAction(Wm, P, I, Damage);
    Exit(True);
  end;
  if Assigned(Programs[P].OnKey) and Programs[P].OnKey(Key, Mods) then
  begin
    Refresh(Wm, P, Damage);
    Result := True;
  end;
end;

function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  P, I, N, Top: LongInt;
begin
  Result := False;
  P := ActiveApp(Wm) - AppFirstUser;
  Top := ActiveTop(Wm);
  if (not Valid(P)) or (Top < 0) then
    Exit;
  if (X < Wm.Win[Top].X) or (X >= Wm.Win[Top].X + Wm.Win[Top].W) or
     (Y < Wm.Win[Top].Y) or (Y >= Wm.Win[Top].Y + Wm.Win[Top].H) then
    Exit;
  StarAppClear;
  N := 0;
  { Один промінь завжди лишаємо системній присвяті Шоколадці. }
  for I := 0 to Programs[P].Actions.Count - 1 do
    if (N < StarAppMax - 1) and (Programs[P].Actions.Items[I].Availability = aaEnabled) then
    begin
      StarAppAdd(Programs[P].Actions.Items[I].Caption, saApp + I);
      Inc(N);
    end;
  StarAppAdd('Шоколадці', saDedication);
  Inc(N);
  if N = 0 then
    Exit;
  WmStarOpen(Wm, X, Y, Damage);
  if Wm.StarOpen then
    Wm.StarMenu[0] := stMenuApp;
  Result := Wm.StarOpen;
end;

procedure AppDispatch(var Wm: TWm; var Damage: TRegion);
var
  App, Cmd: LongInt;
begin
  while (Wm.AppCmdN > 0) and AppOwns(Wm.AppCmdApp[0]) and WmTakeAppCmd(Wm, App, Cmd) do
    RunAction(Wm, App - AppFirstUser, Cmd - CmdAppBase, Damage);
end;

end.
