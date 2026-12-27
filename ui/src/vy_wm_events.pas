{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Події вказівника й діалогів «Вишні»: клік, рух, відпускання, подвійний клік,
  зміна полотна, клавіші й кліки в діалогах.

  Винесено з vy_wm (крок 12 #1585), щоб менеджер вікон не тримав ще й обробку
  подій.
}
unit vy_wm_events;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_windows, vy_wm_core;

{ Подвійне клацання: на назві вікна (поза кнопками) розгортає або повертає вікно, на списку діалогу
  натискає кнопку за замовчуванням. Перше натискання пари оброблено як звичайне. }
procedure WmPointerDouble(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
{ Нове логічне полотно: вікна лишаються на місці, але вміщаються в нього; розгорнуті розтягуються. }
procedure WmResize(var Wm: TWm; AWidth, AHeight: LongInt);
{ Клавіша активному діалогу; True, якщо він її обробив (його вікно додано в Damage). }
function WmDialogKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Клік у вміст діалогу; True, якщо потрапив в елемент (Damage оновлено). }
function WmDialogClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Події вказівника в координатах кадру. Пошкоджена область додається в Damage. }
procedure WmPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmPointerUp(var Wm: TWm);

implementation

uses
  vy_wm, vy_frame, vy_text, vy_cells, vy_ctrl, vy_events, vy_cmd, vy_layout,
  vy_dock, vy_fm, vy_icons, vy_wm_menu, vy_wm_dock, vy_wm_desk, vy_wm_commander,
  vy_wm_star, vy_wm_paint, vy_wm_about, vy_wm_syswin, vy_wm_settings, vy_app;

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

end.
