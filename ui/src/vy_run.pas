{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ╤нтерактивний цикл на фреймбуфер╕ Linux (в╕хи M1 ╕ M2, #948): менеджер в╕кон,
  миша й клав╕атура з /dev/input, черга под╕й, малювання лише пошкоджених
  областей, курсор при поданн╕. Якщо задано файл журналу, кожна под╕я
  допису╓ться в нього (формат vy_events), ╕ сеанс можна в╕дтворити
  (vyshnia-m0 --replay) до того самого кадру.
}
unit vy_run;

{$mode objfpc}{$H+}

interface

{ Працю╓, поки процес не зупинять. Поверта╓ текст помилки, якщо не вдалося почати. }
{ Journal: файл для запису под╕й або порожн╕й рядок. }
{ AppPath: програма з поверхнею (fp), що в╕дкрива╓ться в╕кном; порожньо: без не╖. }
function RunDesktop(const Dev, Journal, AppPath: string): string;

implementation

uses
  SysUtils, vy_region, vy_frame, vy_fb, vy_input, vy_wm, vy_scene, vy_events, vy_cmd, vy_core, vy_app, vy_editor, vy_packages, vy_fm,
  vy_cells, vy_proto, vy_proc, vy_screen, vy_settings, vy_clock, vy_galaxy, vy_seed, vy_icons, vy_frametime, vy_install_app, vy_easter, vy_theme, vy_realfs;

const
  AppFp = 4;           { номер програми в TWm.Apps }
  AppCols = 66;
  AppRows = 24;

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
  Ev: array[0..63] of TInEvent;
  Damage: TRegion;
  Scale, OffX, OffY, N, K, FX, FY, Devs, UiScale, CmdId: LongInt;
  Dirty: Boolean;
  Prev: TScreenCfg;
  ConfOn: Boolean;
  SetPath, SetErr: string;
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
  LpDown: Boolean;          { довге натискання: кнопка трима╓ться на м╕сц╕ }
  LpX, LpY: LongInt;
  LpAt: Int64;
  ConfEnd: Int64;
  ConfLeft, Left: LongInt;
  Surf: TSurface;
  Pr: TProc;
  AppOn, AppBtn: Boolean;
  LastCol, LastRow, LastBtn: LongInt;
  AppErr: string;
  EditorFm: TCommander;
  EditorFmTitle: string;

  { В╕кно програми зараз зверху й жодне меню не в╕дкрите: клав╕ш╕ й мишка йдуть ╖й. }
  function AppFocused: Boolean;
  var
    I: LongInt;
  begin
    I := WmFindApp(Wm, AppFp);
    Result := AppOn and Pr.Alive and (I >= 0) and (Wm.MenuSel < 0) and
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

  { Рядки в╕д програми: с╕тка, меню, завершення. }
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

  { true, якщо под╕ю в╕ддано програм╕. }
  function AppTake(const E: TEvent): Boolean;
  var
    I, K, Col, Row, Btn: LongInt;
  begin
    Result := False;
    if (not AppFocused) or (E.Kind = evMouseMenu) then
      Exit;           { зоря належить систем╕, програма ╖╖ не бачить }
    I := WmFindApp(Wm, AppFp);
    if E.Kind = vy_events.evKey then
    begin
      if RegFind(Reg, E.Key, E.Mods) >= 0 then
        Exit;
      { ╓дина система скорочень: сполучення з таблиц╕ викону╓ пункт меню програми }
      K := WmAppKeyCommand(Wm, AppFp, E.Key, E.Mods);
      if K >= 0 then
      begin
        ProcSend(Pr, EvCommand(K));
        Exit(True);
      end;
      if K = -2 then
        Exit(True);        { пункт ╓, але вимкнений: р╕дна клав╕ша програми не д╕╓ }
      K := PhysKey(E.Key, E.Mods);
      if K = 0 then
        Exit;
      ProcSend(Pr, vy_proto.EvKey(K));
      Exit(True);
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
    Result := True;
  end;

  { Курсор програми: кл╕тинка на мить ╕нверту╓ться п╕д час малювання. }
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

  { Полотно й масштаб за ScreenCfg (ADR 0018): виклика╓ться на старт╕ й п╕сля "Застосувати". }
  function Relayout: Boolean;
  var
    CW, CH, S: LongInt;
  begin
    CW := CanvasWidths[ScreenCfg.Canvas];
    CH := CanvasHeights[ScreenCfg.Canvas];
    S := ScreenEffectiveScale(ScreenCfg, D.Info.Width, D.Info.Height);
    if S < 1 then
      Exit(False);
    UiScale := S;
    Wm.DisplayScale := S;
    WmResize(Wm, CW, CH);
    FrameInitScaled(F, CW, CH, S);
    if not FbScale(D.Info, F, Scale, OffX, OffY) then
      Exit(False);
    WmPaintAll(Wm, F);
    Result := True;
  end;

  procedure Present;
  begin
    FrameClone(F, Tmp);
    DrawCursor(Tmp, FX, FY);
    FbShow(D, Tmp);
  end;

  procedure JrWrite(const E: TEvent);
  begin
    if not JrOpen then
      Exit;
    if E.Kind = evMouseMove then
    begin
      PendMove := True;   { рухи злива╓мо: пишемо лише останн╕й перед ╕ншою под╕╓ю }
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

  { П╕сля зм╕ни полотна вказ╕вник ставимо в середину, меж╕ беремо з нового кадру. }
  procedure ResetPointer;
  begin
    Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
    Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
    Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
    Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
    ToFrame(Inp.PX, Inp.PY);
  end;

begin
  { Живий ст╕л на Linux: Командер показу╓ справжн╕ файли, лише для читання. }
  {$IFDEF UNIX}
  FilesReal := True;
  {$ENDIF}
  Result := FbOpen(Dev, D);
  if Result <> '' then
    Exit;
  BuildStartDesktop(Wm, F);   { чистий ст╕л: значки й меню, без демонстрац╕йних в╕кон }
  PackagesRegisterMenu(Wm, Damage);
  { налаштування: стан служби, що пережива╓ перезапуск (ADR 0018) }
  SetPath := SettingsDefaultPath;
  PrefsCollect(Prefs);
  SetErr := SettingsLoad(SetPath, Prefs);
  PrefsApply(Prefs);
  if ThemeError <> '' then
    WriteLn(#$D4#$C5#$CD#$C1' '#$CE#$C5' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$C1' ('#$C4#$A6#$A4' '#$22#$F7#$C9#$DB#$CE#$D1#$22'): ', ThemeError);
  Wm.BgMode := BgMode;
  Wm.BgNegative := BgNegative;
  Wm.IconsShown := True;
  SetLength(Damage, 0);
  WmDockApply(Wm, Damage);
  PackageFs := TRealFs.Create('');
  try
    WmDeskPackagesLoad(Wm, PackageFs, '/bazar');
  finally
    PackageFs.Free;
  end;
  if Wm.DeskPackages.Rejected > 0 then
    WriteLn(#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$A6#$DA' '#$C8#$C9#$C2#$CE#$C9#$CD#$C9' '#$CB#$C1#$D2#$D4#$CB#$C1#$CD#$C9' '#$C1#$C2#$CF' '#$DA#$CE#$C1#$DE#$CB#$C1#$CD#$C9' '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF': ',
      Wm.DeskPackages.Rejected);
  WmIconsRestore(Wm);
  if SetErr <> '' then
    WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' ('#$C4#$A6#$C0#$D4#$D8' '#$D4#$C9#$D0#$CF#$D7#$A6'): ', SetErr);
  { Полотно й масштаб зада╓ людина (ScreenCfg); типове полотно зада╓ зб╕рка. Масштаб за
    замовчуванням найб╕льший ц╕лий, що вм╕щу╓ться в екран. }
  if (ScreenCfg.Canvas < 0) or (ScreenCfg.Canvas >= CanvasCount) then
    ScreenCfgDefault(ScreenCfg);
  if ScreenFitScale(ScreenCfg.Canvas, D.Info.Width, D.Info.Height) < 1 then
    ScreenCfg.Canvas := 0;      { екран замалий для обраного полотна: найменше з наявних }
  if not Relayout then
  begin
    FbClose(D);
    Exit(#$C5#$CB#$D2#$C1#$CE' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$DA#$C1' '#$CB#$C1#$C4#$D2);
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
      WriteLn(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CE#$C5' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$C1': ', AppErr)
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
    AssignFile(Jr, Journal);
    {$I-}
    Append(Jr);
    if IOResult <> 0 then
      Rewrite(Jr);
    {$I+}
    JrOpen := IOResult = 0;
    if not JrOpen then
      WriteLn(#$D6#$D5#$D2#$CE#$C1#$CC' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF': ', Journal);
  end;
  Devs := OpenInput(Inp, D.Info.Width, D.Info.Height);
  Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
  Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
  Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
  Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
  WriteLn(#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7' '#$D7#$D7#$C5#$C4#$C5#$CE#$CE#$D1': ', Devs, '; '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' ', Scale, 'x');
  SetLength(Damage, 0);
  ToFrame(Inp.PX, Inp.PY);
  Present;
  LpDown := False; LpX := 0; LpY := 0; LpAt := 0;
  while True do
  begin
    N := PollInput(Inp, Ev);
    Dirty := False;
    for K := 0 to N - 1 do
    begin
      ToFrame(Ev[K].X, Ev[K].Y);
      if Ev[K].Kind = 3 then
        QueuePush(Q, MakeKey(Ev[K].Key, Ev[K].Mods))
      else
begin
        MouseKind := Ev[K].Kind;
        if (MouseKind = 1) and ClickIsDouble(Clicks, FX, FY, Int64(GetTickCount64)) then
          MouseKind := evMouseDouble;     { друге натискання пари: система в╕дда╓ його окремою под╕╓ю }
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
    if LpDown and (Int64(GetTickCount64) - LpAt >= 600) then
    begin
      LpDown := False;
      QueuePush(Q, MakeMouse(evMouseMenu, LpX, LpY));
    end;
    while QueuePop(Q, Ev1) do
    begin
      JrWrite(Ev1);
      EvA := Ev1;
      if EvA.Kind = evMouseDouble then
        EvA.Kind := evMouseDown;       { програма (fp) про подв╕йне не зна╓: для не╖ це натискання }
      if AppTake(EvA) then
        WmEggWatch(Wm, Ev1, Int64(GetTickCount64), Damage)   { абетка в редактор╕ теж раху╓ться }
      else
        CoreHandle(Wm, Reg, Ev1, Damage);
      Dirty := True;
    end;
    { ╕конки переставлено: м╕сце збер╕га╓ться }
    if Wm.IconsDirty then
    begin
      Wm.IconsDirty := False;
      WmIconsStore(Wm);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { зерно зм╕нено на стор╕нц╕ "Зерно": збер╕га╓ться }
    if Wm.SeedDirty then
    begin
      Wm.SeedDirty := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { "Застосувати" на стор╕нц╕ "Ст╕л": фон ╕ вигляд, збер╕га╓ться }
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
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { виб╕р на стор╕нц╕ "Док" збер╕га╓ться }
    if Wm.DockDirty then
    begin
      Wm.DockDirty := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { "Застосувати" на стор╕нц╕ "Дата й час": формат годинника, збер╕га╓ться }
    if Wm.ClockApply then
    begin
      Wm.ClockApply := False;
      ClockApply(Wm.ClockSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
      Wm.ClockText := '';          { перемалювати зараз же }
    end;
    { "Призначити" на стор╕нц╕ "Доступ агент╕в": проф╕ль уже зм╕нено, збер╕га╓мо }
    if Wm.AccessApply then
    begin
      Wm.AccessApply := False;
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { "Застосувати" на стор╕нц╕ "Миша": д╕╓ одразу й збер╕га╓ться }
    if Wm.MouseApply then
    begin
      Wm.MouseApply := False;
      MouseApply(Wm.MouseDblSel, Wm.MousePtrSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { "Застосувати" на стор╕нц╕ "Клав╕атура": д╕╓ одразу й збер╕га╓ться (в╕дкат не потр╕бен) }
    if Wm.KeyApply then
    begin
      Wm.KeyApply := False;
      RepApply(Wm.KeyDelaySel, Wm.KeyRateSel);
      PrefsCollect(Prefs);
      SetErr := SettingsSave(SetPath, Prefs);
      if SetErr <> '' then
        WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
    end;
    { "Застосувати" у в╕кн╕ "Екран": переклада╓мо полотно й масштаб, лише якщо вм╕щу╓ться }
    if Wm.ScreenApply then
    begin
      Wm.ScreenApply := False;
      if not ConfOn then
        Prev := ScreenCfg;        { до чого повертатись, якщо людина не п╕дтвердить }
      ScreenCfg.Canvas := Wm.ScreenCanvas;
      ScreenCfg.ScaleSel := Wm.ScreenScale;
      if not Relayout then
      begin
        ScreenCfg := Prev;
        Relayout;           { поверта╓мо попередн╕й вигляд }
        ConfOn := False;
      end
      else
      begin
        { людина мусить п╕дтвердити новий вигляд, ╕накше за к╕лька секунд в╕н повернеться }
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
    { в╕кно п╕дтвердження: в╕дпов╕дь людини або к╕нець часу }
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
        SetErr := SettingsSave(SetPath, Prefs);     { п╕дтверджено: лиша╓ться й п╕сля перезапуску }
        if SetErr <> '' then
          WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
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
    { пункти меню програми та ╖╖ закриття в╕кном }
    while WmTakeAppCmd(Wm, K, CmdId) do
    begin
      { Кожна заре╓стрована AppAdopt-команда мусить пройти Крону.
        Нев╕доме джерело не отриму╓ перех╕дного дозволу на виконання. }
      if AppDeclared(K) and not AppCommandDispatch(K, CmdId) then
        Continue;
      if K = AppInstaller then
        InstallerAppCommand(Wm, K, CmdId, Damage)
      else if K = AppDesktop then
      begin
        { Команда запуску також перев╕рена Кроною перед в╕дкриттям в╕кна. }
        if CmdId = PackagesCmdOpen then
          PackagesCommand(Wm, K, CmdId, Damage);
      end
      else if K = AppPackages then
      begin
        { AppCommandDispatch вище вже п╕дтвердив д╕ю в Крон╕.
          Власник Bazar переда╓ ╖╖ до того самого PackagesTake, що й кнопки. }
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
    { Кадр вишн╕ оновлю╓ться чотири рази на секунду, лише коли в╕кно видиме й зверху. }
    if (Wm.AboutId <> 0) and (GetTickCount64 - AboutCheck >= 250) then
    begin
      AboutCheck := GetTickCount64;
      WmAboutTick(Wm, Damage);
    end;
    { годинник у стр╕чц╕: перев╕ря╓мо раз на п╕всекунди, малю╓мо лише коли текст зм╕нився }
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
          WriteLn(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF': ', SetErr);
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
        RgnCoalesce(Damage);   { менше шматк╕в: в╕дс╕кання кошту╓ ст╕льки, ск╕льки ╖х }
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
    if Wm.QuitRequested then
      Break;
    Sleep(8);
  end;
  { чисте завершення: консоль поверта╓ться в текстовий режим, пристро╖ в╕дпущено }
  WriteLn(#$D7#$C9#$C8#$A6#$C4' '#$DA#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$CF#$C0' '#$22#$D7#$C9#$CA#$D4#$C9#$22);
  if AppOn then
  begin
    ProcSend(Pr, EvClose);
    ProcStop(Pr);
  end;
  if JrOpen then
    CloseFile(Jr);
  CloseInput(Inp);
  FbClose(D);
end;

end.
