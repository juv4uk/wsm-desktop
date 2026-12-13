{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Менеджер вікон (віха M1, #948).

  Правила (описані в docs/UI-SYSTEM.md, розділ 3a):
    * вікна впорядковані від заднього до переднього; переднє вікно активне;
    * кнопки «згорнути, розгорнути, закрити» стоять справа в заголовку;
    * клік по вікну піднімає його; тягнути можна за заголовок; кнопка
      «закрити» прибирає вікно (згортання й розгортання ще не зроблені);
    * малювання без заднього буфера: кожне вікно малюється лише у свою ВИДИМУ
      область = прямокутник вікна (разом із тінню) мінус вікна попереду.
      Кожен піксель записується один раз, а перемальовується лише пошкоджена
      область.

  Еталон правильності: результат перемальовування по областях має збігатися
  побайтово з повним малюванням «від заднього до переднього» (WmPaintReference).
}
unit vy_wm;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_frame, vy_text;

const
  WinMax = 16;
  MenuBarH = 11;   { рядки 0..10: стрічка меню й нижня лінія }
  ShadowPx = 2;
  TitleH = 10;
  MenuTitles = 3;
  DockH = 14;         { висота дока: верхня лінія, відступ, плитки 10 пікселів }
  DockTileW = 12;
  DockPitch = 14;
  DockEdgePx = 2;     { смуга внизу екрана, наведення на яку розкриває док }

type
  TWindow = record
    X, Y, W, H: LongInt;
    Kind: LongInt;   { вміст: 0 порожнє, 1 сіра плашка, 2 рядки тексту }
    Maxed: Boolean;  { розгорнуте на весь екран під стрічкою меню }
    SX, SY, SW, SH: LongInt;   { збережена геометрія до розгортання }
    Title: string[31];  { назва; порожня: у сценах без тексту малюється риска }
    Minimized: Boolean; { згорнуте: на екрані його немає, лише плитка в доку }
    Id: LongInt;        { незмінний номер: плитки дока не міняються місцями при підніманні }
  end;

  TWm = record
    ScreenW, ScreenH: LongInt;
    Count: LongInt;
    Win: array[0..WinMax - 1] of TWindow;   { 0 = найдальше, Count-1 = переднє }
    Dragging: Boolean;
    DragDX, DragDY: LongInt;
    MenuSel: LongInt;   { -1 меню закрите, 0..MenuTitles-1 вибраний заголовок }
    DockOpen: Boolean;    { док показано: закріплений або спливає }
    DockPinned: Boolean;  { закріплено клавішею Super: стоїть, поки не натиснуть знову }
    DockHover: Boolean;   { спливає, поки вказівник біля нижнього краю або в доку }
    NextId: LongInt;
    MenuName: array[0..MenuTitles - 1] of string[15];   { порожні: малюються риски }
  end;

procedure WmInit(var Wm: TWm; AWidth, AHeight: LongInt);
function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string = ''): Boolean;
{ Три вікна еталонної сцени M0. }
procedure WmDemoScene(var Wm: TWm);

function WinExtent(const Win: TWindow): TRect;   { описаний прямокутник разом із тінню }
{ Точний слід вікна: тіло й L-подібна тінь (три прямокутники без перетину). }
procedure WinFootprint(const Win: TWindow; out Parts: TRegion);
function WmTopAt(const Wm: TWm; X, Y: LongInt): LongInt;

{ Малювання. Damage це область, яку треба перемалювати. }
procedure WmPaint(const Wm: TWm; var F: TFrame; const Damage: TRegion);
procedure WmPaintAll(const Wm: TWm; var F: TFrame);
{ Повне малювання без відсікання: еталон для перевірок. }
procedure WmPaintReference(const Wm: TWm; var F: TFrame);

{ Події вказівника в координатах кадру. Пошкоджена область додається в Damage. }
procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerUp(var Wm: TWm);

{ Клавіатурні дії (стандартні команди, M2). Нічого не роблять, якщо вікон немає. }
procedure WmCloseTop(var Wm: TWm; var Damage: TRegion);
procedure WmZoomTop(var Wm: TWm; var Damage: TRegion);
procedure WmNextWindow(var Wm: TWm; var Damage: TRegion);
{ Меню: F10 відкриває/закриває, стрілки переходять між заголовками. }
procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);

{ Згортання й док (M3, #948). Згорнуті вікна лежать унизу порядку, активне це
  найвище незгорнуте; ActiveTop = -1, якщо видимих вікон немає. }
function ActiveTop(const Wm: TWm): LongInt;
function DockRect(const Wm: TWm): TRect;
procedure WmMinimizeTop(var Wm: TWm; var Damage: TRegion);
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);

{ Курсор малюється лише при поданні на екран, у копію кадру. }
procedure DrawCursor(var F: TFrame; X, Y: LongInt);

implementation

const
  CherryRows: array[0..8] of string = (
    '.....#...',
    '....#....',
    '...#.....',
    '..#####..',
    '.#######.',
    '##.######',
    '#########',
    '.#######.',
    '..#####..');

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
  Wm.Count := 0;
  Wm.Dragging := False;
  Wm.DragDX := 0;
  Wm.DragDY := 0;
  Wm.MenuSel := -1;
  Wm.DockOpen := False;
  Wm.DockPinned := False;
  Wm.DockHover := False;
  Wm.NextId := 1;
  for I := 0 to MenuTitles - 1 do
    Wm.MenuName[I] := '';
end;

function WmAdd(var Wm: TWm; X, Y, W, H, Kind: LongInt; const Title: string = ''): Boolean;
begin
  if Wm.Count >= WinMax then
    Exit(False);
  Wm.Win[Wm.Count].X := X;
  Wm.Win[Wm.Count].Y := Y;
  Wm.Win[Wm.Count].W := W;
  Wm.Win[Wm.Count].H := H;
  Wm.Win[Wm.Count].Kind := Kind;
  Wm.Win[Wm.Count].Maxed := False;
  Wm.Win[Wm.Count].Title := Title;
  Wm.Win[Wm.Count].Minimized := False;
  Wm.Win[Wm.Count].Id := Wm.NextId;
  Inc(Wm.NextId);
  Inc(Wm.Count);
  Result := True;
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

function DockRect(const Wm: TWm): TRect;
begin
  Result := MakeRect(0, Wm.ScreenH - DockH, Wm.ScreenW, Wm.ScreenH);
end;

{ Вікно, чия плитка в доку має номер Slot (за зростанням Id). }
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
  for I := 1 to 5 do
  begin
    FrameSet(F, Close + I, Top + I, True);
    FrameSet(F, Close + 6 - I, Top + I, True);
  end;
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
    DrawText(F, Win.X + 6, Y, FitText(Lines[I], Win.W - 12), True);
  end;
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
    3: DrawLines(F, Win, Base, ['Вишня', 'Єдина система WSM', 'Шрифт Вишнева', 'Пам''яті Василя', 'Чебаника']);
    4: DrawLines(F, Win, Base, ['Привіт, світе!', 'Їжак, ґанок, єнот,', 'щука, юшка, яблуко.']);
    5: DrawLines(F, Win, Base, ['1  k alt+tab', '2  k ctrl+m', '3  m 120 40', '4  d', '5  u', '6  k super']);
  end;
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
    T := FitText(Win.Title, W - 4 - 28 - 4);
    FillRect(F, X + 4, Y + 1, X + 4 + TextWidth(T) + 4, Y + 9, PatWhite);   { підкладка назви }
    DrawText(F, X + 6, Y + 1, T, True);
  end
  else
  begin
    FillRect(F, X + 4, Y + 1, X + 24, Y + 9, PatWhite);        { місце під назву }
    HLine(F, X + 6, X + 20, Y + 4, True);
  end;
  FillRect(F, X + W - 27, Y + 1, X + W - 1, Y + 9, PatWhite);  { підкладка кнопок }
  DrawButtons(F, X + W - 3, Y + 1);
  DrawContent(F, Win, Base);
end;

procedure DrawDesktop(var F: TFrame; const Wm: TWm);
var
  I, W, XT: LongInt;
  T: string;
begin
  FillRect(F, 0, 0, F.Width, F.Height, PatGray50);
  FillRect(F, 0, 0, F.Width, 10, PatWhite);
  HLine(F, 0, F.Width, 10, True);
  DrawSprite(F, 3, 0, CherryRows);
  if Wm.MenuName[0] <> '' then
  begin
    { назви меню текстом }
    XT := 18;
    for I := 0 to MenuTitles - 1 do
    begin
      W := TextWidth(Wm.MenuName[I]);
      if I = Wm.MenuSel then
      begin
        FillRect(F, XT - 3, 0, XT + W + 3, 10, PatBlack);   { вибраний заголовок: інверсія }
        DrawText(F, XT, 1, Wm.MenuName[I], False);
      end
      else
        DrawText(F, XT, 1, Wm.MenuName[I], True);
      Inc(XT, W + 12);
    end;
  end
  else
    for I := 0 to MenuTitles - 1 do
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
      T := FitText(Wm.Win[Wm.Count - 1].Title, 110);
      DrawText(F, F.Width - 31 - TextWidth(T), 1, T, True);
    end
    else
      HLine(F, F.Width - 50, F.Width - 30, 4, True);
    DrawButtons(F, F.Width - 3, 2);
  end;
end;

procedure DrawDock(var F: TFrame; const Wm: TWm);
var
  Y0, Slot, Idx, X, Act, P: LongInt;
  L: string;
begin
  Y0 := Wm.ScreenH - DockH;
  FillRect(F, 0, Y0, Wm.ScreenW, Wm.ScreenH, PatWhite);
  HLine(F, 0, Wm.ScreenW, Y0, True);
  Act := ActiveTop(Wm);
  for Slot := 0 to Wm.Count - 1 do
  begin
    X := 4 + Slot * DockPitch;
    if X + DockTileW > Wm.ScreenW - 2 then
      Break;   { на кадрі вміщається лише частина плиток }
    Idx := DockWindowAt(Wm, Slot);
    FrameRect(F, X, Y0 + 2, X + DockTileW, Y0 + 12, True);
    if Wm.Win[Idx].Minimized then
      FillRect(F, X + 1, Y0 + 3, X + DockTileW - 1, Y0 + 11, PatGray50)
    else if Idx = Act then
      FillRect(F, X + 1, Y0 + 3, X + DockTileW - 1, Y0 + 11, PatBlack);
    if Wm.Win[Idx].Title <> '' then
    begin
      { перша літера назви посередині плитки }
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
    { V = Damage ∩ слід вікна; частини сліду не перетинаються }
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
    if Length(V) > 0 then
    begin
      F.Clip := V;
      DrawWindow(F, Wm.Win[I], I = Wm.Count - 1);
    end;
    for K := 0 to High(Parts) do
      RgnAddRect(Covered, Parts[K]);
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
procedure WmPaint(const Wm: TWm; var F: TFrame; const Damage: TRegion);
var
  Rest, InDock: TRegion;
begin
  if not Wm.DockOpen then
  begin
    PaintLayers(Wm, F, Damage);
    Exit;
  end;
  Rest := Copy(Damage, 0, Length(Damage));
  RgnSubtractRect(Rest, DockRect(Wm));
  PaintLayers(Wm, F, Rest);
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

procedure WmPaintAll(const Wm: TWm; var F: TFrame);
var
  All: TRegion;
begin
  SetLength(All, 0);
  RgnAddRect(All, MakeRect(0, 0, F.Width, F.Height));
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
      DrawWindow(F, Wm.Win[I], I = Wm.Count - 1);
  if Wm.DockOpen then
    DrawDock(F, Wm);
end;

procedure DrawCursor(var F: TFrame; X, Y: LongInt);
begin
  F.ClipOn := False;
  DrawSprite(F, X, Y, CursorRows);
end;

{ ---- події ---- }

function MenuBarRect(const Wm: TWm): TRect;
begin
  Result := MakeRect(0, 0, Wm.ScreenW, MenuBarH);
end;

procedure Raise_(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  Saved: TWindow;
  I: LongInt;
  OldTopMaxed: Boolean;
begin
  if Idx = Wm.Count - 1 then
    Exit;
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
  RgnAddRect(Damage, MenuBarRect(Wm));
  if Wm.DockOpen then
    RgnAddRect(Damage, DockRect(Wm));
  if Wm.Count > 0 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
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
  { нове активне вікно: заголовок міняє вигляд }
  if ActiveTop(Wm) >= 0 then
    RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 1]));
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
end;

{ Розгортає або відновлює ПЕРЕДНЄ вікно. }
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
    Wm.Win[Top].H := Wm.ScreenH - MenuBarH;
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
  RgnAddRect(Damage, WinExtent(Wm.Win[Top]));
  RgnAddRect(Damage, MenuBarRect(Wm));
end;

procedure DockRecompute(var Wm: TWm; var Damage: TRegion); forward;

procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  Idx, Slot: LongInt;
  Win: TWindow;
  Right: LongInt;
begin
  { стрічка меню: кнопки розгорнутого переднього вікна }
  if Y < MenuBarH then
  begin
    if (ActiveTop(Wm) >= 0) and Wm.Win[Wm.Count - 1].Maxed then
    begin
      Right := Wm.ScreenW - 3;
      if (Y >= 2) and (Y < 9) then
      begin
        if (X >= Right - 8) and (X < Right - 1) then
          RemoveWindow(Wm, Wm.Count - 1, Damage)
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
    Slot := (X - 4) div DockPitch;
    if (X >= 4) and ((X - 4) mod DockPitch < DockTileW) and (Slot < Wm.Count) and
       (Y >= Wm.ScreenH - DockH + 2) and (Y < Wm.ScreenH - DockH + 12) and
       (4 + Slot * DockPitch + DockTileW <= Wm.ScreenW - 2) then
    begin
      Idx := DockWindowAt(Wm, Slot);
      if Wm.Win[Idx].Minimized then
        RestoreWindow(Wm, Idx, Damage)
      else
        Raise_(Wm, Idx, Damage);
    end;
    Exit;
  end;
  Idx := WmTopAt(Wm, X, Y);
  if Idx < 0 then
    Exit;
  Win := Wm.Win[Idx];
  if not Win.Maxed then
  begin
    { кнопка «закрити» }
    if (X >= Win.X + Win.W - 11) and (X < Win.X + Win.W - 4) and
       (Y >= Win.Y + 1) and (Y < Win.Y + 8) then
    begin
      RemoveWindow(Wm, Idx, Damage);
      Exit;
    end;
    { кнопка «згорнути» }
    if (X >= Win.X + Win.W - 27) and (X < Win.X + Win.W - 20) and
       (Y >= Win.Y + 1) and (Y < Win.Y + 8) then
    begin
      Raise_(Wm, Idx, Damage);
      MinimizeTop(Wm, Damage);
      Exit;
    end;
    { кнопка «розгорнути» }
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
  if not Wm.Dragging then
  begin
    { спливання: вказівник біля нижнього краю розкриває док, у доку тримає його }
    Wm.DockHover := (Y >= Wm.ScreenH - DockEdgePx) or
                    (Wm.DockHover and RectContains(DockRect(Wm), X, Y));
    DockRecompute(Wm, Damage);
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

{ Super закріплює або відкріплює док. Спливання при наведенні діє окремо. }
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);
begin
  Wm.DockPinned := not Wm.DockPinned;
  DockRecompute(Wm, Damage);
end;

procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Wm.MenuSel := 0
  else
    Wm.MenuSel := -1;
  RgnAddRect(Damage, MenuBarRect(Wm));
end;

procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  Wm.MenuSel := (Wm.MenuSel + Dir + MenuTitles) mod MenuTitles;
  RgnAddRect(Damage, MenuBarRect(Wm));
end;

procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  Wm.MenuSel := -1;
  RgnAddRect(Damage, MenuBarRect(Wm));
end;

end.
