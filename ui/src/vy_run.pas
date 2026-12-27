{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Інтерактивний цикл на фреймбуфері Linux (віхи M1 і M2, #948): менеджер вікон,
  миша й клавіатура з /dev/input, черга подій, малювання лише пошкоджених
  областей, курсор при поданні. Якщо задано файл журналу, кожна подія
  дописується в нього (формат vy_events), і сеанс можна відтворити
  (vyshnia-m0 --replay) до того самого кадру.
}
unit vy_run;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

{ Працює, поки процес не зупинять. Повертає текст помилки, якщо не вдалося почати. }
{ Journal: файл для запису подій або порожній рядок. }
{ AppPath: програма з поверхнею (fp), що відкривається вікном; порожньо: без неї. }
function RunDesktop(const Dev, Journal, AppPath: string): string;

var
  DesktopAgent: Boolean;   { --agent: стіл слухає локальний MCP (vy_agent_host) }

implementation

uses
  vy_wm_about, vy_wm_types,
  SysUtils, vy_region, vy_frame, vy_fb, vy_input, vy_wm_settings, vy_wm_screen, vy_idle, vy_scene, vy_events, vy_cmd, vy_core, vy_app, vy_editor, vy_packages, vy_fm,
  vy_cells, vy_proto, vy_proc, vy_screen, vy_settings, vy_clock, vy_galaxy, vy_seed, vy_icons, vy_frametime, vy_install_app, vy_easter, vy_theme, vy_realfs, vy_x11, vy_agent_host, vy_wm_menu, vy_wm_dock, vy_wm_commander, vy_wm_desk, vy_wm_paint, vy_wm_events, vy_wm_windows, vy_wm_core;

const
  AppFp = 4;           { номер програми в TWm.Apps }
  AppCols = 66;
  AppRows = 24;

const
  XWindowWidth = 960;    { точка в точку, як екран QEMU }
  XWindowHeight = 540;

function RunDesktop(const Dev, Journal, AppPath: string): string;
var
  Q: TEventQueue;
  Reg: TCmdRegistry;
  Ev1: TEvent;
  Jr: TextFile;
  JrOpen, PendMove: Boolean;
  PendX, PendY: LongInt;
  D: TFbDev;
  F, Tmp: TFrame;
  Wm: TWm;
  PackageFs: TRealFs;
  Inp: TInput;
  X11: TX11;
  UseX11: Boolean;          { Dev це дисплей (":0"): вікно замість фреймбуфера }
  Ev: array[0..63] of TInEvent;
  Damage: TRegion;
  Scale, OffX, OffY, N, K, FX, FY, Devs, CmdId: LongInt;
  Dirty: Boolean;
  Prev: TScreenCfg;
  ConfOn: Boolean;
  SetPath, SetErr: string;
  Idle: TIdle;
  IdleSaved: LongInt;
  PointerWas: Boolean;
  Prefs: TPrefs;
  Clicks: TClickTracker;
  ClockCheck: QWord;
  AboutCheck: QWord;
  EggCheck: QWord;
  EggY, EggMo, EggD, EggH, EggMi, EggS, EggZone: LongInt;
  FrameT0: Int64;
  Painted: Boolean;
  ClockNew: string;
  EvA: TEvent;
  MouseKind: LongInt;
  LpDown: Boolean;          { довге натискання: кнопка тримається на місці }
  LpX, LpY: LongInt;
  LpAt: Int64;
  ConfEnd: Int64;
  ConfLeft, Left: LongInt;
  Surf: TSurface;
  Pr: TProc;
  AppOn, AppBtn: Boolean;
  LastCol, LastRow, LastBtn: LongInt;
  AppErr: string;
  EditorFm: PCommander;
  EditorFmTitle: string;

  { Вікно програми зараз зверху й жодне меню не відкрите: клавіші й мишка йдуть їй. }
  function AppFocused: Boolean;
  var
    I: LongInt;
  begin
    I := WmFindApp(Wm, AppFp);
    AppFocused := AppOn and Pr.Alive and (I >= 0) and (Wm.MenuSel < 0) and
      (KeyTop(Wm) = I) and not Wm.Win[I].Minimized;
  end;

  procedure AppDamage(var Dmg: TRegion);
  var
    I: LongInt;
  begin
    I := WmFindApp(Wm, AppFp);
    if I < 0 then
      Exit;
    RgnAddRect(Dmg, MakeRect(Wm.Win[I].X + 1, Wm.Win[I].Y + TitleH,
      Wm.Win[I].X + 1 + GridPixelW(Surf.Grid), Wm.Win[I].Y + TitleH + GridPixelH(Surf.Grid)));
  end;

  { Рядки від програми: сітка, меню, завершення. }
  procedure PumpApp;
  var
    L: string;
    N: LongInt;
  begin
    if not AppOn then
      Exit;
    N := 0;
    while (N < 400) and ProcLine(Pr, L) do
    begin
      SurfApply(Surf, L);
      Inc(N);
    end;
    if Surf.Dirty then
    begin
      Surf.Dirty := False;
      AppDamage(Damage);
      Dirty := True;
    end;
    if Surf.MenuReady then
    begin
      Surf.MenuReady := False;
      Surf.Menu.Name := 'Free Pascal';
      WmAppReplaceMenu(Wm, AppFp, Surf.Menu, Damage);
      Dirty := True;
    end;
    ProcPoll(Pr);
    if Surf.CloseRequested or not Pr.Alive then
    begin
      WmCloseApp(Wm, AppFp, Damage);
      ProcStop(Pr);
      AppOn := False;
      Dirty := True;
    end;
  end;

  { true, якщо подію віддано програмі. }
  function AppTake(const E: TEvent): Boolean;
  var
    I, K, Col, Row, Btn: LongInt;
  begin
    AppTake := False;
    if (not AppFocused) or (E.Kind = evMouseMenu) then
      Exit;           { зоря належить системі, програма її не бачить }
    I := WmFindApp(Wm, AppFp);
    if E.Kind = vy_events.evKey then
    begin
      if RegFind(Reg, E.Key, E.Mods) >= 0 then
        Exit;
      { єдина система скорочень: сполучення з таблиці виконує пункт меню програми }
      K := WmAppKeyCommand(Wm, AppFp, E.Key, E.Mods);
      if K >= 0 then
      begin
        ProcSend(Pr, EvCommand(K));
        AppTake := True; Exit;
      end;
      if K = -2 then
        begin AppTake := True; Exit; end;        { пункт є, але вимкнений: рідна клавіша програми не діє }
      K := PhysKey(E.Key, E.Mods);
      if K = 0 then
        Exit;
      ProcSend(Pr, vy_proto.EvKey(K));
      AppTake := True; Exit;
    end;
    Col := (E.X - (Wm.Win[I].X + 1));
    Row := (E.Y - (Wm.Win[I].Y + TitleH));
    if (Col < 0) or (Row < 0) or (Col >= GridPixelW(Surf.Grid)) or (Row >= GridPixelH(Surf.Grid)) then
    begin
      if (E.Kind = evMouseUp) and AppBtn then
      begin
        AppBtn := False;
        ProcSend(Pr, EvMouse(LastCol, LastRow, 0));
      end;
      Exit;
    end;
    Col := Col div CellW;
    Row := Row div CellH;
    if E.Kind = evMouseDown then AppBtn := True
    else if E.Kind = evMouseUp then AppBtn := False;
    if AppBtn then Btn := 1 else Btn := 0;
    if (Col <> LastCol) or (Row <> LastRow) or (Btn <> LastBtn) or (E.Kind <> evMouseMove) then
    begin
      LastCol := Col; LastRow := Row; LastBtn := Btn;
      ProcSend(Pr, EvMouse(Col, Row, Btn));
    end;
    AppTake := True;
  end;

  { Курсор програми: клітинка на мить інвертується під час малювання. }
  procedure FlipCursor;
  var
    Idx: LongInt;
  begin
    if not (AppOn and Surf.CurVisible) then
      Exit;
    if (Surf.CurX < 0) or (Surf.CurY < 0) or (Surf.CurX >= Surf.Grid.Cols) or
       (Surf.CurY >= Surf.Grid.Rows) then
      Exit;
    Idx := Surf.CurY * GridColsMax + Surf.CurX;
    Surf.Grid.Cell[Idx].Attr := Surf.Grid.Cell[Idx].Attr xor AttrInverse;
  end;

  { Полотно й масштаб за ScreenCfg (ADR 0018): викликається на старті й після "Застосувати". }
  function Relayout: Boolean;
  var
    CW, CH, S: LongInt;
  begin
    CW := CanvasWidths[ScreenCfg.Canvas];
    CH := CanvasHeights[ScreenCfg.Canvas];
    S := ScreenEffectiveScale(ScreenCfg, D.Info.Width, D.Info.Height);
    if S < 1 then
      begin Relayout := False; Exit; end;
    Wm.DisplayScale := S;
    WmResize(Wm, CW, CH);
    FrameInitScaled(F, CW, CH, S);
    if not FbScale(D.Info, F, Scale, OffX, OffY) then
      begin Relayout := False; Exit; end;
    WmPaintAll(Wm, F);
    Relayout := True;
  end;

  procedure Present;
  begin
    FrameClone(F, Tmp);
    if Idle.Blank then
      FillRect(Tmp, 0, 0, Wm.ScreenW, Wm.ScreenH, PatBlack)
    else if not Idle.PointerHidden then
      DrawCursor(Tmp, FX, FY);
    if UseX11 then
      X11Show(X11, Tmp)
    else
      FbShow(D, Tmp);
  end;

  procedure CloseScreen;
  begin
    if UseX11 then
      X11Close(X11)
    else
      FbClose(D);
  end;

  procedure JrWrite(const E: TEvent);
  begin
    if not JrOpen then
      Exit;
    if E.Kind = evMouseMove then
    begin
      PendMove := True;   { рухи зливаємо: пишемо лише останній перед іншою подією }
      PendX := E.X;
      PendY := E.Y;
      Exit;
    end;
    if PendMove then
    begin
      WriteLn(Jr, 'm ', PendX, ' ', PendY);
      PendMove := False;
    end;
    WriteLn(Jr, EventToLine(E));
    Flush(Jr);
  end;

  procedure ToFrame(PX, PY: LongInt);
  begin
    FX := ((PX - OffX) div Scale) div F.Scale;
    FY := ((PY - OffY) div Scale) div F.Scale;
    if FX < 0 then FX := 0;
    if FY < 0 then FY := 0;
    if FX >= FrameW(F) then FX := FrameW(F) - 1;
    if FY >= FrameH(F) then FY := FrameH(F) - 1;
  end;

  { Після зміни полотна вказівник ставимо в середину, межі беремо з нового кадру. }
  procedure ResetPointer;
  begin
    Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
    Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
    Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
    Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
    ToFrame(Inp.PX, Inp.PY);
  end;

begin
  { Живий стіл на Linux: Командер показує справжні файли, лише для читання. }
  {$IFDEF UNIX}
  FilesReal := True;
  {$ENDIF}
  UseX11 := X11IsDisplay(Dev);
  if UseX11 then
  begin
    FillChar(D, SizeOf(D), 0);
    RunDesktop := X11Open(Dev, XWindowWidth, XWindowHeight, X11, Inp);
    D.Info := X11.Info;
  end
  else
    RunDesktop := FbOpen(Dev, D);
  if RunDesktop <> '' then
    Exit;
  BuildStartDesktop(Wm, F);   { чистий стіл: значки й меню, без демонстраційних вікон }
  PackagesRegisterMenu(Wm, Damage);
  { налаштування: стан служби, що переживає перезапуск (ADR 0018) }
  SetPath := SettingsDefaultPath;
  PrefsCollect(Prefs);
  SetErr := SettingsLoad(SetPath, Prefs);
  PrefsApply(Prefs);
  IdleSaved := IdleMinutes;
  if ThemeError <> '' then
    WriteLn('тема не застосована (діє "Вишня"): ', ThemeError);
  Wm.BgMode := BgMode;
  Wm.BgNegative := BgNegative;
  Wm.IconsShown := True;
  SetLength(Damage, 0);
  WmDockApply(Wm, Damage);
  RealFsInit(PackageFs, '');
  WmDeskPackagesLoad(Wm, RealFsAsFs(PackageFs), '/bazar');
  if Wm.DeskPackages.Rejected > 0 then
    WriteLn('пакетів із хибними картками або значками пропущено: ',
      Wm.DeskPackages.Rejected);
  WmIconsRestore(Wm);
  if SetErr <> '' then
    WriteLn('налаштування не прочитано (діють типові): ', SetErr);
  { Полотно й масштаб задає людина (ScreenCfg); типове полотно задає збірка. Масштаб за
    замовчуванням найбільший цілий, що вміщується в екран. }
  if (ScreenCfg.Canvas < 0) or (ScreenCfg.Canvas >= CanvasCount) then
    ScreenCfgDefault(ScreenCfg);
  if ScreenFitScale(ScreenCfg.Canvas, D.Info.Width, D.Info.Height) < 1 then
    ScreenCfg.Canvas := 0;      { екран замалий для обраного полотна: найменше з наявних }
  if not Relayout then
  begin
    CloseScreen;
    RunDesktop := 'екран менший за кадр'; Exit;
  end;
  RegInit(Reg);
  RegisterStandard(Reg);
  QueueInit(Q);
  AppOn := False;
  AppBtn := False;
  ConfOn := False;
  FillChar(Clicks, SizeOf(Clicks), 0);
  ClockCheck := 0;
  AboutCheck := 0;
  EggCheck := 0;
  FrameT0 := 0;
  Painted := False;
  LastCol := -1; LastRow := -1; LastBtn := 0;
  FillChar(Pr, SizeOf(Pr), 0);
  if AppPath <> '' then
  begin
    SurfInit(Surf, AppCols, AppRows);
    AppErr := ProcStart(Pr, AppPath, AppCols, AppRows);
    if AppErr <> '' then
      WriteLn('програма не запущена: ', AppErr)
    else
    begin
      AppOn := True;
      WmAppSetName(Wm, AppFp, 'Free Pascal');
      WmAddSurface(Wm, 8, 14, @Surf.Grid, 'Free Pascal', AppFp);
      WmMenuReload(Wm);
      WmPaintAll(Wm, F);
    end;
  end;
  JrOpen := False;
  PendMove := False;
  if Journal <> '' then
  begin
    Assign(Jr, Journal);
    {$I-}
    Append(Jr);
    if IOResult <> 0 then
      Rewrite(Jr);
    {$I+}
    JrOpen := IOResult = 0;
    if not JrOpen then
      WriteLn('журнал не відкрито: ', Journal);
  end;
  if UseX11 then
    Devs := Inp.N
  else
    Devs := OpenInput(Inp, D.Info.Width, D.Info.Height);
  Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
  Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
  Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
  Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
  WriteLn('пристроїв введення: ', Devs, '; масштаб ', Scale, 'x');
  if DesktopAgent then
  begin
    AppErr := AgentListen;
    AgentProtect(SetPath);
    if AppErr <> '' then
      WriteLn('агент не підключений: ', AppErr)
    else
      WriteLn('агент може під''єднатися: ', AgentSocketPath);
  end;
  SetLength(Damage, 0);
  ToFrame(Inp.PX, Inp.PY);
  Present;
  LpDown := False; LpX := 0; LpY := 0; LpAt := 0;
  IdleStart(Idle, FtNowUs);
  while True do
  begin
    if UseX11 then
    begin
      X11Pump(X11);
      if X11.CloseRequested then
        Break;
    end;
    N := PollInput(Inp, Ev);
    Dirty := UseX11 and not X11.ShownValid;   { сервер просить перемалювати }
    for K := 0 to N - 1 do
    begin
      ToFrame(Ev[K].X, Ev[K].Y);
      if Ev[K].Kind = 3 then
        QueuePush(Q, MakeKey(Ev[K].Key, Ev[K].Mods))
      else
begin
        MouseKind := Ev[K].Kind;
        if (MouseKind = 1) and ClickIsDouble(Clicks, FX, FY, Int64(GetTickCount64)) then
          MouseKind := evMouseDouble;     { друге натискання пари: система віддає його окремою подією }
        QueuePush(Q, MakeMouse(MouseKind, FX, FY));
        { довге натискання (сенсор): тримають понад 600 мс майже без руху: те саме, що права кнопка }
        if MouseKind = 1 then
        begin
          LpDown := True;
          LpX := FX;
          LpY := FY;
          LpAt := Int64(GetTickCount64);
        end
        else if (MouseKind = 0) and ((Abs(FX - LpX) > 4) or (Abs(FY - LpY) > 4)) then
          LpDown := False
        else if MouseKind <> 0 then
          LpDown := False;
      end;
    end;
    if DesktopAgent then
    begin
      AgentPoll(Wm, F);                 { кадр уже намальований попереднім обертом }
      if AgentPop(Wm, Ev1) then
      begin
        if Ev1.Kind <> vy_events.evKey then
        begin
          FX := Ev1.X;
          FY := Ev1.Y;
        end;
        IdleEvent(Idle, Ev1.Kind, FtNowUs);   { агент будить, але його дія проходить }
        QueuePush(Q, Ev1);
      end;
      if AgentApply(Wm, Damage) then
        Dirty := True;
    end;
    if LpDown and (Int64(GetTickCount64) - LpAt >= 600) then
    begin
      LpDown := False;
      QueuePush(Q, MakeMouse(evMouseMenu, LpX, LpY));
    end;
    while QueuePop(Q, Ev1) do
    begin
      PointerWas := Idle.PointerHidden;
      { перша дія на згаслому екрані лише будить }
      if IdleEvent(Idle, Ev1.Kind, FtNowUs) then
      begin
        Dirty := True;
        Continue;
      end;
      if PointerWas <> Idle.PointerHidden then
        Dirty := True;
      JrWrite(Ev1);
      EvA := Ev1;
      if EvA.Kind = evMouseDouble then
        EvA.Kind := evMouseDown;       { програма (fp) про подвійне не знає: для неї це натискання }
      if AppTake(EvA) then
        WmEggWatch(Wm, Ev1, Int64(GetTickCount64), Damage)   { абетка в редакторі теж рахується }
      else
        CoreHandle(Wm, Reg, Ev1, Damage);
      Dirty := True;
    end;
    { іконки переставлено: місце зберігається }
    if Wm.IconsDirty then
    begin
      Wm.IconsDirty := False;
      WmIconsStore(Wm);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { зерно змінено на сторінці "Зерно": зберігається }
    if Wm.SeedDirty then
    begin
      Wm.SeedDirty := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { "Застосувати" на сторінці "Стіл": фон і вигляд, зберігається }
    if Wm.DeskApply then
    begin
      Wm.DeskApply := False;
      BgApply(Wm.DeskBgSel, Wm.DeskViewSel = 1);
      IconStyleApply(Wm.DeskIconSel);
      Wm.BgMode := BgMode;
      Wm.BgNegative := BgNegative;
      RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { вибір на сторінці "Док" зберігається }
    if Wm.DockDirty then
    begin
      Wm.DockDirty := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { "Застосувати" на сторінці "Дата й час": формат годинника, зберігається }
    if Wm.ClockApply then
    begin
      Wm.ClockApply := False;
      ClockApply(Wm.ClockSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
      Wm.ClockText := '';          { перемалювати зараз же }
    end;
    { "Призначити" на сторінці "Доступ агентів": профіль уже змінено, зберігаємо }
    if Wm.AccessApply then
    begin
      Wm.AccessApply := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { "Застосувати" на сторінці "Миша": діє одразу й зберігається }
    if Wm.MouseApply then
    begin
      Wm.MouseApply := False;
      MouseApply(Wm.MouseDblSel, Wm.MousePtrSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { "Застосувати" на сторінці "Клавіатура": діє одразу й зберігається (відкат не потрібен) }
    if Wm.KeyApply then
    begin
      Wm.KeyApply := False;
      RepApply(Wm.KeyDelaySel, Wm.KeyRateSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    { "Застосувати" у вікні "Екран": перекладаємо полотно й масштаб, лише якщо вміщується }
    if Wm.ScreenApply then
    begin
      Wm.ScreenApply := False;
      if not ConfOn then
        Prev := ScreenCfg;        { до чого повертатись, якщо людина не підтвердить }
      ScreenCfg.Canvas := Wm.ScreenCanvas;
      ScreenCfg.ScaleSel := Wm.ScreenScale;
      if not Relayout then
      begin
        ScreenCfg := Prev;
        Relayout;           { повертаємо попередній вигляд }
        ConfOn := False;
      end
      else
      begin
        { людина мусить підтвердити новий вигляд, інакше за кілька секунд він повернеться }
        ConfOn := True;
        ConfEnd := Int64(GetTickCount64) + ScreenConfirmSeconds * 1000;
        ConfLeft := ScreenConfirmSeconds;
        WmScreenConfirmOpen(Wm, ScreenConfirmSeconds, Damage);
      end;
      ResetPointer;
      WmPaintAll(Wm, F);
      SetLength(Damage, 0);
      Dirty := True;
    end;
    { вікно підтвердження: відповідь людини або кінець часу }
    if ConfOn then
    begin
      K := WmScreenConfirmTake(Wm, Damage);
      if K >= 0 then
        Dirty := True;
      Left := ScreenRevertSeconds(Int64(GetTickCount64), ConfEnd);
      if (K = 1) then
      begin
        ConfOn := False;
        PrefsCollect(Prefs);
        SetErr := SettingsSave(SetPath, Prefs);     { підтверджено: лишається й після перезапуску }
        if SetErr <> '' then
          WriteLn('налаштування не збережено: ', SetErr);
      end
      else if (K = 2) or (Left = 0) then
      begin
        WmScreenConfirmClose(Wm, Damage);
        ConfOn := False;
        ScreenCfg := Prev;
        Relayout;
        ResetPointer;
        WmPaintAll(Wm, F);
        SetLength(Damage, 0);
        Dirty := True;
      end
      else if Left <> ConfLeft then
      begin
        ConfLeft := Left;
        WmScreenConfirmTick(Wm, Left, Damage);
        Dirty := True;
      end;
    end;
    { пункти меню програми та її закриття вікном }
    while WmTakeAppCmd(Wm, K, CmdId) do
    begin
      { Кожна зареєстрована AppAdopt-команда мусить пройти Крону.
        Невідоме джерело не отримує перехідного дозволу на виконання. }
      if AppDispatchCommand(Wm, K, CmdId, Damage) then
        Continue;
      if AppDeclared(K) and not AppCommandDispatch(K, CmdId) then
        Continue;
      if K = AppInstaller then
        InstallerAppCommand(Wm, K, CmdId, Damage)
      else if K = AppDesktop then
      begin
        { Команда запуску також перевірена Кроною перед відкриттям вікна. }
        if CmdId = PackagesCmdOpen then
          PackagesCommand(Wm, K, CmdId, Damage);
      end
      else if K = AppPackages then
      begin
        { AppCommandDispatch вище вже підтвердив дію в Кроні.
          Власник Bazar передає її до того самого PackagesTake, що й кнопки. }
        if PackagesCommand(Wm, K, CmdId, Damage) then
          PackagesTake(Wm, Damage);
      end
      else if K = AppEditor then
      begin
        if CmdId = EditorCmdOpen then
        begin
          EditorFm := FilesCommander(EditorFmTitle);
          WmOpenCommander(Wm, EditorFm, EditorFmTitle, Damage);
        end
        else
          EditorCommand(Wm, CmdId, Damage);
      end
      else if (not AppDeclared(K)) and AppOn and (K = AppFp) then
        ProcSend(Pr, EvCommand(CmdId - CmdAppBase));
    end;
    EditorPump(Wm, Damage);
    if AppOn and (WmFindApp(Wm, AppFp) < 0) then
    begin
      ProcSend(Pr, EvClose);
      ProcStop(Pr);
      AppOn := False;
    end;
    PumpApp;
    { Кадр вишні оновлюється чотири рази на секунду, лише коли вікно видиме й зверху. }
    if (Wm.AboutId <> 0) and (GetTickCount64 - AboutCheck >= 250) then
    begin
      AboutCheck := GetTickCount64;
      WmAboutTick(Wm, Damage);
    end;
    { годинник у стрічці: перевіряємо раз на півсекунди, малюємо лише коли текст змінився }
    if GetTickCount64 - ClockCheck >= 500 then
    begin
      ClockCheck := GetTickCount64;
      ClockNowParts(EggY, EggMo, EggD, EggH, EggMi, EggS, EggZone);
      if Wm.EggGarden <> EggSeasonGarden(EggMo, EggD) then
      begin
        Wm.EggGarden := not Wm.EggGarden;
        WmPaintAll(Wm, F);
        Dirty := True;
      end;
      if EggDate(Wm.Egg, EggY, EggMo, EggD) then
      begin
        PrefsCollect(Prefs);
        SetErr := SettingsSave(SetPath, Prefs);
        if SetErr <> '' then
          WriteLn('налаштування не збережено: ', SetErr);
      end;
      ClockNew := ClockNowText;
      if ClockNew <> string(Wm.ClockText) then
      begin
        Wm.ClockText := ClockNew;
        WmLayoutDamage(Wm, Damage);
      end;
    end;
    if (Wm.Egg.Kind <> eeNone) and (GetTickCount64 - EggCheck >= EggTickMs) then
    begin
      EggCheck := GetTickCount64;
      WmEggTick(Wm, Damage);
      Dirty := True;
    end;
    if Length(Damage) > 0 then
    begin
      if Length(Damage) > 4 then
        RgnCoalesce(Damage);   { менше шматків: відсікання коштує стільки, скільки їх }
      FrameT0 := FtNowUs;
      FlipCursor;
      WmPaint(Wm, F, Damage);
      FlipCursor;
      SetLength(Damage, 0);
      Painted := True;
    end;
    if Dirty then
      Present;
    if Painted then
    begin
      FtRecord(FtNowUs - FrameT0);        { малювання разом з виведенням (ADR 0023) }
      Painted := False;
    end;
    if not ConfOn and IdleTick(Idle, FtNowUs) then
      Present;
    if IdleSaved <> IdleMinutes then
    begin
      IdleSaved := IdleMinutes;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn('налаштування не збережено: ', SetErr);
    end;
    if Wm.QuitRequested then
      Break;
    Sleep(8);
  end;
  { чисте завершення: консоль повертається в текстовий режим, пристрої відпущено }
  WriteLn('вихід за командою "вийти"');
  if AppOn then
  begin
    ProcSend(Pr, EvClose);
    ProcStop(Pr);
  end;
  if JrOpen then
    Close(Jr);
  AgentClose;
  CloseInput(Inp);
  CloseScreen;
end;

end.
