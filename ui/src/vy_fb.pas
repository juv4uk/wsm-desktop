{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виведення кадру у фреймбуфер Linux /dev/fb0 (віхи M4b і M1, #948).

  Чиста частина (упаковка кольору, масштаб, малювання в пам'ять) працює й
  перевіряється на будь-якій системі. Лише робота з пристроєм залежить від Linux.

  Кадр 1 біт збільшується в ціле число разів (без згладжування) і
  центрується; решта екрана заливається фоном. Чорний піксель кадру стає
  кольором ІНК, білий кольором ПАПІР: це не змінює самого буфера, лише
  подання (так само вирішено для кольорової пари вікна).
}
unit vy_fb;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

type
  TFbInfo = record
    Width, Height, Bpp, Stride: LongInt;  { Stride в байтах }
    RedOff, RedLen, GreenOff, GreenLen, BlueOff, BlueLen: LongInt;
  end;

{ Кольори подання. }
const
  { Linux fb.h UAPI: only this packed RGB format is written directly. }
  FbTypePackedPixels = 0;
  FbVisualTrueColor = 2;
  { Format support is proven; exact hardware TRUECOLOR ramps are not. }
  FbColorFidelityStatus = 'NOT_VERIFIED';
  { Hard output bounds keep one-bit captures small and predictable. }
  FbCaptureLimitWidth = 1024;
  FbCaptureLimitHeight = 768;
  FbCaptureLimitSourceBytes = QWord(64) * 1024 * 1024;
  InkR = $10; InkG = $10; InkB = $18;
  PaperR = $F2; PaperG = $F0; PaperB = $E6;
  MarginR = $28; MarginG = $30; MarginB = $40;

{ Перевіряє формат і безпечний розмір буфера для заданого fbdev-режиму. }
{ Accept only raw packed truecolor RGB without an alpha plane. }
function FbModeSupported(AType, ATypeAux, AVisual, TransparencyLength: LongWord): Boolean;
function FbBufferSize(const I: TFbInfo; out RequiredBytes: QWord): Boolean;
{ Додатково перевіряє, що драйвер повідомив достатній обсяг відеопам'яті. }
function FbMemoryFits(const I: TFbInfo; AvailableBytes: QWord;
  out RequiredBytes: QWord): Boolean;
{ Validates virtual geometry against visible mode, line_length and smem_len. }
function FbVirtualBufferFits(const I: TFbInfo; VirtualWidth, VirtualHeight,
  AvailableBytes: QWord; out VirtualBytes: QWord): Boolean;
{ Requires the mmap extent and staging array to match the mode's exact size. }
function FbMappedBufferValid(const I: TFbInfo; MappedBytes, StagingBytes: QWord;
  out RequiredBytes: QWord): Boolean;

function PackRgb(const I: TFbInfo; R, G, B: Byte): QWord;
{ Ціле збільшення, що вміщує кадр. False, якщо екран менший за кадр. }
function FbScale(const I: TFbInfo; const F: TFrame; out Scale, OffX, OffY: LongInt): Boolean;
{ Малює кадр у пам'ять розміром Stride*Height. Підтримує 16, 24, 32 біти. }
function RenderToBuffer(const I: TFbInfo; const F: TFrame; Buf: PByte): Boolean;
{ Decode packed little-endian RGB scanout into a bounded 1-bit frame (pure memory operation). }
function FbCaptureToFrame(const I: TFbInfo; Source: PByte; SourceBytes: QWord;
  MaxWidth, MaxHeight: LongInt; Threshold: Byte; out F: TFrame): Boolean;
{ Read-only fbdev capture. Does not change VT mode, cursor, or framebuffer contents. }
function FbCaptureReadOnly(const Path: string; MaxWidth, MaxHeight: LongInt;
  Threshold: Byte; out F: TFrame): string;

type
  { Стан відкритого пристрою. Поля змінює лише цей модуль (контракт mmap), решта їх лише передає. }
  TFbDev = record
    Fd, Tty: LongInt;
    Info: TFbInfo;
    Map: Pointer;
    Mem: array of Byte;
    MappedBytes: QWord;
    Prev: array of Byte;   { біти кадру, показаного минулого разу: перемальовуються лише змінені рядки }
    PrevW, PrevH: LongInt;
    IsOpen: Boolean;
  end;

{ Відкриває пристрій, вмикає графічний режим консолі. '' або текст помилки. }
function FbOpen(const Path: string; var D: TFbDev): string;
{ Малює кадр у пам'ять пристрою. }
function FbShow(var D: TFbDev; const F: TFrame): string;
procedure FbClose(var D: TFbDev);

{ Показує кадр і тримає його. HoldSeconds = 0 означає «поки не зупинять». }
function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;

implementation

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils;
{$ELSE}
uses
  SysUtils;
{$ENDIF}

{ Quantizes 8-bit channels into the advertised RGB component widths.
  FB_VISUAL_TRUECOLOR may have device-dependent read-only component ramps;
  this packing assumes linear ramps and does not prove colorimetric fidelity. }
function QuantizeChannel(Value: Byte; Bits: LongInt): QWord;
var
  MaxCode: QWord;
begin
  MaxCode := (QWord(1) shl Bits) - 1;
  { Round to the nearest code value for a linear component ramp. }
  Result := (QWord(Value) * MaxCode + 127) div 255;
end;

function PackRgb(const I: TFbInfo; R, G, B: Byte): QWord;
begin
  Result :=
    (QuantizeChannel(R, I.RedLen) shl I.RedOff) or
    (QuantizeChannel(G, I.GreenLen) shl I.GreenOff) or
    (QuantizeChannel(B, I.BlueLen) shl I.BlueOff);
end;

function FbScale(const I: TFbInfo; const F: TFrame; out Scale, OffX, OffY: LongInt): Boolean;
var
  SX, SY: LongInt;
begin
  Scale := 0; OffX := 0; OffY := 0;
  if (I.Width <= 0) or (I.Height <= 0) or
     (F.Width <= 0) or (F.Height <= 0) then
    Exit(False);
  SX := I.Width div F.Width;
  SY := I.Height div F.Height;
  if SX < SY then Scale := SX else Scale := SY;
  if Scale < 1 then
    Exit(False);
  OffX := (I.Width - F.Width * Scale) div 2;
  OffY := (I.Height - F.Height * Scale) div 2;
  Result := True;
end;

procedure PutPixel(const I: TFbInfo; Row: PByte; X: LongInt; Value: QWord);
var
  P: PByte;
begin
  case I.Bpp of
    16:
      begin
        P := Row + X * 2;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
      end;
    24:
      begin
        P := Row + X * 3;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
        P[2] := Byte(Value shr 16);
      end;
    32:
      begin
        P := Row + X * 4;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
        P[2] := Byte(Value shr 16);
        P[3] := Byte(Value shr 24);
      end;
  end;
end;

procedure RenderRow(const I: TFbInfo; const F: TFrame; FrameRow: LongInt;
  Scale, OffX: LongInt; Row: PByte; Ink, Paper, Margin: QWord);
var
  X, FX: LongInt;
  Value: QWord;
begin
  for X := 0 to I.Width - 1 do
  begin
    FX := X - OffX;
    if (FrameRow < 0) or (FX < 0) or (FX >= F.Width * Scale) then
      Value := Margin
    else if FrameGetPhys(F, FX div Scale, FrameRow) then
      Value := Ink
    else
      Value := Paper;
    PutPixel(I, Row, X, Value);
  end;
end;

function BitFieldsOverlap(AOff, ALen, BOff, BLen: LongInt): Boolean;
begin
  Result := (AOff < BOff + BLen) and (BOff < AOff + ALen);
end;

{ Validate all metadata before pointer arithmetic or frame access.  TFbInfo and
  TFrame are public records, so callers other than FbOpen may provide malformed
  values.  Reject rather than risk writing beyond a scanout row or reading past
  the packed frame storage. }
function FbModeSupported(AType, ATypeAux, AVisual, TransparencyLength: LongWord): Boolean;
begin
  { The renderer writes RGB bitfields directly. It does not program a CLUT
    and does not populate an alpha/transparency component. }
  Result := (AType = FbTypePackedPixels) and (ATypeAux = 0) and
    (AVisual = FbVisualTrueColor) and (TransparencyLength = 0);
end;

function FbBufferSize(const I: TFbInfo; out RequiredBytes: QWord): Boolean;
var
  BytesPerPixel, MinStride: LongInt;
begin
  RequiredBytes := 0;
  Result := False;

  if (I.Width <= 0) or (I.Height <= 0) then Exit;
  if not (I.Bpp in [16, 24, 32]) then Exit;
  BytesPerPixel := I.Bpp div 8;
  if I.Width > High(LongInt) div BytesPerPixel then Exit;
  MinStride := I.Width * BytesPerPixel;
  if (I.Stride <= 0) or (I.Stride < MinStride) then Exit;
  if I.Height > High(LongInt) div I.Stride then Exit;

  if (I.RedLen < 1) or (I.RedLen > 8) or
     (I.GreenLen < 1) or (I.GreenLen > 8) or
     (I.BlueLen < 1) or (I.BlueLen > 8) then Exit;
  if (I.RedOff < 0) or (I.GreenOff < 0) or (I.BlueOff < 0) then Exit;
  if (I.RedOff > I.Bpp - I.RedLen) or
     (I.GreenOff > I.Bpp - I.GreenLen) or
     (I.BlueOff > I.Bpp - I.BlueLen) then Exit;
  if BitFieldsOverlap(I.RedOff, I.RedLen, I.GreenOff, I.GreenLen) or
     BitFieldsOverlap(I.RedOff, I.RedLen, I.BlueOff, I.BlueLen) or
     BitFieldsOverlap(I.GreenOff, I.GreenLen, I.BlueOff, I.BlueLen) then Exit;

  RequiredBytes := QWord(I.Stride) * QWord(I.Height);
  Result := RequiredBytes <= QWord(High(LongInt));
  if not Result then RequiredBytes := 0;
end;

function FbMemoryFits(const I: TFbInfo; AvailableBytes: QWord;
  out RequiredBytes: QWord): Boolean;
begin
  Result := FbBufferSize(I, RequiredBytes);
  if not Result then Exit;
  Result := RequiredBytes <= AvailableBytes;
  if not Result then RequiredBytes := 0;
end;

function FbVirtualBufferFits(const I: TFbInfo; VirtualWidth, VirtualHeight,
  AvailableBytes: QWord; out VirtualBytes: QWord): Boolean;
var
  VisibleBytes, BytesPerPixel, MinVirtualStride: QWord;
begin
  VirtualBytes := 0;
  Result := False;
  if not FbBufferSize(I, VisibleBytes) then Exit;
  if (VirtualWidth < QWord(I.Width)) or
     (VirtualHeight < QWord(I.Height)) then Exit;

  BytesPerPixel := QWord(I.Bpp div 8);
  if (BytesPerPixel = 0) or
     (VirtualWidth > High(QWord) div BytesPerPixel) then Exit;
  MinVirtualStride := VirtualWidth * BytesPerPixel;
  if QWord(I.Stride) < MinVirtualStride then Exit;

  if VirtualHeight > High(QWord) div QWord(I.Stride) then Exit;
  VirtualBytes := QWord(I.Stride) * VirtualHeight;
  Result := (VirtualBytes >= VisibleBytes) and
    (VirtualBytes <= AvailableBytes);
  if not Result then VirtualBytes := 0;
end;

function FbMappedBufferValid(const I: TFbInfo; MappedBytes, StagingBytes: QWord;
  out RequiredBytes: QWord): Boolean;
begin
  RequiredBytes := 0;
  Result := False;
  if (MappedBytes = 0) or (StagingBytes <> MappedBytes) then Exit;
  if not FbMemoryFits(I, MappedBytes, RequiredBytes) then Exit;
  Result := RequiredBytes = MappedBytes;
  if not Result then RequiredBytes := 0;
end;

function FbLayoutValid(const I: TFbInfo; const F: TFrame): Boolean;
var
  RequiredBytes, FrameBytes: QWord;
  MinFrameStride: LongInt;
begin
  Result := False;
  if not FbBufferSize(I, RequiredBytes) then Exit;

  if (F.Width <= 0) or (F.Height <= 0) or (F.Stride <= 0) then Exit;
  MinFrameStride := F.Width div 8;
  if (F.Width mod 8) <> 0 then Inc(MinFrameStride);
  if F.Stride < MinFrameStride then Exit;

  FrameBytes := QWord(F.Stride) * QWord(F.Height);
  if (FrameBytes > QWord(High(LongInt))) or
     (FrameBytes > QWord(Length(F.Bits))) then Exit;

  Result := True;
end;

function RenderToBuffer(const I: TFbInfo; const F: TFrame; Buf: PByte): Boolean;
var
  Scale, OffX, OffY, Y, FY, K: LongInt;
  Ink, Paper, Margin: QWord;
begin
  Result := False;
  if Buf = nil then Exit;
  if not FbLayoutValid(I, F) then Exit;
  if not FbScale(I, F, Scale, OffX, OffY) then Exit;
  Ink := PackRgb(I, InkR, InkG, InkB);
  Paper := PackRgb(I, PaperR, PaperG, PaperB);
  Margin := PackRgb(I, MarginR, MarginG, MarginB);
  { поле над кадром }
  if OffY > 0 then
  begin
    RenderRow(I, F, -1, Scale, OffX, Buf, Ink, Paper, Margin);
    for Y := 1 to OffY - 1 do
      Move(Buf^, (Buf + Y * I.Stride)^, I.Stride);
  end;
  { кадр: кожен рядок малюється один раз і копіюється Scale-1 разів }
  for FY := 0 to F.Height - 1 do
  begin
    Y := OffY + FY * Scale;
    RenderRow(I, F, FY, Scale, OffX, Buf + Y * I.Stride, Ink, Paper, Margin);
    for K := 1 to Scale - 1 do
      Move((Buf + Y * I.Stride)^, (Buf + (Y + K) * I.Stride)^, I.Stride);
  end;
  { поле під кадром }
  if OffY + F.Height * Scale < I.Height then
  begin
    Y := OffY + F.Height * Scale;
    RenderRow(I, F, -1, Scale, OffX, Buf + Y * I.Stride, Ink, Paper, Margin);
    for K := Y + 1 to I.Height - 1 do
      Move((Buf + Y * I.Stride)^, (Buf + K * I.Stride)^, I.Stride);
  end;
  Result := True;
end;

function CaptureChannel(Pixel: QWord; Offset, Bits: LongInt): Byte;
var
  Mask, Code: QWord;
begin
  Mask := (QWord(1) shl Bits) - 1;
  Code := (Pixel shr Offset) and Mask;
  Result := Byte((Code * 255 + (Mask div 2)) div Mask);
end;

function FbCaptureToFrame(const I: TFbInfo; Source: PByte; SourceBytes: QWord;
  MaxWidth, MaxHeight: LongInt; Threshold: Byte; out F: TFrame): Boolean;
var
  RequiredBytes: QWord;
  OutW, OutH, X, Y, SourceX, SourceY, BytesPerPixel: LongInt;
  P: PByte;
  Pixel: QWord;
  R, G, B, Luminance: LongInt;
begin
  FrameInit(F, 0, 0);
  Result := False;
  if (Source = nil) or (MaxWidth <= 0) or (MaxHeight <= 0) then Exit;
  if (MaxWidth > FbCaptureLimitWidth) or
     (MaxHeight > FbCaptureLimitHeight) then Exit;
  if not FbBufferSize(I, RequiredBytes) then Exit;
  if SourceBytes < RequiredBytes then Exit;
  if RequiredBytes > FbCaptureLimitSourceBytes then Exit;

  OutW := I.Width;
  OutH := I.Height;
  if (OutW > MaxWidth) or (OutH > MaxHeight) then
  begin
    { Fit inside the requested box without changing the source aspect ratio. }
    if (QWord(MaxWidth) * QWord(I.Height)) <=
       (QWord(MaxHeight) * QWord(I.Width)) then
    begin
      OutW := MaxWidth;
      OutH := LongInt((QWord(I.Height) * QWord(MaxWidth)) div QWord(I.Width));
    end
    else
    begin
      OutH := MaxHeight;
      OutW := LongInt((QWord(I.Width) * QWord(MaxHeight)) div QWord(I.Height));
    end;
    if OutW < 1 then OutW := 1;
    if OutH < 1 then OutH := 1;
  end;

  BytesPerPixel := I.Bpp div 8;
  FrameInit(F, OutW, OutH);
  for Y := 0 to OutH - 1 do
  begin
    { Sample pixel centers; nearest-neighbour is deterministic and integer-only. }
    SourceY := LongInt(((QWord(Y) * 2 + 1) * QWord(I.Height)) div
      (QWord(OutH) * 2));
    if SourceY >= I.Height then SourceY := I.Height - 1;
    for X := 0 to OutW - 1 do
    begin
      SourceX := LongInt(((QWord(X) * 2 + 1) * QWord(I.Width)) div
        (QWord(OutW) * 2));
      if SourceX >= I.Width then SourceX := I.Width - 1;
      P := Source + SourceY * I.Stride + SourceX * BytesPerPixel;
      Pixel := QWord(P[0]) or (QWord(P[1]) shl 8);
      if BytesPerPixel >= 3 then
        Pixel := Pixel or (QWord(P[2]) shl 16);
      if BytesPerPixel = 4 then
        Pixel := Pixel or (QWord(P[3]) shl 24);

      R := CaptureChannel(Pixel, I.RedOff, I.RedLen);
      G := CaptureChannel(Pixel, I.GreenOff, I.GreenLen);
      B := CaptureChannel(Pixel, I.BlueOff, I.BlueLen);
      Luminance := (299 * R + 587 * G + 114 * B + 500) div 1000;
      if Luminance < Threshold then
        FrameSetPhys(F, X, Y, True);
    end;
  end;
  Result := True;
end;
{$IFDEF LINUX}
{$PACKRECORDS C}
type
  TFbBitfield = record
    offset, length, msb_right: LongWord;
  end;
  TFbVar = record
    xres, yres, xres_virtual, yres_virtual, xoffset, yoffset,
    bits_per_pixel, grayscale: LongWord;
    red, green, blue, transp: TFbBitfield;
    nonstd, activate, height, width, accel_flags, pixclock,
    left_margin, right_margin, upper_margin, lower_margin,
    hsync_len, vsync_len, sync, vmode, rotate, colorspace: LongWord;
    reserved: array[0..3] of LongWord;
  end;
  TFbFix = record
    id: array[0..15] of Char;
    smem_start: PtrUInt;
    smem_len, type_, type_aux, visual: LongWord;
    xpanstep, ypanstep, ywrapstep: Word;
    line_length: LongWord;
    mmio_start: PtrUInt;
    mmio_len, accel: LongWord;
    capabilities: Word;
    reserved: array[0..1] of Word;
  end;
{$PACKRECORDS DEFAULT}

const
  FBIOGET_VSCREENINFO = $4600;
  FBIOGET_FSCREENINFO = $4602;
  KDSETMODE = $4B3A;
  KD_TEXT = 0;
  KD_GRAPHICS = 1;
  HideCursor = #27'[?25l';
  ShowCursor = #27'[?25h';

function FbOpen(const Path: string; var D: TFbDev): string;
var
  V: TFbVar;
  X: TFbFix;
  RequiredBytes, VirtualBytes: QWord;
begin
  D.IsOpen := False;
  D.Tty := -1;
  D.Fd := -1;
  D.Map := nil;
  D.MappedBytes := 0;
  D.PrevW := 0;
  D.PrevH := 0;
  FillChar(D.Info, SizeOf(D.Info), 0);
  SetLength(D.Mem, 0);
  SetLength(D.Prev, 0);

  D.Fd := fpOpen(Path, O_RDWR);
  if D.Fd < 0 then
    Exit('не вдалося відкрити ' + Path + ' (код ' + IntToStr(fpGetErrno) + ')');
  if (fpIoctl(D.Fd, FBIOGET_VSCREENINFO, @V) <> 0) or
     (fpIoctl(D.Fd, FBIOGET_FSCREENINFO, @X) <> 0) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('ioctl фреймбуфера не вдався');
  end;

  { Storage type and visual encoding are separate fbdev ABI fields.
    This renderer supports only raw packed truecolor RGB with no alpha. }
  if not FbModeSupported(X.type_, X.type_aux, X.visual, V.transp.length) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('тип зберігання або візуальний формат фреймбуфера не підтримується');
  end;

  { TFbInfo uses signed LongInt dimensions/stride. Reject values that cannot
    be represented, as well as offsets/rotation/grayscale modes we do not map. }
  if (V.xres = 0) or (V.yres = 0) or
     (V.xres > LongWord(High(LongInt))) or
     (V.yres > LongWord(High(LongInt))) or
     (V.bits_per_pixel > LongWord(High(LongInt))) or
     (X.line_length > LongWord(High(LongInt))) or
     (V.red.offset > LongWord(High(LongInt))) or
     (V.green.offset > LongWord(High(LongInt))) or
     (V.blue.offset > LongWord(High(LongInt))) or
     (V.red.length > LongWord(High(LongInt))) or
     (V.green.length > LongWord(High(LongInt))) or
     (V.blue.length > LongWord(High(LongInt))) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('параметри фреймбуфера не вміщуються у внутрішній формат');
  end;
  if (V.xoffset <> 0) or (V.yoffset <> 0) or
     (V.grayscale <> 0) or (V.nonstd <> 0) or (V.rotate <> 0) or
     (V.red.msb_right <> 0) or (V.green.msb_right <> 0) or
     (V.blue.msb_right <> 0) or (V.transp.msb_right <> 0) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('зсув, поворот або нестандартний формат фреймбуфера не підтримується');
  end;

  D.Info.Width := LongInt(V.xres);
  D.Info.Height := LongInt(V.yres);
  D.Info.Bpp := LongInt(V.bits_per_pixel);
  D.Info.Stride := LongInt(X.line_length);
  D.Info.RedOff := LongInt(V.red.offset); D.Info.RedLen := LongInt(V.red.length);
  D.Info.GreenOff := LongInt(V.green.offset); D.Info.GreenLen := LongInt(V.green.length);
  D.Info.BlueOff := LongInt(V.blue.offset); D.Info.BlueLen := LongInt(V.blue.length);

  { Validate the full virtual screen: line_length must hold every virtual
    pixel and all virtual rows must fit the memory advertised by the driver. }
  if not FbVirtualBufferFits(D.Info, QWord(V.xres_virtual),
    QWord(V.yres_virtual), QWord(X.smem_len), VirtualBytes) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('віртуальна геометрія фреймбуфера не відповідає line_length або smem_len');
  end;

  { Map only the visible scanout area used by this renderer, after proving
    that the driver's entire virtual geometry is internally consistent. }
  if not FbMemoryFits(D.Info, QWord(X.smem_len), RequiredBytes) then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('режим фреймбуфера некоректний або smem_len замалий');
  end;

  WriteLn('фреймбуфер: ', D.Info.Width, 'x', D.Info.Height, ' ', D.Info.Bpp, ' біт, рядок ',
          D.Info.Stride, ' байт, R', D.Info.RedOff, '/', D.Info.RedLen, ' G', D.Info.GreenOff,
          '/', D.Info.GreenLen, ' B', D.Info.BlueOff, '/', D.Info.BlueLen);
  WriteLn('кольорова точність RGB: ', FbColorFidelityStatus,
          ' — FB_VISUAL_TRUECOLOR може мати пристрій-залежні read-only LUT; ',
          'PackRgb використовує лінійне квантування.');
  try
    SetLength(D.Mem, SizeInt(RequiredBytes));
  except
    fpClose(D.Fd);
    D.Fd := -1;
    Exit('не вдалося виділити буфер фреймбуфера');
  end;

  D.Map := fpMMap(nil, SizeInt(RequiredBytes), PROT_READ or PROT_WRITE, MAP_SHARED, D.Fd, 0);
  if D.Map = MAP_FAILED then
  begin
    fpClose(D.Fd);
    D.Fd := -1;
    D.Map := nil;
    D.MappedBytes := 0;
    SetLength(D.Mem, 0);
    Exit('mmap не вдався');
  end;
  D.MappedBytes := RequiredBytes;
  { Забороняємо консолі писати текст поверх кадру. Помилка не критична. }
  D.Tty := fpOpen('/dev/tty0', O_RDWR);
  if D.Tty >= 0 then
  begin
    fpIoctl(D.Tty, KDSETMODE, Pointer(PtrUInt(KD_GRAPHICS)));
    { fbcon і в графічному режимі малює блимаючий курсор: ховаємо (ESC [ ? 25 l) }
    fpWrite(D.Tty, HideCursor[1], Length(HideCursor));
  end;
  D.PrevW := 0;
  D.PrevH := 0;
  D.IsOpen := True;
  Result := '';
end;

function FbShow(var D: TFbDev; const F: TFrame): string;
var
  Scale, OffX, OffY, FY, Y, K: LongInt;
  Ink, Paper, Margin: QWord;
  RequiredBytes: QWord;
begin
  if not D.IsOpen then
    Exit('пристрій не відкрито');
  if (D.Map = nil) or (D.Map = MAP_FAILED) or
     not FbMappedBufferValid(D.Info, D.MappedBytes,
       QWord(Length(D.Mem)), RequiredBytes) then
    Exit('розмір mmap або буфера кадру змінився після відкриття пристрою');
  if not FbLayoutValid(D.Info, F) then
    Exit('некоректний кадр або формат фреймбуфера');
  if (D.PrevW <> F.Width) or (D.PrevH <> F.Height) or (Length(D.Prev) <> Length(F.Bits)) then
  begin
    if not RenderToBuffer(D.Info, F, @D.Mem[0]) then
      Exit('режим не підтримується (потрібні 16/24/32 біти й екран не менший за кадр)');
    Move(D.Mem[0], D.Map^, SizeInt(D.MappedBytes));
    D.PrevW := F.Width;
    D.PrevH := F.Height;
    D.Prev := Copy(F.Bits, 0, Length(F.Bits));
    Exit('');
  end;
  { кадр той самий за розмірами: малюємо й пересилаємо лише рядки, що змінилися }
  if not FbScale(D.Info, F, Scale, OffX, OffY) then
    Exit('режим не підтримується (потрібні 16/24/32 біти й екран не менший за кадр)');
  Ink := PackRgb(D.Info, InkR, InkG, InkB);
  Paper := PackRgb(D.Info, PaperR, PaperG, PaperB);
  Margin := PackRgb(D.Info, MarginR, MarginG, MarginB);
  for FY := 0 to F.Height - 1 do
  begin
    if CompareByte(D.Prev[FY * F.Stride], F.Bits[FY * F.Stride], F.Stride) = 0 then
      Continue;
    Y := OffY + FY * Scale;
    RenderRow(D.Info, F, FY, Scale, OffX, @D.Mem[Y * D.Info.Stride], Ink, Paper, Margin);
    for K := 1 to Scale - 1 do
      Move(D.Mem[Y * D.Info.Stride], D.Mem[(Y + K) * D.Info.Stride], D.Info.Stride);
    Move(D.Mem[Y * D.Info.Stride], (PByte(D.Map) + Y * D.Info.Stride)^, D.Info.Stride * Scale);
  end;
  D.Prev := Copy(F.Bits, 0, Length(F.Bits));
  Result := '';
end;

procedure FbClose(var D: TFbDev);
begin
  if not D.IsOpen then
    Exit;
  if D.Tty >= 0 then
  begin
    fpIoctl(D.Tty, KDSETMODE, Pointer(PtrUInt(KD_TEXT)));
    fpWrite(D.Tty, ShowCursor[1], Length(ShowCursor));
    fpClose(D.Tty);
  end;
  if (D.Map <> nil) and (D.Map <> MAP_FAILED) and (D.MappedBytes > 0) then
    fpMUnmap(D.Map, SizeInt(D.MappedBytes));
  D.Map := nil;
  D.MappedBytes := 0;
  if D.Fd >= 0 then
    fpClose(D.Fd);
  D.Fd := -1;
  D.Tty := -1;
  SetLength(D.Mem, 0);
  SetLength(D.Prev, 0);
  D.PrevW := 0;
  D.PrevH := 0;
  D.IsOpen := False;
end;

function FbCaptureReadOnly(const Path: string; MaxWidth, MaxHeight: LongInt;
  Threshold: Byte; out F: TFrame): string;
var
  FD: LongInt;
  V: TFbVar;
  X: TFbFix;
  I: TFbInfo;
  RequiredBytes, VirtualBytes: QWord;
  Map: Pointer;
begin
  FrameInit(F, 0, 0);
  FD := -1;
  Map := nil;
  RequiredBytes := 0;
  FD := fpOpen(Path, O_RDONLY or O_NONBLOCK or O_NOFOLLOW);
  if FD < 0 then
    Exit('не вдалося відкрити фреймбуфер лише для читання: ' + Path +
      ' (код ' + IntToStr(fpGetErrno) + ')');
  try
    if (fpIoctl(FD, FBIOGET_VSCREENINFO, @V) <> 0) or
       (fpIoctl(FD, FBIOGET_FSCREENINFO, @X) <> 0) then
      Exit('не вдалося прочитати параметри фреймбуфера');

    if not FbModeSupported(X.type_, X.type_aux, X.visual, V.transp.length) then
      Exit('тип зберігання або візуальний формат фреймбуфера не підтримується');

    if (V.xres = 0) or (V.yres = 0) or
       (V.xres > LongWord(High(LongInt))) or
       (V.yres > LongWord(High(LongInt))) or
       (V.bits_per_pixel > LongWord(High(LongInt))) or
       (X.line_length > LongWord(High(LongInt))) or
       (V.red.offset > LongWord(High(LongInt))) or
       (V.green.offset > LongWord(High(LongInt))) or
       (V.blue.offset > LongWord(High(LongInt))) or
       (V.red.length > LongWord(High(LongInt))) or
       (V.green.length > LongWord(High(LongInt))) or
       (V.blue.length > LongWord(High(LongInt))) then
      Exit('параметри фреймбуфера не вміщуються у внутрішній формат');

    if (V.xoffset <> 0) or (V.yoffset <> 0) or
       (V.grayscale <> 0) or (V.nonstd <> 0) or (V.rotate <> 0) or
       (V.red.msb_right <> 0) or (V.green.msb_right <> 0) or
       (V.blue.msb_right <> 0) or (V.transp.msb_right <> 0) then
      Exit('зсув, поворот або нестандартний формат фреймбуфера не підтримується');

    I.Width := LongInt(V.xres);
    I.Height := LongInt(V.yres);
    I.Bpp := LongInt(V.bits_per_pixel);
    I.Stride := LongInt(X.line_length);
    I.RedOff := LongInt(V.red.offset); I.RedLen := LongInt(V.red.length);
    I.GreenOff := LongInt(V.green.offset); I.GreenLen := LongInt(V.green.length);
    I.BlueOff := LongInt(V.blue.offset); I.BlueLen := LongInt(V.blue.length);

    if not FbVirtualBufferFits(I, QWord(V.xres_virtual),
      QWord(V.yres_virtual), QWord(X.smem_len), VirtualBytes) then
      Exit('віртуальна геометрія фреймбуфера не відповідає line_length або smem_len');

    if not FbMemoryFits(I, QWord(X.smem_len), RequiredBytes) then
      Exit('режим фреймбуфера некоректний або smem_len замалий');
    if RequiredBytes > FbCaptureLimitSourceBytes then
      Exit('розмір джерельного буфера перевищує межу захоплення');

    { The mapping is intentionally read-only. This path never opens a TTY,
      changes KD mode/cursor state, or writes to the framebuffer. }
    Map := fpMMap(nil, SizeInt(RequiredBytes), PROT_READ, MAP_SHARED, FD, 0);
    if Map = MAP_FAILED then
    begin
      Map := nil;
      Exit('не вдалося відобразити фреймбуфер лише для читання');
    end;

    if not FbCaptureToFrame(I, PByte(Map), RequiredBytes,
      MaxWidth, MaxHeight, Threshold, F) then
      Exit('кадр фреймбуфера некоректний або перевищує межі захоплення');

    Result := '';
  finally
    if (Map <> nil) and (Map <> MAP_FAILED) and (RequiredBytes > 0) then
      fpMUnmap(Map, SizeInt(RequiredBytes));
    if FD >= 0 then
      fpClose(FD);
  end;
end;
{$ELSE}
function FbCaptureReadOnly(const Path: string; MaxWidth, MaxHeight: LongInt;
  Threshold: Byte; out F: TFrame): string;
begin
  FrameInit(F, 0, 0);
  Result := 'зчитування фреймбуфера доступне лише на Linux';
end;

function FbOpen(const Path: string; var D: TFbDev): string;
begin
  D.IsOpen := False;
  Result := 'вивід у фреймбуфер доступний лише на Linux';
end;

function FbShow(var D: TFbDev; const F: TFrame): string;
begin
  Result := 'вивід у фреймбуфер доступний лише на Linux';
end;

procedure FbClose(var D: TFbDev);
begin
end;
{$ENDIF}

function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;
var
  D: TFbDev;
  Waited: LongInt;
begin
  FillChar(D, SizeOf(D), 0);
  Result := FbOpen(Dev, D);
  if Result <> '' then
    Exit;
  Waited := 0;
  repeat
    Result := FbShow(D, F);
    if Result <> '' then
      Break;
    Sleep(1000);
    Inc(Waited);
  until (HoldSeconds > 0) and (Waited >= HoldSeconds);
  FbClose(D);
end;

end.
