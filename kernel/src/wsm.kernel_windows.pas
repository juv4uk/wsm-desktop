{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2 freestanding GOP adapter for the minimal Vyshnia window interaction core.

  It deliberately paints over the immutable K0 frame and restores that frame
  before repainting windows. This keeps the rendering proof deterministic and
  avoids a framebuffer-sized back buffer or heap allocation.
}
unit wsm.kernel_windows;

{$mode objfpc}{$J-}

interface

uses
  wsm.input;

function WsmKernelWindowInit(BootInfo: Pointer): LongInt; cdecl;
function WsmKernelWindowEvent(const Event: TWsmInputEvent): LongInt; cdecl;
procedure WsmKernelWindowLog(Action: LongInt; const Event: TWsmInputEvent); cdecl;
function WsmKernelWindowActiveId: LongInt; cdecl;

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.kernel_frame,
  wsm.kernel_input,
  wsm.serial,
  wsm.window_manager;

const
  FrameWidth = 960;
  FrameHeight = 540;

var
  GBootInfo: Pointer;
  GSurface: TWsmGopSurface;
  GOriginX, GOriginY: LongInt;
  GManager: TWsmWindowManager;

procedure SetColor(var C: TWsmGopColor; R, G, B: Byte);
begin
  C.Red := R;
  C.Green := G;
  C.Blue := B;
end;

procedure FillLogical(X1, Y1, X2, Y2: LongInt; const C: TWsmGopColor);
begin
  WsmGopSurfaceFillRect(
    GSurface,
    GOriginX + X1, GOriginY + Y1,
    GOriginX + X2, GOriginY + Y2,
    C
  );
end;

procedure PixelLogical(X, Y: LongInt; const C: TWsmGopColor);
begin
  WsmGopSurfacePutPixel(GSurface, GOriginX + X, GOriginY + Y, C);
end;

procedure DrawDigit(Digit, X, Y: LongInt; const C: TWsmGopColor);
const
  Rows: array[0..1, 0..6] of Byte = (
    (14, 17, 19, 21, 25, 17, 14),  { 0 is unused: W1/W2 use glyphs 1 and 2 }
    (14, 17, 1, 2, 4, 8, 31)
  );
var
  R, Col: LongInt;
  Bits: Byte;
begin
  if Digit = 1 then
  begin
    for R := 0 to 6 do
    begin
      Bits := Rows[1, R];
      for Col := 0 to 4 do
        if (Bits and (1 shl (4 - Col))) <> 0 then
          PixelLogical(X + Col, Y + R, C);
    end;
  end
  else
  begin
    { compact 5x7 numeral two }
    for R := 0 to 6 do
    begin
      case R of
        0, 3: Bits := 31;
        1: Bits := 1;
        2: Bits := 2;
        4: Bits := 8;
        5: Bits := 16;
        6: Bits := 31;
      else
        Bits := 0;
      end;
      for Col := 0 to 4 do
        if (Bits and (1 shl (4 - Col))) <> 0 then
          PixelLogical(X + Col, Y + R, C);
    end;
  end;
end;

procedure DrawWindow(const Win: TWsmWindow; Active: Boolean);
var
  Border, Shadow, Body, Title, TitleInk, Close, Detail: TWsmGopColor;
  I, X, Y: LongInt;
begin
  SetColor(Shadow, 28, 24, 33);
  SetColor(Border, 30, 28, 34);
  SetColor(Body, 238, 236, 228);
  SetColor(TitleInk, 255, 250, 240);
  SetColor(Close, 36, 32, 38);
  SetColor(Detail, 150, 146, 138);
  if Active then
    SetColor(Title, 128, 34, 58)
  else
    SetColor(Title, 91, 94, 103);

  FillLogical(Win.X + 2, Win.Y + 2, Win.X + Win.W + 2, Win.Y + Win.H + 2, Shadow);
  FillLogical(Win.X - 1, Win.Y - 1, Win.X + Win.W + 1, Win.Y + Win.H + 1, Border);
  FillLogical(Win.X, Win.Y, Win.X + Win.W, Win.Y + Win.H, Body);
  FillLogical(Win.X + 1, Win.Y + 1, Win.X + Win.W - 1, Win.Y + 9, Title);

  { Window identity is visible without pulling a font/RTL stack into the kernel. }
  SetColor(TitleInk, 255, 245, 235);
  DrawDigit(Win.Id, Win.X + 7, Win.Y + 2, TitleInk);

  FillLogical(Win.X + Win.W - 11, Win.Y + 1,
    Win.X + Win.W - 4, Win.Y + 8, Close);
  for I := 0 to 4 do
  begin
    PixelLogical(Win.X + Win.W - 10 + I, Win.Y + 2 + I, TitleInk);
    PixelLogical(Win.X + Win.W - 6 - I, Win.Y + 2 + I, TitleInk);
  end;

  { Three stable content rules and a keyboard activity meter. }
  FillLogical(Win.X + 12, Win.Y + 25, Win.X + Win.W - 14, Win.Y + 27, Detail);
  FillLogical(Win.X + 12, Win.Y + 36, Win.X + Win.W - 58, Win.Y + 38, Detail);
  FillLogical(Win.X + 12, Win.Y + 47, Win.X + Win.W - 34, Win.Y + 49, Detail);

  for Y := 0 to 3 do
    for X := 0 to 23 do
      if X < (GManager.KeyCount mod 24) then
        FillLogical(Win.X + 12 + X * 4, Win.Y + Win.H - 18 + Y * 3,
          Win.X + 14 + X * 4, Win.Y + Win.H - 16 + Y * 3, Title);
end;

function PaintWindows: Boolean;
var
  I: LongInt;
  Win: TWsmWindow;
begin
  Result := WsmKernelDrawFrame(GBootInfo) = 0;
  if not Result then Exit;
  for I := 0 to GManager.Count - 1 do
    if WsmWindowGet(GManager, I, Win) then
      DrawWindow(Win, I = GManager.Count - 1);
end;

function WsmKernelWindowInit(BootInfo: Pointer): LongInt; cdecl;
  public name 'wsm_kernel_window_init';
var
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  BootStatus: TWsmBootInfoStatus;
  GopStatus: Byte;
begin
  Result := 1;
  GBootInfo := BootInfo;
  BootStatus := WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic);
  if BootStatus <> WSM_BOOTINFO_STATUS_OK then Exit;

  GopStatus := WsmGopSurfaceInit(
    GSurface, FB.Buffer, FB.ByteLength, FB.Width, FB.Height,
    FB.Stride, FB.BytesPerPixel, FB.PixelFormat
  );
  if GopStatus <> WSM_GOP_STATUS_OK then
  begin
    Result := 2;
    Exit;
  end;
  if (GSurface.Width < FrameWidth) or (GSurface.Height < FrameHeight) then
  begin
    Result := 3;
    Exit;
  end;

  WsmGopSurfaceSetClipWhole(GSurface);
  GOriginX := (LongInt(GSurface.Width) - FrameWidth) div 2;
  GOriginY := (LongInt(GSurface.Height) - FrameHeight) div 2;

  WsmWindowManagerInit(GManager, FrameWidth, FrameHeight);
  if not WsmWindowAdd(GManager, 1, 250, 160, 310, 190) then
  begin
    Result := 4;
    Exit;
  end;
  if not WsmWindowAdd(GManager, 2, 410, 250, 310, 190) then
  begin
    Result := 5;
    Exit;
  end;

  if not PaintWindows then
  begin
    Result := 6;
    Exit;
  end;
  Result := 0;
end;

function WsmKernelWindowEvent(const Event: TWsmInputEvent): LongInt; cdecl;
  public name 'wsm_kernel_window_event';
var
  Action: LongInt;
begin
  Action := WsmWindowDispatch(GManager, Event);
  if (Action and WSM_WINDOW_ACTION_REDRAW) <> 0 then
  begin
    WsmKernelInputInvalidateCursor;
    if not PaintWindows then Exit(-1);
  end;
  Result := Action;
end;

function WsmKernelWindowActiveId: LongInt; cdecl;
begin
  Result := WsmWindowActiveId(GManager);
end;

procedure WsmKernelWindowLog(Action: LongInt; const Event: TWsmInputEvent); cdecl;
var
  Index: LongInt;
  Win: TWsmWindow;
  Id: LongInt;
begin
  if Action = 0 then Exit;
  Id := WsmWindowLastActionId(GManager);

  if (Action and WSM_WINDOW_ACTION_FOCUSED) <> 0 then
  begin
    Say('WSM-K2 WINDOW=FOCUSED id=');
    SayDec(Id);
    Say(#10);
  end;

  if (Action and WSM_WINDOW_ACTION_MOVED) <> 0 then
  begin
    for Index := 0 to GManager.Count - 1 do
      if WsmWindowGet(GManager, Index, Win) and (Win.Id = Id) then
      begin
        Say('WSM-K2 WINDOW=MOVED id=');
        SayDec(Id);
        Say(' x=');
        SayDec(Win.X);
        Say(' y=');
        SayDec(Win.Y);
        Say(#10);
        Break;
      end;
  end;

  if (Action and WSM_WINDOW_ACTION_KEY) <> 0 then
  begin
    Say('WSM-K2 WINDOW=KEY id=');
    SayDec(Id);
    Say(' key=');
    SayDec(Event.Key);
    Say(#10);
  end;

  if (Action and WSM_WINDOW_ACTION_CLOSED) <> 0 then
  begin
    Say('WSM-K2 WINDOW=CLOSED id=');
    SayDec(Id);
    Say(#10);
  end;
end;

end.
