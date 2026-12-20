{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/wsm.gop_surface.pas; зм╕ни: походження та п╕дключення до K0. }
unit wsm.gop_surface;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

{ Найб╕льше ц╕ле зб╕льшення кадру W x H, що вм╕щу╓ться в екран (1..4). Ц╕ле, щоб
  п╕ксел╕ шрифту й значк╕в лишались р╕зкими (як на хост╕). }
function WsmGopIntegerScale(const Surface: TWsmGopSurface; W, H: LongInt): LongInt;

function WsmGopSurfacePutPixel(
  var Surface: TWsmGopSurface;
  X, Y: LongInt;
  const Color: TWsmGopColor
): Boolean;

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
  Result := 1;
  while (Result < 4) and (QWord(W) * QWord(Result + 1) <= Surface.Width) and
        (QWord(H) * QWord(Result + 1) <= Surface.Height) do
    Inc(Result);
end;

{ Обнулення без RTL: у freestanding-зб╕рц╕ FillChar не вбудову╓ться й не л╕нку╓ться. }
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
    Exit(WSM_GOP_STATUS_NULL_BUFFER);

  if (Width = 0) or (Height = 0) or (Stride < Width) or
     (Width > QWord(High(LongInt))) or
     (Height > QWord(High(LongInt))) then
    Exit(WSM_GOP_STATUS_BAD_GEOMETRY);

  if ((BytesPerPixel <> 3) and (BytesPerPixel <> 4)) or
     ((PixelFormat <> WSM_GOP_PIXEL_RGB) and
      (PixelFormat <> WSM_GOP_PIXEL_BGR)) then
    Exit(WSM_GOP_STATUS_UNSUPPORTED_FORMAT);

  if Stride > High(QWord) div QWord(BytesPerPixel) then
    Exit(WSM_GOP_STATUS_ADDRESS_OVERFLOW);
  RowBytes := Stride * QWord(BytesPerPixel);

  if Height > High(QWord) div RowBytes then
    Exit(WSM_GOP_STATUS_ADDRESS_OVERFLOW);
  RequiredBytes := RowBytes * Height;

  if ByteLength < RequiredBytes then
    Exit(WSM_GOP_STATUS_SHORT_BUFFER);

  BaseAddress := QWord(PtrUInt(BufferStart));
  if (RequiredBytes > QWord(High(PtrUInt))) or
     (BaseAddress > QWord(High(PtrUInt)) - RequiredBytes) then
    Exit(WSM_GOP_STATUS_ADDRESS_OVERFLOW);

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
  Result := WSM_GOP_STATUS_OK;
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
  Result := False;
  if Surface.Ready <> 1 then
    Exit;
  if (X < Surface.ClipLeft) or (X >= Surface.ClipRight) or
     (Y < Surface.ClipTop) or (Y >= Surface.ClipBottom) then
    Exit;

  StorePixel(Surface, X, Y, Color);
  Result := True;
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
  Result := 0;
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
    { Один 32-б╕тний запис на п╕ксель зам╕сть трьох байтових: кадровий буфер пов╕льний. }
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
  Result := QWord(X2 - X1);
end;

function WsmGopSurfaceFillRect(
  var Surface: TWsmGopSurface;
  X1, Y1, X2, Y2: LongInt;
  const Color: TWsmGopColor
): QWord;
var
  Y: LongInt;
begin
  Result := 0;
  if Surface.Ready <> 1 then
    Exit;

  if Y1 < Surface.ClipTop then
    Y1 := Surface.ClipTop;
  if Y2 > Surface.ClipBottom then
    Y2 := Surface.ClipBottom;
  if Y2 <= Y1 then
    Exit;

  for Y := Y1 to Y2 - 1 do
    Inc(Result, WsmGopSurfaceFillSpan(Surface, X1, X2, Y, Color));
end;

end.
