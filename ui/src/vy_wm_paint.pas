{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Малювання кадру «Вишні»: стіл, вікна, шари, док, меню, зоря, курсор.

  Винесено з vy_wm (крок 11 #1585), щоб менеджер вікон не тримав ще й
  малювання. Типи беруться з vy_wm_types, vy_region, vy_frame, vy_text,
  vy_cells, vy_backdrop, vy_theme, vy_easter і vy_events; готові шари —
  з vy_wm_desk, vy_wm_dock, vy_wm_menu і vy_wm_star; хелпери вікон — з vy_wm
  у реалізації.
}
unit vy_wm_paint;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_cells, vy_backdrop, vy_theme,
  vy_easter, vy_events, vy_galaxy, vy_cherry, vy_layout, vy_wm_desk, vy_wm_dock,
  vy_wm_menu, vy_wm_star, vy_wm_commander, vy_ctrl, vy_dock, vy_fm, vy_wm_about, vy_wm_core;

{ Малювання вікна: кнопки, вміст, рамка, тінь. }
procedure DrawButtons(var F: TFrame; Right, Top: LongInt);
procedure DrawLines(var F: TFrame; const Win: TWindow; Base: LongInt; const Lines: array of string);
procedure DrawCake(var F: TFrame; X, Y, Frame: LongInt);
procedure DrawAbout(var F: TFrame; const Win: TWindow; Base: LongInt);
procedure DrawContent(var F: TFrame; const Win: TWindow; Base: LongInt);
function CanResize(const Win: TWindow): Boolean;
procedure DrawWindow(var F: TFrame; const Win: TWindow; Active: Boolean);

{ Малювання. Damage це область, яку треба перемалювати. }
procedure WmPaint(const Wm: TWm; var F: TFrame; const Damage: TRegion);
procedure WmPaintAll(const Wm: TWm; var F: TFrame);
{ "Вишня на торті": лише спостерігає за подією (клацання по вишні, набір абетки). }
procedure WmEggWatch(var Wm: TWm; const E: TEvent; NowMs: Int64; var Damage: TRegion);
{ Наступний кадр сюрпризу, якщо він грає. }
procedure WmEggTick(var Wm: TWm; var Damage: TRegion);
{ Повне малювання без відсікання: еталон для перевірок. }
procedure WmPaintReference(const Wm: TWm; var F: TFrame);
{ Курсор малюється лише при поданні на екран, у копію кадру. }
procedure DrawCursor(var F: TFrame; X, Y: LongInt);

implementation

uses
  vy_wm;

{ ---- малювання ---- }

procedure DrawButtons(var F: TFrame; Right, Top: LongInt);
var
  Close, Maxi, Mini: LongInt;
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

{ Рядки тексту у вікні: лише ті, що вміщаються по висоті, довгі обрізаються крапками. }
procedure DrawLines(var F: TFrame; const Win: TWindow; Base: LongInt; const Lines: array of string);
var
  I, Y: LongInt;
begin
  for I := 0 to High(Lines) do
  begin
    Y := Base + 5 + I * 12;
    if Y + 7 > Win.Y + Win.H - 2 then
      Break;
    DrawTextUtf8(F, Win.X + 6, Y, FitTextUtf8(Lines[I], Win.W - 12), True);
  end;
end;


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
  DrawTextUtf8(F, Win.X + 80, Base + 8, 'Вишня ' + Win.AboutInfo.Version, True);
  DrawTextUtf8(F, Win.X + 80, Base + 22, 'Полотно ' + Win.AboutInfo.Canvas, True);
  DrawTextUtf8(F, Win.X + 80, Base + 36, 'Масштаб ' + Win.AboutInfo.Scale, True);
  DrawTextUtf8(F, Win.X + 80, Base + 50, Win.AboutInfo.KeyboardMode, True);
  DrawTextUtf8(F, Win.X + 80, Base + 64, 'Розкладка ' + Win.AboutInfo.Keyboard, True);
  DrawTextUtf8(F, Win.X + 80, Base + 78, 'Працює ' + Win.AboutInfo.Uptime, True);
  DrawTextUtf8(F, Win.X + 6, Base + 94, Win.AboutInfo.Cherry, True);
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
    3: DrawLines(F, Win, Base, ['Вишня', 'WSM Desktop', 'Шрифт Вишнева', 'Пам''яті Василя', 'Чебаника']);
    4: DrawLines(F, Win, Base, ['Привіт, світе!', 'Їжак, ґанок, єнот,', 'щука, юшка, яблуко.']);
    5: DrawLines(F, Win, Base, ['1  k alt+tab', '2  k super+up', '3  m 120 40', '4  d', '5  u', '6  k super']);
    6: if Win.Grid <> nil then
         DrawGrid(F, Win.X + 1, Base, Win.Grid^);
    7: if Win.Dlg <> nil then
         DlgPaint(F, Win.X + 1, Base, Win.Dlg^, True);
    8: if Win.Fm <> nil then
         DrawCommander(F, Win.X + 1, Base, Win.W - 2, Win.Y + Win.H - Base - 1, Win.Fm^);
    9: DrawAbout(F, Win, Base);
  end;
end;

{ Розмір міняється у вікон без власної геометрії вмісту (діалог і сітка клітинок мають свою). }
function CanResize(const Win: TWindow): Boolean;
begin
  CanResize := (not Win.Maxed) and (Win.Kind <> 6) and (Win.Kind <> 7) and (Win.Kind <> 9);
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
  FillRect(F, X + 2, Y + 2, X + W + 2, Y + H + 2, PatBlack);   { тінь }
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  HLine(F, X, X + W, Y + 9, True);
  if Active then
    FillRect(F, X + 1, Y + 1, X + W - 1, Y + 9, PatStripes);
  if Win.Title <> '' then
  begin
    T := FitTextUtf8(Win.Title, W - 4 - 28 - 4);
    FillRect(F, X + 4, Y + 1, X + 4 + TextWidthUtf8(T) + 4, Y + 9, PatWhite);   { підкладка назви }
    DrawTextUtf8(F, X + 6, Y + 1, T, True);
  end
  else
  begin
    FillRect(F, X + 4, Y + 1, X + 24, Y + 9, PatWhite);        { місце під назву }
    HLine(F, X + 6, X + 20, Y + 4, True);
  end;
  FillRect(F, X + W - 27, Y + 1, X + W - 1, Y + 9, PatWhite);  { підкладка кнопок }
  DrawButtons(F, X + W - 3, Y + 1);
  DrawContent(F, Win, Base);
  if CanResize(Win) then
  begin
    FillRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 1, Y + H - 1, PatWhite);
    FrameRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 1, Y + H - 1, True);
    FrameRect(F, X + W - GrowPx, Y + H - GrowPx, X + W - 4, Y + H - 4, True);
  end;
end;

const
  CursorRows: array[0..7] of string = (
    '#',
    '##',
    '#.#',
    '#..#',
    '#...#',
    '#....#',
    '#.....#',
    '#######');

function BackView(const Wm: TWm): TBackView;
begin
  BackView.CX := Wm.ScreenW div 2;
  BackView.CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  BackView.Z := WmZoomEff(Wm);
  BackView.GX0 := SarInt64(Wm.CamX, BackView.Z);
  BackView.GY0 := SarInt64(Wm.CamY, BackView.Z);
  BackView.Negative := Wm.BgNegative;
end;

procedure DrawDesktop(var F: TFrame; const Wm: TWm);
var
  I, W, XT, XR: LongInt;
  T: string;
begin
  if Wm.BgMode = bgGalaxy then
    DrawGalaxy(F, BackView(Wm))
  else if Wm.BgMode = bgOrnament then
    DrawOrnament(F, BackView(Wm))
  else if Wm.BgMode = bgCalm then
    FillRect(F, 0, 0, FrameW(F), FrameH(F), CalmPattern)
  else
    FillRect(F, 0, 0, FrameW(F), FrameH(F), DeskPattern);
  DrawDeskIcons(F, Wm);
  DrawDeskPackages(F, Wm);
  if Wm.EggGarden then
    EggDrawGarden(F, MenuBarH);   { на столі, під вікнами: не заважає }
  FillRect(F, 0, 0, FrameW(F), 10, PatWhite);
  HLine(F, 0, FrameW(F), 10, True);
  DrawCherry(F, 3, 0);
  if Wm.MenuName[0] <> '' then
  begin
    { назви меню текстом }
    for I := 0 to MenuTitleCount(Wm) - 1 do
    begin
      XT := MenuTitleX(Wm, I);
      W := TextWidthUtf8(Wm.MenuName[I]);
      if I = Wm.MenuSel then
      begin
        FillRect(F, XT - 3, 0, XT + W + 3, 10, PatBlack);   { вибраний заголовок: інверсія }
        DrawTextUtf8(F, XT, 1, Wm.MenuName[I], False);
      end
      else
        DrawTextUtf8(F, XT, 1, Wm.MenuName[I], True);
    end;
  end
  else
    for I := 0 to DashTitles - 1 do
      if I = Wm.MenuSel then
      begin
        { вибраний заголовок: інверсія }
        FillRect(F, 16 + I * 16, 1, 32 + I * 16, 9, PatBlack);
        HLine(F, 18 + I * 16, 18 + I * 16 + 12, 4, False);
      end
      else
        HLine(F, 18 + I * 16, 18 + I * 16 + 12, 4, True);
  { розгорнуте активне вікно віддає назву й кнопки у стрічку меню }
  if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
  begin
    if Wm.Win[Wm.Count - 1].Title <> '' then
    begin
      T := FitTextUtf8(Wm.Win[Wm.Count - 1].Title, 110);
      DrawTextUtf8(F, FrameW(F) - 31 - TextWidthUtf8(T), 1, T, True);
    end
    else
      HLine(F, FrameW(F) - 50, FrameW(F) - 30, 4, True);
    DrawButtons(F, FrameW(F) - 3, 2);
  end;
  { індикатор розкладки: праворуч у стрічці, лівіше назви розгорнутого вікна }
  XR := FrameW(F) - 5;
  if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
  begin
    XR := FrameW(F) - 36;
    if Wm.Win[Wm.Count - 1].Title <> '' then
      XR := XR - TextWidthUtf8(FitTextUtf8(Wm.Win[Wm.Count - 1].Title, 110)) - 6;
  end;
  if DockHasInfo(Wm) then
    Exit;
  if DockLayoutShow then
  begin
    T := LayoutName(LayoutCur);
    DrawTextUtf8(F, XR - TextWidthUtf8(T), 1, T, True);
    XR := XR - TextWidthUtf8(T) - 8;
  end;
  if Wm.ClockText <> '' then
    DrawTextUtf8(F, XR - TextWidthUtf8(string(Wm.ClockText)), 1, string(Wm.ClockText), True);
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
    { V = Damage & слід вікна; частини сліду не перетинаються }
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
    RgnSubtractRect(V, MenuBarRect(Wm));    { стрічка меню лежить над вікнами, що зсунулись угору (ADR 0020) }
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

{ Док лежить над усім: решту малюємо поза ним, сам док окремо. }
{ Кінець вуса Dir від носика CX, CY. }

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
    { випадаючий список лежить над вікнами, але під доком }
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
  EggDamage(Wm, Damage);    { і після останнього кадру: прибрати сюрприз }
end;

{ Стрілка у справжніх пікселях: контур завтовшки в два фізичні пікселі навколо білої
  середини; вістря в (X, Y). Форма це наш власний багатокутник у одиницях 1/19 висоти. }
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
      { усередині багатокутника: непарне число перетинів променя праворуч }
      Inside := False;
      J := N - 1;
      for I := 0 to N - 1 do
      begin
        if ((PtY[I] > PYf) <> (PtY[J] > PYf)) and
           (PXf < (PtX[J] - PtX[I]) * (PYf - PtY[I]) / (PtY[J] - PtY[I]) + PtX[I]) then
          Inside := not Inside;
        J := I;
      end;
      { відстань до найближчого ребра, у фізичних пікселях }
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

end.
