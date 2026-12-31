{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K1 hardware adapter: BootInfo/GOP + IRQ raw queue + freestanding vy_events-shaped input.
  The queue/decoder is in wsm.input so it can be tested without privileged I/O. }
unit wsm.kernel_input;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.input, vy_wm_paint;

function WsmKernelInputInit(BootInfo: Pointer): LongInt; cdecl;
function WsmKernelInputPoll(var Event: TWsmInputEvent): LongInt; cdecl;
{ Повертає пікселі під курсором: перед перемальовуванням частини екрана. }
procedure WsmKernelInputHideCursor;
procedure WsmKernelInputDrawCursor;
procedure WsmKernelInputSetViewport(Width, Height, OriginX, OriginY, Scale: LongInt);
procedure WsmKernelInputSetMouseScale(Num, Den: LongInt);
{ Режим миші у віртуальній машині; на залізі без вибору нічого не робить. }
procedure WsmKernelInputSetCaptured(Captured: Boolean);
function WsmKernelInputModeSettable: Boolean;
procedure WsmKernelInputRepeatRestart;

var
  { Стіл ховає вказівник: людина друкує або екран згас. }
  WsmPointerHidden: Boolean = False;
  { Опитування USB-вводу (ставить драйвер xHCI). Звіти воно кладе в ту саму
    чергу K1, тому для решти ядра джерело клавіші не відрізняється. }
  WsmKernelInputUsbPoll: TProcedure = nil;

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.kernel_irq,
  wsm.serial,
  wsm.vmmouse,
  vy_frame,
  vy_events;

const
  InputFrameWidth = 480;
  InputFrameHeight = 270;

  CursorBox = 12;

type
  { Курсор вміщується в CursorBox логічних пікселів; на екрані до 4 разів більший. }
  TCursorSaved = array[0..CursorBox * 4 - 1, 0..CursorBox * 4 - 1, 0..3] of Byte;
  TCursorValid = array[0..CursorBox * 4 - 1, 0..CursorBox * 4 - 1] of Boolean;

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
  GFrameWidth: LongInt = InputFrameWidth;
  GFrameHeight: LongInt = InputFrameHeight;
  GScale: LongInt = 1;
  GMouseSpeedNum: LongInt = 1;
  GMouseSpeedDen: LongInt = 1;
  GRepeatKey: LongInt = 0;
  GRepeatScan: LongInt = -1;
  GRepeatExtended: Boolean = False;
  GRepeatSince: Int64 = 0;
  GRepeatSent: LongInt = 0;
  { Стрілка з vy_wm, намальована на білому й на чорному: що збіглося, те непрозоре. }
  GCursorOnWhite, GCursorOnBlack: TFrame;

procedure UpdateKeyboardRepeat(NowMs: Int64);
var
  Key, Scan, Mods, Elapsed, Due: LongInt;
  IsExtended: Boolean;
begin
  if not WsmInputHeldKey(Key, Scan, IsExtended, Mods) then
  begin
    GRepeatKey := 0;
    GRepeatScan := -1;
    GRepeatSent := 0;
    Exit;
  end;

  if (Key <> GRepeatKey) or (Scan <> GRepeatScan) or
     (IsExtended <> GRepeatExtended) then
  begin
    GRepeatKey := Key;
    GRepeatScan := Scan;
    GRepeatExtended := IsExtended;
    GRepeatSince := NowMs;
    GRepeatSent := 0;   { RepeatCount рахує додаткові події, не початкове натискання. }
    Exit;
  end;

  if not KeyRepeats(Key) then
    Exit;
  if NowMs < GRepeatSince then
  begin
    GRepeatSince := NowMs;
    GRepeatSent := 0;   { після стрибка годинника починаємо від нового нуля. }
    Exit;
  end;
  if NowMs - GRepeatSince > High(LongInt) then
    Elapsed := High(LongInt)
  else
    Elapsed := LongInt(NowMs - GRepeatSince);
  Due := RepeatCount(Elapsed);
  while GRepeatSent < Due do
  begin
    WsmInputFeedKey(Key, Mods);
    Inc(GRepeatSent);
  end;
end;

procedure WsmKernelInputRepeatRestart;
begin
  GRepeatKey := 0;
  GRepeatScan := -1;
  GRepeatSent := 0;
end;

procedure WsmKernelInputSetMouseScale(Num, Den: LongInt);
begin
  if WsmInputSetMouseScale(Num, Den) then
  begin
    GMouseSpeedNum := Num;
    GMouseSpeedDen := Den;
  end;
end;

procedure WsmKernelInputSetCaptured(Captured: Boolean);
begin
  { Кнопку, натиснуту в абсолютному режимі, відпускаємо: інакше вона залипне. }
  if Captured then
    WsmInputFeedAbsolute(WsmInputMouseX, WsmInputMouseY, 0);
  WsmVmMouseSetAbsolute(not Captured);
end;

function WsmKernelInputModeSettable: Boolean;
begin
  WsmKernelInputModeSettable := WsmVmMousePresent;
end;

function PixelAddress(X, Y: LongInt): PByte;
var
  Offset: QWord;
begin
  Offset := (QWord(Y) * GSurface.Stride + QWord(X)) *
    QWord(GSurface.BytesPerPixel);
  PixelAddress := PByte(PtrUInt(GSurface.Base) + PtrUInt(Offset));
end;

{ Та сама стрілка, що й на хості, з білою облямівкою на піксель довкола. }
procedure CursorInit;
var
  X, Y: LongInt;
begin
  FrameInit(GCursorOnWhite, CursorBox, CursorBox);
  FrameInit(GCursorOnBlack, CursorBox, CursorBox);
  for Y := 0 to CursorBox - 1 do
    for X := 0 to CursorBox - 1 do
      FrameSet(GCursorOnBlack, X, Y, True);
  vy_wm_paint.DrawCursor(GCursorOnWhite, 1, 1);
  vy_wm_paint.DrawCursor(GCursorOnBlack, 1, 1);
end;

function CursorInk(X, Y: LongInt): Boolean;
begin
  CursorInk := (X >= 0) and (Y >= 0) and (X < CursorBox) and (Y < CursorBox) and
    FrameGet(GCursorOnWhite, X, Y) and FrameGet(GCursorOnBlack, X, Y);
end;

{ False = прозоро; інакше Black каже колір. }
function CursorPixel(X, Y: LongInt; var Black: Boolean): Boolean;
var
  DX, DY: LongInt;
begin
  Black := CursorInk(X, Y);
  if Black then
    begin CursorPixel := True; Exit; end;
  { Біле всередині стрілки: лишилось білим і на чорному тлі. }
  if not FrameGet(GCursorOnBlack, X, Y) then
    begin CursorPixel := True; Exit; end;
  for DY := -1 to 1 do
    for DX := -1 to 1 do
      if CursorInk(X + DX, Y + DY) then
        begin CursorPixel := True; Exit; end;
  CursorPixel := False;
end;

procedure RestoreCursor;
var
  X, Y, B: LongInt;
  Dest: PByte;
begin
  if not GCursorVisible then Exit;
  for Y := 0 to CursorBox * GScale - 1 do
    for X := 0 to CursorBox * GScale - 1 do
      if GCursorValid[Y, X] then
      begin
        Dest := PixelAddress(GFrameOriginX + (GCursorX - 1) * GScale + X,
          GFrameOriginY + (GCursorY - 1) * GScale + Y);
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
  Drawn, Black: Boolean;
begin
  RestoreCursor;
  GCursorX := X;
  GCursorY := Y;
  for DY := 0 to CursorBox * GScale - 1 do
    for DX := 0 to CursorBox * GScale - 1 do
    begin
      GCursorValid[DY, DX] := False;
      PX := GFrameOriginX + (X - 1) * GScale + DX;
      PY := GFrameOriginY + (Y - 1) * GScale + DY;
      if (PX < 0) or (PY < 0) or
         (PX >= LongInt(GSurface.Width)) or
         (PY >= LongInt(GSurface.Height)) then Continue;
      if not CursorPixel(DX div GScale, DY div GScale, Black) then Continue;
      Source := PixelAddress(PX, PY);
      for B := 0 to GSurface.BytesPerPixel - 1 do
        GCursorSaved[DY, DX, B] := PByte(PtrUInt(Source) + PtrUInt(B))^;
      GCursorValid[DY, DX] := True;
      if Black then
        Color.Red := 0
      else
        Color.Red := 255;
      Color.Green := Color.Red;
      Color.Blue := Color.Red;
      Drawn := WsmGopSurfacePutPixel(GSurface, PX, PY, Color);
      if not Drawn then GCursorValid[DY, DX] := False;
    end;
  GCursorVisible := True;
end;

function WsmKernelInputInit(BootInfo: Pointer): LongInt; cdecl;
  public name 'wsm_kernel_input_init';
var
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  BootStatus: TWsmBootInfoStatus;
  GopStatus: Byte;
begin
  WsmKernelInputInit := 1;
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
    WsmKernelInputInit := 2;
    Exit;
  end;

  if (GSurface.Width < InputFrameWidth) or
     (GSurface.Height < InputFrameHeight) then
  begin
    WsmKernelInputInit := 3;
    Exit;
  end;
  WsmGopSurfaceSetClipWhole(GSurface);
  GFrameWidth := InputFrameWidth;
  GFrameHeight := InputFrameHeight;
  GScale := WsmGopIntegerScale(GSurface, GFrameWidth, GFrameHeight);
  GFrameOriginX := (LongInt(GSurface.Width) - GFrameWidth * GScale) div 2;
  GFrameOriginY := (LongInt(GSurface.Height) - GFrameHeight * GScale) div 2;
  WsmInputInit(GFrameWidth, GFrameHeight);
  GMouseSpeedNum := 1;
  GMouseSpeedDen := 1;
  WsmKernelInputSetMouseScale(GMouseSpeedNum, GMouseSpeedDen);
  WsmKernelInputRepeatRestart;
  GCursorVisible := False;
  CursorInit;
  if WsmVmMouseInit then
    Say('WSM-K1 POINTER=absolute'#10);
  WsmKernelInputInit := 0;
end;

function WsmKernelInputPoll(var Event: TWsmInputEvent): LongInt; cdecl;
  public name 'wsm_kernel_input_poll';
var
  Raw: LongInt;
  Budget: LongInt;
  P: TWsmVmMousePacket;
begin
  WsmKernelInputPoll := 0;
  Budget := 0;
  while Budget < 64 do
  begin
    if WsmKernelIrqPopRaw(Raw) = 0 then Break;
    WsmInputFeedRaw(Raw);
    Inc(Budget);
  end;

  while WsmVmMouseRead(P) do
      WsmInputFeedAbsolute(
        (LongInt(Int64(P.X) * GSurface.Width div 65536) - GFrameOriginX) div GScale,
        (LongInt(Int64(P.Y) * GSurface.Height div 65536) - GFrameOriginY) div GScale,
        P.Buttons);

  if Assigned(WsmKernelInputUsbPoll) then
    WsmKernelInputUsbPoll;

  UpdateKeyboardRepeat(Int64(WsmKernelIrqTicksRead));
  if not WsmInputPop(Event) then Exit;
  { The caller dispatches the event first, then paints the cursor above any windows. }
  WsmKernelInputPoll := 1;
end;

procedure WsmKernelInputSetViewport(Width, Height, OriginX, OriginY, Scale: LongInt);
begin
  if (Width < 1) or (Height < 1) or (Scale < 1) or (Scale > 4) then
    Exit;
  if (OriginX < 0) or (OriginY < 0) or
     (QWord(OriginX) + QWord(Width) * QWord(Scale) > GSurface.Width) or
     (QWord(OriginY) + QWord(Height) * QWord(Scale) > GSurface.Height) then
    Exit;
  RestoreCursor;
  GFrameWidth := Width;
  GFrameHeight := Height;
  GFrameOriginX := OriginX;
  GFrameOriginY := OriginY;
  GScale := Scale;
  WsmInputInit(GFrameWidth, GFrameHeight);
  WsmKernelInputSetMouseScale(GMouseSpeedNum, GMouseSpeedDen);
  WsmKernelInputRepeatRestart;
end;

procedure WsmKernelInputHideCursor;
begin
  RestoreCursor;
end;

procedure WsmKernelInputDrawCursor;
begin
  if WsmPointerHidden then
    RestoreCursor
  else
    DrawCursor(WsmInputMouseX, WsmInputMouseY);
end;

end.
