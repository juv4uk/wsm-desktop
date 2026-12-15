{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K1 hardware adapter: BootInfo/GOP + IRQ raw queue + freestanding vy_events-shaped input.
  The queue/decoder is in wsm.input so it can be tested without privileged I/O. }
unit wsm.kernel_input;

{$mode objfpc}{$H+}{$J-}

interface

uses
  wsm.input;

function WsmKernelInputInit(BootInfo: Pointer): LongInt; cdecl;
function WsmKernelInputPoll(out Event: TWsmInputEvent): LongInt; cdecl;

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.input,
  wsm.kernel_irq;

const
  InputFrameWidth = 960;
  InputFrameHeight = 540;

type
  TCursorSaved = array[0..4, 0..4, 0..3] of Byte;
  TCursorValid = array[0..4, 0..4] of Boolean;

var
  GSurface: TWsmGopSurface;
  GCursorSaved: TCursorSaved;
  GCursorValid: TCursorValid;
  GCursorVisible: Boolean = False;
  GCursorX: LongInt = 0;
  GCursorY: LongInt = 0;
  GKeyIndicator: Boolean = False;
  GFrameOriginX: LongInt = 0;
  GFrameOriginY: LongInt = 0;

function PixelAddress(X, Y: LongInt): PByte;
var
  Offset: QWord;
begin
  Offset := (QWord(Y) * GSurface.Stride + QWord(X)) *
    QWord(GSurface.BytesPerPixel);
  Result := PByte(PtrUInt(GSurface.Base) + PtrUInt(Offset));
end;

function CursorPixel(X, Y: LongInt): Boolean;
begin
  case Y of
    0: Result := X = 0;
    1: Result := X <= 1;
    2: Result := True;
    3: Result := (X = 0) or (X = 1);
    4: Result := X = 1;
  else
    Result := False;
  end;
end;

procedure RestoreCursor;
var
  X, Y, B: LongInt;
  Dest: PByte;
begin
  if not GCursorVisible then Exit;
  for Y := 0 to 4 do
    for X := 0 to 4 do
      if GCursorValid[Y, X] then
      begin
        Dest := PixelAddress(GFrameOriginX + GCursorX - 2 + X,
          GFrameOriginY + GCursorY - 2 + Y);
        for B := 0 to GSurface.BytesPerPixel - 1 do
          PByte(PtrUInt(Dest) + PtrUInt(B))^ := GCursorSaved[Y, X, B];
      end;
  GCursorVisible := False;
end;

procedure DrawCursor(X, Y: LongInt);
var
  DX, DY, B, PX, PY: LongInt;
  Source: PByte;
  Color: TWsmGopColor;
  Drawn: Boolean;
begin
  RestoreCursor;
  GCursorX := X;
  GCursorY := Y;
  for DY := 0 to 4 do
    for DX := 0 to 4 do
    begin
      GCursorValid[DY, DX] := False;
      PX := GFrameOriginX + X - 2 + DX;
      PY := GFrameOriginY + Y - 2 + DY;
      if (PX < 0) or (PY < 0) or
         (PX >= LongInt(GSurface.Width)) or
         (PY >= LongInt(GSurface.Height)) then Continue;
      if not CursorPixel(DX, DY) then Continue;
      Source := PixelAddress(PX, PY);
      for B := 0 to GSurface.BytesPerPixel - 1 do
        GCursorSaved[DY, DX, B] := PByte(PtrUInt(Source) + PtrUInt(B))^;
      GCursorValid[DY, DX] := True;
      Color.Red := 255;
      Color.Green := 40;
      Color.Blue := 180;
      Drawn := WsmGopSurfacePutPixel(GSurface, PX, PY, Color);
      if not Drawn then GCursorValid[DY, DX] := False;
    end;
  GCursorVisible := True;
end;

procedure DrawKeyIndicator;
var
  Color: TWsmGopColor;
  Left, Top: LongInt;
  Pixels: QWord;
begin
  GKeyIndicator := not GKeyIndicator;
  if GKeyIndicator then
  begin
    Color.Red := 30; Color.Green := 200; Color.Blue := 80;
  end
  else
  begin
    Color.Red := 30; Color.Green := 80; Color.Blue := 220;
  end;
  Left := GFrameOriginX + InputFrameWidth - 10;
  Top := GFrameOriginY + 4;
  Pixels := WsmGopSurfaceFillRect(GSurface, Left, Top, Left + 6, Top + 6, Color);
  if Pixels = 0 then GKeyIndicator := False;
end;

function WsmKernelInputInit(BootInfo: Pointer): LongInt; cdecl;
  public name 'wsm_kernel_input_init';
var
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  BootStatus: TWsmBootInfoStatus;
  GopStatus: Byte;
begin
  Result := 1;
  BootStatus := WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic);
  if BootStatus <> WSM_BOOTINFO_STATUS_OK then Exit;

  GopStatus := WsmGopSurfaceInit(
    GSurface,
    FB.Buffer,
    FB.ByteLength,
    FB.Width,
    FB.Height,
    FB.Stride,
    FB.BytesPerPixel,
    FB.PixelFormat
  );
  if GopStatus <> WSM_GOP_STATUS_OK then
  begin
    Result := 2;
    Exit;
  end;

  if (GSurface.Width < InputFrameWidth) or
     (GSurface.Height < InputFrameHeight) then
  begin
    Result := 3;
    Exit;
  end;
  WsmGopSurfaceSetClipWhole(GSurface);
  GFrameOriginX := (LongInt(GSurface.Width) - InputFrameWidth) div 2;
  GFrameOriginY := (LongInt(GSurface.Height) - InputFrameHeight) div 2;
  WsmInputInit(InputFrameWidth, InputFrameHeight);
  GCursorVisible := False;
  GKeyIndicator := False;
  Result := 0;
end;

function WsmKernelInputPoll(out Event: TWsmInputEvent): LongInt; cdecl;
  public name 'wsm_kernel_input_poll';
var
  Raw: LongInt;
  Budget: LongInt;
  Event: TWsmInputEvent;
begin
  Result := 0;
  Budget := 0;
  while Budget < 64 do
  begin
    if WsmKernelIrqPopRaw(Raw) = 0 then Break;
    WsmInputFeedRaw(Raw);
    Inc(Budget);
  end;

  if not WsmInputPop(Event) then Exit;
  case Event.Kind of
    WSM_EV_MOUSE_MOVE: DrawCursor(Event.X, Event.Y);
    WSM_EV_KEY: DrawKeyIndicator;
  end;
  { Return 1 with the full TEvent-shaped record in the caller's buffer. }
  Result := 1;
end;

end.
