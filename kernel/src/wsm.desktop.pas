{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Ст╕л ~Вишн╕~ в ядр╕: той самий vy_wm, що й на хост╕ (одна в╕конна система, #1326).
  Тут лише м╕сток: кадр vy_wm на GOP ╕ под╕╖ вводу в сп╕льний обробник vy_core,
  тож меню, значки й клав╕ш╕ поводяться так само, як на хост╕.
}
unit wsm.desktop;

{$mode objfpc}{$H+}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm.input;

{ 0 = гаразд; ╕накше крок, на якому в╕дмовило. }
function WsmDesktopInit(BootInfo: Pointer): LongInt;
procedure WsmDesktopEvent(const Event: TWsmInputEvent);
{ Оновлю╓ годинник у доку, коли зм╕нилась хвилина. }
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
  vy_core;

var
  Surface: TWsmGopSurface;
  OriginX, OriginY, Scale: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Reg: TCmdRegistry;
  Clicks: TClickTracker;

{ Переносить прямокутник кадру на екран, зливаючи сус╕дн╕ п╕ксел╕ одного кольору. }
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

function ClockNowString: string;
begin
  { Через шар, а не просто з RTC. ╤накше в ядр╕ було б ДВА джерела часу:
    це - з CMOS напряму, ╕ vy_clock - через OsClockNow. Вони можуть
    роз╕йтися, ╕ тод╕ маркер у сер╕ал╕ показу╓ одне, а на екран╕ ╕нше.

    Тепер джерело одне: vy_clock -> OsClockNow -> хук -> CMOS. }
  Result := ClockNowText;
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
  BuildBootDesktop(Wm, Frame, ClockNowString);
  RegInit(Reg);
  RegisterStandard(Reg);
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
  E: TEvent;
  Damage: TRegion;
  I, Count, Id, X, Y, Menu: LongInt;
  StarWasOpen, WhiskerOpened, WhiskerAction: Boolean;
begin
  { TWsmInputEvent ╕ TEvent мають однаков╕ поля й однаков╕ коди. }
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
  { Докази ф╕ксу╓мо як умови переходу модел╕, але друку╓мо лише п╕сля Blit:
    QEMU acceptance бачить маркер п╕сля фактичного малювання нового стану на GOP. }
  WhiskerOpened := (E.Kind = evMouseMenu) and (not StarWasOpen) and Wm.StarOpen;
  WhiskerAction := StarWasOpen and (E.Kind = evMouseUp) and
    (not Wm.StarOpen) and (Wm.FmId <> 0);

  { Виходити з ядра н╕куди: ст╕л ╕ ╓ система. }
  Wm.QuitRequested := False;

  if Length(Damage) > 0 then
  begin
    WmPaint(Wm, Frame, Damage);
    for I := 0 to High(Damage) do
      Blit(Damage[I]);
  end;

  { OPEN - right-click в╕дкрив вуса; ACTION - вибрана д╕я встановила Wm.FmId,
    тобто саме д╕алог п╕дтвердження Командера, ╕ в╕н уже намальований на GOP. }
  if WhiskerOpened then
    Say('WSM-WM WHISKER OPEN'#10);
  if WhiskerAction then
    Say('WSM-WM WHISKER ACTION=PASS'#10);

  { Зв╕т п╕сля малювання: позначка в журнал╕ означа╓, що кадр уже на екран╕. }
  if Wm.MenuSel <> Menu then
  begin
    { SayDec беззнаковий, тому ~меню нема╓~ назива╓мо словом. }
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
  I: LongInt;
begin
  Now := ClockNowString;
  if Now = string(Wm.ClockText) then
    Exit;
  Wm.ClockText := Now;
  Damage := nil;
  WmLayoutDamage(Wm, Damage);
  WsmKernelInputHideCursor;
  WmPaint(Wm, Frame, Damage);
  for I := 0 to High(Damage) do
    Blit(Damage[I]);
  WsmKernelInputDrawCursor;
end;

end.
