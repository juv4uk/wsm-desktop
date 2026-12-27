{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Док «Вишні»: смуга внизу екрана з плитками вікон, годинником і розкладкою.

  Винесено з vy_wm (крок 6 #1585), щоб менеджер вікон не тримав ще й док.
  Типи беруться з vy_wm_types, а ActiveTop, WinExtent і WmLayoutDamage — з
  vy_wm у реалізації: інтерфейс vy_wm про цей unit не знає, тож обіг
  замикається лише в реалізації.
}
unit vy_wm_dock;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_cells, vy_dock, vy_layout, vy_wm_core;

function DockRect(const Wm: TWm): TRect;
{ Чи стоять годинник і розкладка в доку: лише в закріпленому, щоб не стрибали зі спливним. }
function DockHasInfo(const Wm: TWm): Boolean;
{ Місця годинника й розкладки в доку. Порожній рядок займає нуль ширини. }
procedure DockInfoLayout(const Wm: TWm; var LayoutX, LayoutW, ClockX, ClockW: LongInt);
{ Правий край, до якого доходять плитки вікон. }
function DockTilesRight(const Wm: TWm): LongInt;
{ Вікно, чия плитка в доку має номер Slot (за зростанням Id). }
function DockWindowAt(const Wm: TWm; Slot: LongInt): LongInt;
procedure DrawDock(var F: TFrame; const Wm: TWm);
{ Висота розгорнутого вікна: екран без стрічки меню й без закріпленого дока. }
function MaxedHeight(const Wm: TWm): LongInt;
procedure DockRecompute(var Wm: TWm; var Damage: TRegion);
procedure DockPin(var Wm: TWm; Pinned: Boolean; var Damage: TRegion);
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);
{ Застосовує вибір людини (vy_dock): закріплює чи відпускає док. }
procedure WmDockApply(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_wm;   { ActiveTop, WinExtent, WmLayoutDamage }

function DockRect(const Wm: TWm): TRect;
begin
  DockRect := MakeRect(0, Wm.ScreenH - DockH, Wm.ScreenW, Wm.ScreenH);
end;

{ Чи стоять годинник і розкладка в доку: лише в закріпленому, щоб не стрибали зі спливним. }
function DockHasInfo(const Wm: TWm): Boolean;
begin
  DockHasInfo := Wm.DockPinned and (DockInfo = dockInfoDock);
end;

{ Місця годинника й розкладки в доку. Порожній рядок займає нуль ширини. }
procedure DockInfoLayout(const Wm: TWm; var LayoutX, LayoutW, ClockX, ClockW: LongInt);
begin
  ClockW := 0;
  if Wm.ClockText <> '' then
    ClockW := TextWidthUtf8(string(Wm.ClockText));
  ClockX := Wm.ScreenW - 5 - ClockW;
  LayoutW := 0;
  if DockLayoutShow then
    LayoutW := TextWidthUtf8(LayoutName(LayoutCur));
  LayoutX := ClockX - LayoutW;
  if ClockW > 0 then
    Dec(LayoutX, 8);
end;

{ Правий край, до якого доходять плитки вікон. }
function DockTilesRight(const Wm: TWm): LongInt;
var
  LX, LW, CX, CW: LongInt;
begin
  DockTilesRight := Wm.ScreenW - 2;
  if not DockHasInfo(Wm) then
    Exit;
  DockInfoLayout(Wm, LX, LW, CX, CW);
  if LX - 6 < DockTilesRight then
    DockTilesRight := LX - 6;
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
  DockWindowAt := -1;
end;

procedure DrawDock(var F: TFrame; const Wm: TWm);
var
  Y0, Slot, Idx, X, Act, P: LongInt;
  LX, LW, CX, CW: LongInt;
  L: string;
begin
  Y0 := Wm.ScreenH - DockH;
  FillRect(F, 0, Y0, Wm.ScreenW, Wm.ScreenH, PatWhite);
  HLine(F, 0, Wm.ScreenW, Y0, True);
  if DockHasInfo(Wm) then
  begin
    DockInfoLayout(Wm, LX, LW, CX, CW);
    if LW > 0 then
      DrawTextUtf8(F, LX, Y0 + 3, LayoutName(LayoutCur), True);
    if CW > 0 then
      DrawTextUtf8(F, CX, Y0 + 3, string(Wm.ClockText), True);
  end;
  Act := ActiveTop(Wm);
  for Slot := 0 to Wm.Count - 1 do
  begin
    X := 4 + Slot * DockPitch;
    if X + DockTileW > DockTilesRight(Wm) then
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
      DrawTextUtf8(F, X + (DockTileW - TextWidthUtf8(L)) div 2, Y0 + 3, L, Idx <> Act);
    end
    else if (not Wm.Win[Idx].Minimized) and (Idx <> Act) then
      HLine(F, X + 3, X + DockTileW - 3, Y0 + 7, True);
  end;
end;

{ Розгортає або відновлює ПЕРЕДНЄ вікно. }
function MaxedHeight(const Wm: TWm): LongInt;
begin
  MaxedHeight := Wm.ScreenH - MenuBarH;
  if Wm.DockPinned then
    Dec(MaxedHeight, DockH);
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

{ Закріплення змінює місце для розгорнутих вікон і дім годинника та розкладки. }
procedure DockPin(var Wm: TWm; Pinned: Boolean; var Damage: TRegion);
var
  I: LongInt;
begin
  Wm.DockPinned := Pinned;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Maxed then
    begin
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      Wm.Win[I].H := MaxedHeight(Wm);
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    end;
  DockRecompute(Wm, Damage);
  WmLayoutDamage(Wm, Damage);
end;

{ Super закріплює або відкріплює док. Спливання при наведенні діє окремо. }
procedure WmDockToggle(var Wm: TWm; var Damage: TRegion);
begin
  DockPin(Wm, not Wm.DockPinned, Damage);
end;

procedure WmDockApply(var Wm: TWm; var Damage: TRegion);
begin
  DockPin(Wm, DockShow = dockAlways, Damage);
  RgnAddRect(Damage, DockRect(Wm));   { зміст дока міг змінитися й без відкриття }
end;

end.
