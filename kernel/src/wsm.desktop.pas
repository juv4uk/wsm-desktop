{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стіл «Вишні» в ядрі: той самий vy_wm і vy_core, що й на хості (#1326/#1484).
  Kernel input лише адаптується до спільного TEvent; політика меню, вікон та іконок
  залишається в одному CoreHandleAt.
}
unit wsm.desktop;

{$mode objfpc}{$H+}{$J-}

interface

uses
  wsm.input;

{ 0 = гаразд; інакше крок, на якому відмовило. }
function WsmDesktopInit(BootInfo: Pointer): LongInt;
procedure WsmDesktopEvent(const Event: TWsmInputEvent);

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.serial,
  vy_frame,
  vy_region,
  vy_wm,
  vy_scene,
  vy_events,
  vy_cmd,
  vy_core;

var
  Surface: TWsmGopSurface;
  OriginX, OriginY, Scale: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Commands: TCmdRegistry;
  Clicks: TClickTracker;

{ Переносить прямокутник кадру на екран, зливаючи сусідні пікселі одного кольору. }
procedure Blit(const R: TRect);
var
  X, Y, Row, RunStart: LongInt;
  Black: Boolean;
  Color: TWsmGopColor;
  A: TRect;
begin
  A := RectIntersect(R, MakeRect(0, 0, ShowcaseWidth, ShowcaseHeight));
  if RectIsEmpty(A) then
    Exit;
  for Y := A.T to A.B - 1 do
  begin
    X := A.L;
    while X < A.R do
    begin
      RunStart := X;
      Black := FrameGet(Frame, X, Y);
      repeat
        Inc(X);
      until (X >= A.R) or (FrameGet(Frame, X, Y) <> Black);
      if Black then
        Color.Red := 0
      else
        Color.Red := 255;
      Color.Green := Color.Red;
      Color.Blue := Color.Red;
      for Row := 0 to Scale - 1 do
        WsmGopSurfaceFillSpan(Surface, OriginX + RunStart * Scale, OriginX + X * Scale,
          OriginY + Y * Scale + Row, Color);
    end;
  end;
end;

function WsmDesktopInit(BootInfo: Pointer): LongInt;
var
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  White: TWsmGopColor;
begin
  Result := 1;
  if WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic) <> WSM_BOOTINFO_STATUS_OK then
    Exit;
  Result := 2;
  if WsmGopSurfaceInit(Surface, FB.Buffer, FB.ByteLength, FB.Width, FB.Height,
    FB.Stride, FB.BytesPerPixel, FB.PixelFormat) <> WSM_GOP_STATUS_OK then
    Exit;
  Result := 3;
  if (Surface.Width < ShowcaseWidth) or (Surface.Height < ShowcaseHeight) then
    Exit;
  WsmGopSurfaceSetClipWhole(Surface);
  Scale := WsmGopIntegerScale(Surface, ShowcaseWidth, ShowcaseHeight);
  OriginX := (LongInt(Surface.Width) - ShowcaseWidth * Scale) div 2;
  OriginY := (LongInt(Surface.Height) - ShowcaseHeight * Scale) div 2;
  White.Red := 255;
  White.Green := 255;
  White.Blue := 255;
  WsmGopSurfaceFillRect(Surface, 0, 0, LongInt(Surface.Width), LongInt(Surface.Height), White);
  BuildShowcase(Wm, Frame);
  RegInit(Commands);
  RegisterStandard(Commands);
  FillChar(Clicks, SizeOf(Clicks), 0);
  Blit(MakeRect(0, 0, ShowcaseWidth, ShowcaseHeight));
  Result := 0;
end;

procedure SayWindow(What: PAnsiChar; Id, X, Y: LongInt);
begin
  Say('WSM-WM ');
  Say(What);
  Say(' id=');
  SayDec(Id);
  Say(' x=');
  SayDec(X);
  Say(' y=');
  SayDec(Y);
  Say(#10);
end;

procedure WsmDesktopEvent(const Event: TWsmInputEvent);
var
  Damage: TRegion;
  UiEvent: TEvent;
  I, Count, Id, X, Y: LongInt;
  NowMs: Int64;
begin
  { Convert the freestanding PS/2 event into the shared UI event model. }
  case Event.Kind of
    WSM_EV_MOUSE_MOVE:
      UiEvent := MakeMouse(evMouseMove, Event.X, Event.Y);
    WSM_EV_MOUSE_UP:
      UiEvent := MakeMouse(evMouseUp, Event.X, Event.Y);
    WSM_EV_MOUSE_MENU:
      UiEvent := MakeMouse(evMouseMenu, Event.X, Event.Y);
    WSM_EV_MOUSE_DOWN:
      begin
        UiEvent := MakeMouse(evMouseDown, Event.X, Event.Y);
        NowMs := Int64(WsmKernelIrqTicksRead);  { PIT is pinned at 1000 Hz }
        if ClickIsDouble(Clicks, Event.X, Event.Y, NowMs) then
          UiEvent.Kind := evMouseDouble;
      end;
    WSM_EV_KEY:
      UiEvent := MakeKey(Event.Key, Event.Mods);
  else
    Exit;
  end;

  if Wm.Count > 0 then
  begin
    Id := Wm.Win[Wm.Count - 1].Id;
    X := Wm.Win[Wm.Count - 1].X;
    Y := Wm.Win[Wm.Count - 1].Y;
  end
  else
  begin
    Id := 0;
    X := 0;
    Y := 0;
  end;
  Count := Wm.Count;
  Damage := nil;
  NowMs := Int64(WsmKernelIrqTicksRead);
  CoreHandleAt(Wm, Commands, UiEvent, NowMs, Damage);
  { QEMU witness: verify keyboard reached the shared menu state. }
  if UiEvent.Kind = evKey then
  begin
    if (UiEvent.Key = kF1 + 9) and (Wm.MenuSel >= 0) then
      Say('WSM-UI MENU_OPEN'#10)
    else if (UiEvent.Key = kEsc) and (Wm.MenuSel < 0) then
      Say('WSM-UI MENU_CLOSE'#10);
  end;

  if Wm.Count < Count then
    SayWindow('CLOSED', Id, X, Y)
  else if Wm.Count > 0 then
  begin
    if Wm.Win[Wm.Count - 1].Id <> Id then
      SayWindow('FOCUSED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if (Wm.Win[Wm.Count - 1].X <> X) or (Wm.Win[Wm.Count - 1].Y <> Y) then
      SayWindow('MOVED', Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y);
  end;
  WsmKernelInputHideCursor;
  if Length(Damage) > 0 then
  begin
    if Length(Damage) > 4 then
      RgnCoalesce(Damage);
    WmPaint(Wm, Frame, Damage);
    for I := 0 to High(Damage) do
      Blit(Damage[I]);
  end;
end;

end.
