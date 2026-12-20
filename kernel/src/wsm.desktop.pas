{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  óÔ¦Ì ~÷ÉÛÎ¦~ × ÑÄÒ¦: ÔÏÊ ÓÁÍÉÊ vy_wm, ÝÏ Ê ÎÁ ÈÏÓÔ¦ (ÏÄÎÁ ×¦ËÏÎÎÁ ÓÉÓÔÅÍÁ, #1326).
  ôÕÔ ÌÉÛÅ Í¦ÓÔÏË: ËÁÄÒ vy_wm ÎÁ GOP ¦ ÐÏÄ¦§ ××ÏÄÕ × ÓÐ¦ÌØÎÉÊ ÏÂÒÏÂÎÉË vy_core,
  ÔÏÖ ÍÅÎÀ, ÚÎÁÞËÉ Ê ËÌÁ×¦Û¦ ÐÏ×ÏÄÑÔØÓÑ ÔÁË ÓÁÍÏ, ÑË ÎÁ ÈÏÓÔ¦.
}
unit wsm.desktop;

{$mode objfpc}{$H+}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  wsm.input;

procedure WsmDesktopInputReady;

{ 0 = ÇÁÒÁÚÄ; ¦ÎÁËÛÅ ËÒÏË, ÎÁ ÑËÏÍÕ ×¦ÄÍÏ×ÉÌÏ. }
function WsmDesktopInit(BootInfo: Pointer): LongInt;
procedure WsmDesktopEvent(const Event: TWsmInputEvent);
{ ïÎÏ×ÌÀ¤ ÇÏÄÉÎÎÉË Õ ÄÏËÕ, ËÏÌÉ ÚÍ¦ÎÉÌÁÓØ È×ÉÌÉÎÁ. }
procedure WsmDesktopTick;

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.serial,
  vy_clock,
  vy_frame,
  vy_region,
  vy_wm,
  vy_scene,
  vy_events,
  vy_cmd,
  vy_core,
  vy_screen;

var
  Surface: TWsmGopSurface;
  OriginX, OriginY, Scale: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Reg: TCmdRegistry;
  Clicks: TClickTracker;
  ScreenBefore: TScreenCfg;
  ScreenConfirmActive: Boolean;
  ScreenConfirmDeadline: Int64;
  ScreenConfirmLeft: LongInt;

{ ðÅÒÅÎÏÓÉÔØ ÐÒÑÍÏËÕÔÎÉË ËÁÄÒÕ ÎÁ ÅËÒÁÎ, ÚÌÉ×ÁÀÞÉ ÓÕÓ¦ÄÎ¦ Ð¦ËÓÅÌ¦ ÏÄÎÏÇÏ ËÏÌØÏÒÕ. }
procedure Blit(const R: TRect);
var
  X, Y, Row, RunStart: LongInt;
  Black: Boolean;
  Color: TWsmGopColor;
  A: TRect;
begin
  A := RectIntersect(R, MakeRect(0, 0, FrameW(Frame), FrameH(Frame)));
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


procedure SayScreenLayout;
begin
  Say('WSM-K1 SCREEN canvas=');
  SayDec(FrameW(Frame));
  Say('x');
  SayDec(FrameH(Frame));
  Say(' scale=');
  SayDec(Scale);
  Say(#10);
end;

function RelayoutDesktop: Boolean;
var
  CW, CH, NewScale: LongInt;
begin
  Result := False;
  if (ScreenCfg.Canvas < 0) or (ScreenCfg.Canvas >= CanvasCount) then
    Exit;
  CW := CanvasWidths[ScreenCfg.Canvas];
  CH := CanvasHeights[ScreenCfg.Canvas];
  NewScale := ScreenEffectiveScale(ScreenCfg, LongInt(Surface.Width),
    LongInt(Surface.Height));
  if (NewScale < 1) or (NewScale > 4) then
    Exit;
  WsmKernelInputHideCursor;
  Scale := NewScale;
  Wm.DisplayScale := Scale;
  OriginX := (LongInt(Surface.Width) - CW * Scale) div 2;
  OriginY := (LongInt(Surface.Height) - CH * Scale) div 2;
  WmResize(Wm, CW, CH);
  FrameInitScaled(Frame, CW, CH, NewScale);
  WsmKernelInputSetViewport(CW, CH, OriginX, OriginY, Scale);
  WmPaintAll(Wm, Frame);
  Blit(MakeRect(0, 0, CW, CH));
  WsmKernelInputDrawCursor;
  SayScreenLayout;
  Result := True;
end;

procedure WsmDesktopInputReady;
begin
  WsmKernelInputSetViewport(FrameW(Frame), FrameH(Frame),
    OriginX, OriginY, Scale);
  { The pointer is drawn after the first input event. Keeping this handoff free
    of a cursor overlay preserves the deterministic K0 boot framebuffer. }
  SayScreenLayout;
end;

function ClockNowString: string;
begin
  { þÅÒÅÚ ÛÁÒ, Á ÎÅ ÐÒÏÓÔÏ Ú RTC. ¶ÎÁËÛÅ × ÑÄÒ¦ ÂÕÌÏ Â ä÷á ÄÖÅÒÅÌÁ ÞÁÓÕ:
    ÃÅ - Ú CMOS ÎÁÐÒÑÍÕ, ¦ vy_clock - ÞÅÒÅÚ OsClockNow. ÷ÏÎÉ ÍÏÖÕÔØ
    ÒÏÚ¦ÊÔÉÓÑ, ¦ ÔÏÄ¦ ÍÁÒËÅÒ Õ ÓÅÒ¦ÁÌ¦ ÐÏËÁÚÕ¤ ÏÄÎÅ, Á ÎÁ ÅËÒÁÎ¦ ¦ÎÛÅ.

    ôÅÐÅÒ ÄÖÅÒÅÌÏ ÏÄÎÅ: vy_clock -> OsClockNow -> ÈÕË -> CMOS. }
  Result := ClockNowText;
end;

function WsmDesktopInit(BootInfo: Pointer): LongInt;
var
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  White: TWsmGopColor;
  I: LongInt;
begin
  Result := 1;
  if WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic) <> WSM_BOOTINFO_STATUS_OK then
    Exit;
  Say('WSM-K0 GOP width=');
  SayDec(QWord(FB.Width));
  Say(' height=');
  SayDec(QWord(FB.Height));
  Say(#10);
  Result := 2;
  if WsmGopSurfaceInit(Surface, FB.Buffer, FB.ByteLength, FB.Width, FB.Height,
    FB.Stride, FB.BytesPerPixel, FB.PixelFormat) <> WSM_GOP_STATUS_OK then
    Exit;
  Result := 3;
  if (Surface.Width < QWord(CanvasWidths[0])) or
     (Surface.Height < QWord(CanvasHeights[0])) then
    Exit;
  WsmGopSurfaceSetClipWhole(Surface);
  ScreenCfgDefault(ScreenCfg);
  if ScreenFitScale(ScreenCfg.Canvas, LongInt(Surface.Width),
    LongInt(Surface.Height)) < 1 then
  begin
    for I := CanvasCount - 1 downto 0 do
      if ScreenFitScale(I, LongInt(Surface.Width),
        LongInt(Surface.Height)) > 0 then
      begin
        ScreenCfg.Canvas := I;
        Break;
      end;
  end;
  Scale := ScreenEffectiveScale(ScreenCfg, LongInt(Surface.Width),
    LongInt(Surface.Height));
  if Scale < 1 then
    Exit;
  if Scale > 4 then
    Scale := 4;
  OriginX := (LongInt(Surface.Width) -
    CanvasWidths[ScreenCfg.Canvas] * Scale) div 2;
  OriginY := (LongInt(Surface.Height) -
    CanvasHeights[ScreenCfg.Canvas] * Scale) div 2;
  ScreenConfirmActive := False;
  ScreenConfirmDeadline := 0;
  ScreenConfirmLeft := 0;
  White.Red := 255;
  White.Green := 255;
  White.Blue := 255;
  WsmGopSurfaceFillRect(Surface, 0, 0, LongInt(Surface.Width), LongInt(Surface.Height), White);
  BuildBootDesktop(Wm, Frame, ClockNowString);
  Wm.DisplayScale := Scale;
  WmResize(Wm, CanvasWidths[ScreenCfg.Canvas],
    CanvasHeights[ScreenCfg.Canvas]);
  FrameInitScaled(Frame, CanvasWidths[ScreenCfg.Canvas],
    CanvasHeights[ScreenCfg.Canvas], Scale);
  WmPaintAll(Wm, Frame);
  RegInit(Reg);
  RegisterStandard(Reg);
  FillChar(Clicks, SizeOf(Clicks), 0);
  Blit(MakeRect(0, 0, FrameW(Frame), FrameH(Frame)));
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
  E: TEvent;
  Damage: TRegion;
  I, Count, Id, X, Y, Menu, ScreenResult: LongInt;
  StarWasOpen, WhiskerOpened, WhiskerAction: Boolean;
begin
  { TWsmInputEvent ¦ TEvent ÍÁÀÔØ ÏÄÎÁËÏ×¦ ÐÏÌÑ Ê ÏÄÎÁËÏ×¦ ËÏÄÉ. }
  E.Kind := Event.Kind;
  E.X := Event.X;
  E.Y := Event.Y;
  E.Key := Event.Key;
  E.Mods := Event.Mods;
  if (E.Kind = evMouseDown) and
     ClickIsDouble(Clicks, E.X, E.Y, Int64(WsmKernelIrqTicksRead)) then
    E.Kind := evMouseDouble;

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
  Menu := Wm.MenuSel;
  StarWasOpen := Wm.StarOpen;
  WhiskerOpened := False;
  WhiskerAction := False;
  Damage := nil;

  WsmKernelInputHideCursor;
  CoreHandle(Wm, Reg, E, Damage);
  { äÏËÁÚÉ Æ¦ËÓÕ¤ÍÏ ÑË ÕÍÏ×É ÐÅÒÅÈÏÄÕ ÍÏÄÅÌ¦, ÁÌÅ ÄÒÕËÕ¤ÍÏ ÌÉÛÅ Ð¦ÓÌÑ Blit:
    QEMU acceptance ÂÁÞÉÔØ ÍÁÒËÅÒ Ð¦ÓÌÑ ÆÁËÔÉÞÎÏÇÏ ÍÁÌÀ×ÁÎÎÑ ÎÏ×ÏÇÏ ÓÔÁÎÕ ÎÁ GOP. }
  WhiskerOpened := (E.Kind = evMouseMenu) and (not StarWasOpen) and Wm.StarOpen;
  WhiskerAction := StarWasOpen and (E.Kind = evMouseUp) and
    (not Wm.StarOpen) and (Wm.FmId <> 0);

  { ÷ÉÈÏÄÉÔÉ Ú ÑÄÒÁ Î¦ËÕÄÉ: ÓÔ¦Ì ¦ ¤ ÓÉÓÔÅÍÁ. }
  Wm.QuitRequested := False;


  if Wm.ScreenApply then
  begin
    Wm.ScreenApply := False;
    ScreenBefore := ScreenCfg;
    ScreenCfg.Canvas := Wm.ScreenCanvas;
    ScreenCfg.ScaleSel := Wm.ScreenScale;
    if RelayoutDesktop then
    begin
      ScreenConfirmActive := True;
      ScreenConfirmDeadline := Int64(WsmKernelIrqTicksRead) +
        ScreenConfirmSeconds * 1000;
      ScreenConfirmLeft := ScreenConfirmSeconds;
      Damage := nil;
      WmScreenConfirmOpen(Wm, ScreenConfirmSeconds, Damage);
    end
    else
    begin
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      Damage := nil;
    end;
  end;

  if ScreenConfirmActive then
  begin
    ScreenResult := WmScreenConfirmTake(Wm, Damage);
    if ScreenResult = 1 then
      ScreenConfirmActive := False
    else if (ScreenResult = 2) or
      (Int64(WsmKernelIrqTicksRead) >= ScreenConfirmDeadline) then
    begin
      WmScreenConfirmClose(Wm, Damage);
      ScreenConfirmActive := False;
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      Damage := nil;
    end;
  end;

  if Length(Damage) > 0 then
  begin
    WsmKernelInputHideCursor;
    WmPaint(Wm, Frame, Damage);
    for I := 0 to High(Damage) do
      Blit(Damage[I]);
  end;

  { OPEN - right-click ×¦ÄËÒÉ× ×ÕÓÁ; ACTION - ×ÉÂÒÁÎÁ Ä¦Ñ ×ÓÔÁÎÏ×ÉÌÁ Wm.FmId,
    ÔÏÂÔÏ ÓÁÍÅ Ä¦ÁÌÏÇ Ð¦ÄÔ×ÅÒÄÖÅÎÎÑ ëÏÍÁÎÄÅÒÁ, ¦ ×¦Î ÕÖÅ ÎÁÍÁÌØÏ×ÁÎÉÊ ÎÁ GOP. }
  if WhiskerOpened then
    Say('WSM-WM WHISKER OPEN'#10);
  if WhiskerAction then
    Say('WSM-WM WHISKER ACTION=PASS'#10);

  { ú×¦Ô Ð¦ÓÌÑ ÍÁÌÀ×ÁÎÎÑ: ÐÏÚÎÁÞËÁ × ÖÕÒÎÁÌ¦ ÏÚÎÁÞÁ¤, ÝÏ ËÁÄÒ ÕÖÅ ÎÁ ÅËÒÁÎ¦. }
  if Wm.MenuSel <> Menu then
  begin
    { SayDec ÂÅÚÚÎÁËÏ×ÉÊ, ÔÏÍÕ ~ÍÅÎÀ ÎÅÍÁ¤~ ÎÁÚÉ×Á¤ÍÏ ÓÌÏ×ÏÍ. }
    if Wm.MenuSel < 0 then
      Say('WSM-WM MENU closed'#10)
    else
    begin
      Say('WSM-WM MENU sel=');
      SayDec(Wm.MenuSel);
      Say(#10);
    end;
  end;
  if Wm.Count < Count then
    SayWindow('CLOSED', Id, X, Y)
  else if Wm.Count > 0 then
  begin
    if Wm.Count > Count then
      SayWindow('OPENED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if Wm.Win[Wm.Count - 1].Id <> Id then
      SayWindow('FOCUSED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if (Wm.Win[Wm.Count - 1].X <> X) or (Wm.Win[Wm.Count - 1].Y <> Y) then
      SayWindow('MOVED', Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y);
  end;
end;

procedure WsmDesktopTick;
var
  Now: string;
  Damage: TRegion;
  I, Left: LongInt;
  Ticks: Int64;
begin
  Damage := nil;
  Ticks := Int64(WsmKernelIrqTicksRead);
  if ScreenConfirmActive then
  begin
    Left := ScreenRevertSeconds(Ticks, ScreenConfirmDeadline);
    if Left = 0 then
    begin
      WmScreenConfirmClose(Wm, Damage);
      ScreenConfirmActive := False;
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      Damage := nil;
    end
    else if Left <> ScreenConfirmLeft then
    begin
      ScreenConfirmLeft := Left;
      WmScreenConfirmTick(Wm, Left, Damage);
    end;
  end;

  Now := ClockNowString;
  if Now <> string(Wm.ClockText) then
  begin
    Wm.ClockText := Now;
    WmLayoutDamage(Wm, Damage);
  end;
  if Length(Damage) = 0 then
    Exit;
  WsmKernelInputHideCursor;
  WmPaint(Wm, Frame, Damage);
  for I := 0 to High(Damage) do
    Blit(Damage[I]);
  WsmKernelInputDrawCursor;
end;

end.
