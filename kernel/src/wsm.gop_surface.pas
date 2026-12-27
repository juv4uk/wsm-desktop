{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/wsm.gop_surface.pas; зміни: походження та підключення до K0. }
unit wsm.gop_surface;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

{
  Borrowed view of the UEFI GOP linear framebuffer.

  This unit owns no memory and calls no UEFI Boot Services. The caller passes
  the virtual framebuffer address and the measured BootInfo descriptor fields.
  Only RGB/BGR 24-bit and 32-bit pixels are admitted in this first slice.
  A rejected descriptor leaves the surface disabled and cannot be drawn to.
}

interface

type
  TWsmGopColor = packed record
    Red: Byte;
    Green: Byte;
    Blue: Byte;
  end;

  TWsmGopSurface = record
    Base: PByte;
    ByteLength: QWord;
    Width: QWord;
    Height: QWord;
    Stride: QWord;             { pixels per scanline, not bytes }
    BytesPerPixel: Byte;
    PixelFormat: Byte;         { 0 = RGB, 1 = BGR; BootInfo ABI }
    ClipLeft: LongInt;
    ClipTop: LongInt;
    ClipRight: LongInt;        { half-open }
    ClipBottom: LongInt;       { half-open }
    Ready: Byte;
  end;

const
  WSM_GOP_STATUS_OK = 0;
  WSM_GOP_STATUS_NULL_BUFFER = 1;
  WSM_GOP_STATUS_BAD_GEOMETRY = 2;
  WSM_GOP_STATUS_UNSUPPORTED_FORMAT = 3;
  WSM_GOP_STATUS_SHORT_BUFFER = 4;
  WSM_GOP_STATUS_ADDRESS_OVERFLOW = 5;

  WSM_GOP_PIXEL_RGB = 0;
  WSM_GOP_PIXEL_BGR = 1;

function WsmGopSurfaceInit(
  var Surface: TWsmGopSurface;
  BufferStart: Pointer;
  ByteLength, Width, Height, Stride: QWord;
  BytesPerPixel, PixelFormat: Byte
): Byte;

procedure WsmGopSurfaceSetClip(
  var Surface: TWsmGopSurface;
  Left, Top, Right, Bottom: LongInt
);

procedure WsmGopSurfaceSetClipWhole(var Surface: TWsmGopSurface);

{ Найбільше ціле збільшення кадру W x H, що вміщується в екран (1..4). Ціле, щоб
  пікселі шрифту й значків лишались різкими (як на хості). }
function WsmGopIntegerScale(const Surface: TWsmGopSurface; W, H: LongInt): LongInt;

function WsmGopSurfacePutPixel(
  var Surface: TWsmGopSurface;
  X, Y: LongInt;
  const Color: TWsmGopColor
): Boolean;

{ Відрізок 1-бітного рядка (старший біт лівий, 1 = чорний) на рядок екрана Y:
  біти X1..X2-1 рядка Bits лягають у пікселі DstX + X. Вісім пікселів за раз з
  таблиці, без виклику на кожну точку. Повертає кількість записаних пікселів. }
function WsmGopSurfaceBlitMono(
  var Surface: TWsmGopSurface;
  Bits: PByte;
  X1, X2, DstX, Y: LongInt
): QWord;

function WsmGopSurfaceFillSpan(
  var Surface: TWsmGopSurface;
  X1, X2, Y: LongInt;
  const Color: TWsmGopColor
): QWord;

function WsmGopSurfaceFillRect(
  var Surface: TWsmGopSurface;
  X1, Y1, X2, Y2: LongInt;
  const Color: TWsmGopColor
): QWord;

implementation

function WsmGopIntegerScale(const Surface: TWsmGopSurface; W, H: LongInt): LongInt;
begin
  WsmGopIntegerScale := 1;
  while (WsmGopIntegerScale < 4) and (QWord(W) * QWord(WsmGopIntegerScale + 1) <= Surface.Width) and
        (QWord(H) * QWord(WsmGopIntegerScale + 1) <= Surface.Height) do
    Inc(WsmGopIntegerScale);
end;

{ Обнулення без RTL: у freestanding-збірці FillChar не вбудовується й не лінкується. }
procedure WsmZeroBytes(P: Pointer; N: PtrUInt);
var
  Idx: PtrUInt;
begin
  Idx := 0;
  while Idx < N do
  begin
    PByte(PtrUInt(P) + Idx)^ := 0;
    Inc(Idx);
  end;
end;



procedure StorePixel(
  var Surface: TWsmGopSurface;
  X, Y: LongInt;
  const Color: TWsmGopColor
);
var
  Offset: QWord;
  Dest: PByte;
begin
  Offset := (QWord(Y) * Surface.Stride + QWord(X)) *
    QWord(Surface.BytesPerPixel);
  Dest := PByte(PtrUInt(Surface.Base) + PtrUInt(Offset));

  if Surface.PixelFormat = WSM_GOP_PIXEL_RGB then
  begin
    Dest^ := Color.Red;
    PByte(PtrUInt(Dest) + 1)^ := Color.Green;
    PByte(PtrUInt(Dest) + 2)^ := Color.Blue;
  end
  else
  begin
    Dest^ := Color.Blue;
    PByte(PtrUInt(Dest) + 1)^ := Color.Green;
    PByte(PtrUInt(Dest) + 2)^ := Color.Red;
  end;

  { UEFI GOP's fourth byte is the reserved channel, not alpha. }
  if Surface.BytesPerPixel = 4 then
    PByte(PtrUInt(Dest) + 3)^ := 0;
end;

function WsmGopSurfaceInit(
  var Surface: TWsmGopSurface;
  BufferStart: Pointer;
  ByteLength, Width, Height, Stride: QWord;
  BytesPerPixel, PixelFormat: Byte
): Byte;
var
  RowBytes: QWord;
  RequiredBytes: QWord;
  BaseAddress: QWord;
begin
  WsmZeroBytes(@Surface, SizeOf(Surface));

  if BufferStart = nil then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_NULL_BUFFER; Exit; end;

  if (Width = 0) or (Height = 0) or (Stride < Width) or
     (Width > QWord(High(LongInt))) or
     (Height > QWord(High(LongInt))) then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_BAD_GEOMETRY; Exit; end;

  if ((BytesPerPixel <> 3) and (BytesPerPixel <> 4)) or
     ((PixelFormat <> WSM_GOP_PIXEL_RGB) and
      (PixelFormat <> WSM_GOP_PIXEL_BGR)) then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_UNSUPPORTED_FORMAT; Exit; end;

  if Stride > High(QWord) div QWord(BytesPerPixel) then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_ADDRESS_OVERFLOW; Exit; end;
  RowBytes := Stride * QWord(BytesPerPixel);

  if Height > High(QWord) div RowBytes then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_ADDRESS_OVERFLOW; Exit; end;
  RequiredBytes := RowBytes * Height;

  if ByteLength < RequiredBytes then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_SHORT_BUFFER; Exit; end;

  BaseAddress := QWord(PtrUInt(BufferStart));
  if (RequiredBytes > QWord(High(PtrUInt))) or
     (BaseAddress > QWord(High(PtrUInt)) - RequiredBytes) then
    begin WsmGopSurfaceInit := WSM_GOP_STATUS_ADDRESS_OVERFLOW; Exit; end;

  Surface.Base := PByte(BufferStart);
  Surface.ByteLength := ByteLength;
  Surface.Width := Width;
  Surface.Height := Height;
  Surface.Stride := Stride;
  Surface.BytesPerPixel := BytesPerPixel;
  Surface.PixelFormat := PixelFormat;
  Surface.ClipLeft := 0;
  Surface.ClipTop := 0;
  Surface.ClipRight := LongInt(Width);
  Surface.ClipBottom := LongInt(Height);
  Surface.Ready := 1;
  WsmGopSurfaceInit := WSM_GOP_STATUS_OK;
end;

procedure WsmGopSurfaceSetClip(
  var Surface: TWsmGopSurface;
  Left, Top, Right, Bottom: LongInt
);
var
  WidthLimit, HeightLimit: LongInt;
begin
  if Surface.Ready <> 1 then
    Exit;

  WidthLimit := LongInt(Surface.Width);
  HeightLimit := LongInt(Surface.Height);

  if Left < 0 then Left := 0;
  if Top < 0 then Top := 0;
  if Right < 0 then Right := 0;
  if Bottom < 0 then Bottom := 0;

  if Left > WidthLimit then Left := WidthLimit;
  if Right > WidthLimit then Right := WidthLimit;
  if Top > HeightLimit then Top := HeightLimit;
  if Bottom > HeightLimit then Bottom := HeightLimit;

  if Right < Left then Right := Left;
  if Bottom < Top then Bottom := Top;

  Surface.ClipLeft := Left;
  Surface.ClipTop := Top;
  Surface.ClipRight := Right;
  Surface.ClipBottom := Bottom;
end;

procedure WsmGopSurfaceSetClipWhole(var Surface: TWsmGopSurface);
begin
  if Surface.Ready <> 1 then
    Exit;
  Surface.ClipLeft := 0;
  Surface.ClipTop := 0;
  Surface.ClipRight := LongInt(Surface.Width);
  Surface.ClipBottom := LongInt(Surface.Height);
end;

function WsmGopSurfacePutPixel(
  var Surface: TWsmGopSurface;
  X, Y: LongInt;
  const Color: TWsmGopColor
): Boolean;
begin
  WsmGopSurfacePutPixel := False;
  if Surface.Ready <> 1 then
    Exit;
  if (X < Surface.ClipLeft) or (X >= Surface.ClipRight) or
     (Y < Surface.ClipTop) or (Y >= Surface.ClipBottom) then
    Exit;

  StorePixel(Surface, X, Y, Color);
  WsmGopSurfacePutPixel := True;
end;

type
  TMonoEight = array[0..3] of QWord;   { вісім 32-бітних пікселів }

var
  { Чорний і білий однакові в RGB та BGR; четвертий байт нуль. }
  MonoTable: array[0..255] of TMonoEight;
  MonoReady: Boolean = False;

procedure MonoBuild;
var
  V, I: LongInt;
  P: PLongWord;
begin
  for V := 0 to 255 do
  begin
    P := PLongWord(@MonoTable[V]);
    for I := 0 to 7 do
    begin
      if (V and ($80 shr I)) <> 0 then
        P^ := 0
      else
        P^ := $00FFFFFF;
      Inc(P);
    end;
  end;
  MonoReady := True;
end;

function WsmGopSurfaceBlitMono(
  var Surface: TWsmGopSurface;
  Bits: PByte;
  X1, X2, DstX, Y: LongInt
): QWord;
var
  X: LongInt;
  Row: PByte;
  Out8: PQWord;
  Src: ^TMonoEight;
  Color: TWsmGopColor;

  procedure One(AX: LongInt);
  begin
    if (Bits[AX shr 3] and ($80 shr (AX and 7))) <> 0 then
      Color.Red := 0
    else
      Color.Red := 255;
    Color.Green := Color.Red;
    Color.Blue := Color.Red;
    StorePixel(Surface, DstX + AX, Y, Color);
  end;

begin
  WsmGopSurfaceBlitMono := 0;
  if (Surface.Ready <> 1) or (Bits = nil) then
    Exit;
  if (Y < Surface.ClipTop) or (Y >= Surface.ClipBottom) then
    Exit;
  if X1 < 0 then
    X1 := 0;
  if DstX + X1 < Surface.ClipLeft then
    X1 := Surface.ClipLeft - DstX;
  if DstX + X2 > Surface.ClipRight then
    X2 := Surface.ClipRight - DstX;
  if X2 <= X1 then
    Exit;
  WsmGopSurfaceBlitMono := QWord(X2 - X1);

  X := X1;
  if Surface.BytesPerPixel = 4 then
  begin
    if not MonoReady then
      MonoBuild;
    while (X < X2) and ((X and 7) <> 0) do
    begin
      One(X);
      Inc(X);
    end;
    Row := Surface.Base + (QWord(Y) * Surface.Stride) * 4;
    Out8 := PQWord(Row + PtrInt(DstX + X) * 4);
    while X + 8 <= X2 do
    begin
      Src := @MonoTable[Bits[X shr 3]];
      Out8[0] := Src^[0];
      Out8[1] := Src^[1];
      Out8[2] := Src^[2];
      Out8[3] := Src^[3];
      Inc(Out8, 4);
      Inc(X, 8);
    end;
  end;
  while X < X2 do
  begin
    One(X);
    Inc(X);
  end;
end;

function WsmGopSurfaceFillSpan(
  var Surface: TWsmGopSurface;
  X1, X2, Y: LongInt;
  const Color: TWsmGopColor
): QWord;
var
  X: LongInt;
  Value: LongWord;
  Dest: PLongWord;
begin
  WsmGopSurfaceFillSpan := 0;
  if Surface.Ready <> 1 then
    Exit;
  if (Y < Surface.ClipTop) or (Y >= Surface.ClipBottom) then
    Exit;

  if X1 < Surface.ClipLeft then
    X1 := Surface.ClipLeft;
  if X2 > Surface.ClipRight then
    X2 := Surface.ClipRight;
  if X2 <= X1 then
    Exit;

  if Surface.BytesPerPixel = 4 then
  begin
    { Один 32-бітний запис на піксель замість трьох байтових: кадровий буфер повільний. }
    if Surface.PixelFormat = WSM_GOP_PIXEL_RGB then
      Value := LongWord(Color.Red) or (LongWord(Color.Green) shl 8) or (LongWord(Color.Blue) shl 16)
    else
      Value := LongWord(Color.Blue) or (LongWord(Color.Green) shl 8) or (LongWord(Color.Red) shl 16);
    Dest := PLongWord(PtrUInt(Surface.Base) +
      PtrUInt((QWord(Y) * Surface.Stride + QWord(X1)) * 4));
    for X := X1 to X2 - 1 do
    begin
      Dest^ := Value;
      Inc(Dest);
    end;
  end
  else
    for X := X1 to X2 - 1 do
      StorePixel(Surface, X, Y, Color);
  WsmGopSurfaceFillSpan := QWord(X2 - X1);
end;

function WsmGopSurfaceFillRect(
  var Surface: TWsmGopSurface;
  X1, Y1, X2, Y2: LongInt;
  const Color: TWsmGopColor
): QWord;
var
  Y: LongInt;
begin
  WsmGopSurfaceFillRect := 0;
  if Surface.Ready <> 1 then
    Exit;

  if Y1 < Surface.ClipTop then
    Y1 := Surface.ClipTop;
  if Y2 > Surface.ClipBottom then
    Y2 := Surface.ClipBottom;
  if Y2 <= Y1 then
    Exit;

  for Y := Y1 to Y2 - 1 do
    Inc(WsmGopSurfaceFillRect, WsmGopSurfaceFillSpan(Surface, X1, X2, Y, Color));
end;

end.
