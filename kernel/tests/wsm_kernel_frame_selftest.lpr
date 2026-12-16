{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_kernel_frame_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils,
  wsm.bootinfo,
  wsm.gop_surface,
  wsm.kernel_frame;

const
  GoldenWidth = 960;
  GoldenHeight = 540;
  GoldenStride = (GoldenWidth + 7) div 8;
  GoldenFrameBytes = GoldenStride * GoldenHeight;

  FW = 1024;
  FH = 600;
  FS = FW;
  FB = FS * FH * 4;

type
  TGoldenBytes = array[0..GoldenFrameBytes - 1] of Byte;

var
  Boot: array[0..127] of Byte;
  Buffer: array[0..FB - 1] of Byte;
  TestBits: TGoldenBytes;
  Checks, Failures: LongInt;

{ Test-only replacement for the immutable .incbin symbol in frame-data.s. }
function TestFrameBitsPtr: PByte; cdecl;
  public name 'wsm_kernel_frame_bits_ptr';
begin
  Result := @TestBits[0];
end;

procedure Check(const N: string; OK: Boolean);
begin
  Inc(Checks);
  if OK then
    WriteLn('PASS ', N)
  else
  begin
    WriteLn('FAIL ', N);
    Inc(Failures);
  end;
end;

procedure Put32(O: LongInt; V: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 3 do
    Boot[O + I] := Byte(V shr (I * 8));
end;

procedure Put64(O: LongInt; V: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    Boot[O + I] := Byte(V shr (I * 8));
end;

procedure Setup;
begin
  FillChar(Boot, SizeOf(Boot), 0);
  FillChar(Buffer, SizeOf(Buffer), 0);
  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET, 0);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BUFFER_OFFSET, QWord(PtrUInt(@Buffer[0])));
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET, FB);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET, FW);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET, FH);
  Put32(WSM_BOOTINFO_FRAMEBUFFER_PIXEL_FORMAT_OFFSET, 0);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET, 4);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET, FS);
end;

procedure TestDescriptor;
var
  F: TWsmFramebufferInfo;
  D: QWord;
  S: TWsmBootInfoStatus;
begin
  Setup;
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('valid descriptor', S = WSM_BOOTINFO_STATUS_OK);
  Check('virtual address', F.Buffer = @Buffer[0]);
  Check('dimensions and stride', (F.Width = FW) and (F.Height = FH) and (F.Stride = FS));
  Check('RGB32 fields', (F.BytesPerPixel = 4) and (F.PixelFormat = 0));

  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET, 1);
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('optional none rejected', S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_NONE);

  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET, 2);
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('invalid tag rejected', S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_INVALID_TAG);

  Setup;
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET, 2);
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('unsupported format rejected', S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_FORMAT);

  Setup;
  Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET, FW - 1);
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('short stride rejected', S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_GEOMETRY);

  Setup;
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET, 32);
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('short buffer rejected', S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_SHORT_BUFFER);

  Setup;
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BUFFER_OFFSET, QWord(High(PtrUInt) - 7));
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('framebuffer address range overflow rejected',
    S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW);

  Setup;
  Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET, High(QWord));
  S := WsmBootInfoReadFramebuffer(@Boot[0], F, D);
  Check('stride multiplication overflow rejected',
    S = WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW);

  S := WsmBootInfoReadFramebuffer(nil, F, D);
  Check('nil BootInfo rejected', S = WSM_BOOTINFO_STATUS_MISSING);
end;

procedure TestSurfaceFormats;
var
  S: TWsmGopSurface;
  Ink: TWsmGopColor;
  Status: Byte;
  Pixels: QWord;
  P: LongInt;
begin
  Ink.Red := 10;
  Ink.Green := 20;
  Ink.Blue := 30;

  FillChar(Buffer, SizeOf(Buffer), 0);
  Status := WsmGopSurfaceInit(S, @Buffer[0], 36, 4, 2, 6, 3, WSM_GOP_PIXEL_BGR);
  Check('BGR24 surface init', Status = WSM_GOP_STATUS_OK);
  Check('BGR24 pixel accepted', WsmGopSurfacePutPixel(S, 1, 1, Ink));
  P := (1 * 6 + 1) * 3;
  Check('BGR24 channel order', (Buffer[P] = 30) and (Buffer[P + 1] = 20) and (Buffer[P + 2] = 10));
  FillChar(Buffer[36], 4, $5A);
  Check('last visible BGR24 pixel accepted', WsmGopSurfacePutPixel(S, 3, 1, Ink));
  Check('last visible BGR24 pixel channel order',
    (Buffer[27] = 30) and (Buffer[28] = 20) and (Buffer[29] = 10));
  Check('write leaves bytes beyond declared framebuffer untouched',
    (Buffer[36] = $5A) and (Buffer[37] = $5A) and
    (Buffer[38] = $5A) and (Buffer[39] = $5A));
  Check('BGR24 row padding untouched', (Buffer[30] = 0) and (Buffer[35] = 0));

  WsmGopSurfaceSetClip(S, 1, 1, 3, 2);
  Pixels := WsmGopSurfaceFillRect(S, 0, 0, 4, 2, Ink);
  Check('half-open clipping pixel count', Pixels = 2);
  Check('clipping excludes left neighbour', (Buffer[18] = 0) and (Buffer[19] = 0) and (Buffer[20] = 0));
  Check('clipping preserves the existing right neighbour',
    (Buffer[27] = 30) and (Buffer[28] = 20) and (Buffer[29] = 10));

  FillChar(Buffer[0], 36, $CC);
  Pixels := WsmGopSurfaceFillSpan(S, -5, 10, 1, Ink);
  Check('clipped horizontal span writes exact pixel count', Pixels = 2);
  Check('clipped span writes first pixel in clip',
    (Buffer[21] = 30) and (Buffer[22] = 20) and (Buffer[23] = 10));
  Check('clipped span writes last pixel in clip',
    (Buffer[24] = 30) and (Buffer[25] = 20) and (Buffer[26] = 10));
  Check('clipped span preserves both outside neighbours',
    (Buffer[18] = $CC) and (Buffer[19] = $CC) and (Buffer[20] = $CC) and
    (Buffer[27] = $CC) and (Buffer[28] = $CC) and (Buffer[29] = $CC));

  FillChar(Buffer, SizeOf(Buffer), 0);
  Status := WsmGopSurfaceInit(S, @Buffer[0], 12, 2, 2, 2, 3, WSM_GOP_PIXEL_RGB);
  Check('RGB24 surface init', Status = WSM_GOP_STATUS_OK);
  Check('RGB24 pixel accepted', WsmGopSurfacePutPixel(S, 1, 1, Ink));
  P := (1 * 2 + 1) * 3;
  Check('RGB24 channel order', (Buffer[P] = 10) and (Buffer[P + 1] = 20) and (Buffer[P + 2] = 30));

  FillChar(Buffer, SizeOf(Buffer), $A5);
  Status := WsmGopSurfaceInit(S, @Buffer[0], 24, 2, 2, 3, 4, WSM_GOP_PIXEL_RGB);
  Check('RGB32 surface init', Status = WSM_GOP_STATUS_OK);
  Check('RGB32 pixel accepted', WsmGopSurfacePutPixel(S, 1, 0, Ink));
  P := 4;
  Check('RGB32 channel and reserved byte', (Buffer[P] = 10) and (Buffer[P + 1] = 20) and
    (Buffer[P + 2] = 30) and (Buffer[P + 3] = 0));
  Check('RGB32 stride padding untouched', (Buffer[8] = $A5) and (Buffer[11] = $A5));

  FillChar(Buffer, SizeOf(Buffer), 0);
  Status := WsmGopSurfaceInit(S, @Buffer[0], 16, 2, 2, 2, 4, WSM_GOP_PIXEL_BGR);
  Check('BGR32 surface init', Status = WSM_GOP_STATUS_OK);
  Check('BGR32 pixel accepted', WsmGopSurfacePutPixel(S, 0, 1, Ink));
  P := 8;
  Check('BGR32 channel and reserved byte', (Buffer[P] = 30) and (Buffer[P + 1] = 20) and
    (Buffer[P + 2] = 10) and (Buffer[P + 3] = 0));

  FillChar(Buffer, SizeOf(Buffer), $5A);
  Status := WsmGopSurfaceInit(S, @Buffer[0], 23, 2, 2, 3, 4, WSM_GOP_PIXEL_RGB);
  Check('short surface rejected', Status = WSM_GOP_STATUS_SHORT_BUFFER);
  Check('rejected surface cannot write', not WsmGopSurfacePutPixel(S, 0, 0, Ink));
  Check('rejected surface leaves memory untouched', Buffer[0] = $5A);

  Status := WsmGopSurfaceInit(S, Pointer(PtrUInt(High(PtrUInt) - 7)),
    16, 2, 2, 2, 4, WSM_GOP_PIXEL_RGB);
  Check('framebuffer address range overflow rejected',
    Status = WSM_GOP_STATUS_ADDRESS_OVERFLOW);
  Check('overflow surface remains disabled',
    not WsmGopSurfacePutPixel(S, 0, 0, Ink));
end;

procedure TestRender;
var
  OX, OY, P: LongInt;
  Status: LongInt;
begin
  Setup;
  FillChar(TestBits, SizeOf(TestBits), 0);
  TestBits[0] := $80;  { PBM pixel (0,0) is black. }
  TestBits[GoldenStride] := $03;       { row 1: pixels 6 and 7 }
  TestBits[GoldenStride + 1] := $E0;   { row 1: pixels 8, 9 and 10 }
  TestBits[GoldenFrameBytes - 1] := $01; { PBM pixel (959,539) is black. }

  Status := WsmKernelDrawFrame(@Boot[0]);
  Check('frame renderer success', Status = 0);

  OX := (FW - GoldenWidth) div 2;
  OY := (FH - GoldenHeight) div 2;
  P := (OY * FS + OX) * 4;
  Check('golden top-left bit copied', (Buffer[P] = 0) and (Buffer[P + 1] = 0) and (Buffer[P + 2] = 0));
  Check('golden adjacent white pixel', (Buffer[P + 4] = 255) and (Buffer[P + 5] = 255) and (Buffer[P + 6] = 255));

  P := ((OY + GoldenHeight - 1) * FS + OX + GoldenWidth - 1) * 4;
  Check('golden bottom-right bit copied', (Buffer[P] = 0) and (Buffer[P + 1] = 0) and (Buffer[P + 2] = 0));

  { A five-pixel run crosses a PBM byte boundary: the span renderer must
    preserve both ends and leave the adjacent white pixels untouched. }
  P := ((OY + 1) * FS + OX + 6) * 4;
  Check('cross-byte black run start copied',
    (Buffer[P] = 0) and (Buffer[P + 1] = 0) and (Buffer[P + 2] = 0));
  P := ((OY + 1) * FS + OX + 10) * 4;
  Check('cross-byte black run end copied',
    (Buffer[P] = 0) and (Buffer[P + 1] = 0) and (Buffer[P + 2] = 0));
  P := ((OY + 1) * FS + OX + 5) * 4;
  Check('cross-byte run left neighbour remains white',
    (Buffer[P] = 255) and (Buffer[P + 1] = 255) and (Buffer[P + 2] = 255));
  P := ((OY + 1) * FS + OX + 11) * 4;
  Check('cross-byte run right neighbour remains white',
    (Buffer[P] = 255) and (Buffer[P + 1] = 255) and (Buffer[P + 2] = 255));

  P := 0;
  Check('outside golden remains white', (Buffer[P] = 255) and (Buffer[P + 1] = 255) and (Buffer[P + 2] = 255));

  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET, 1);
  Check('missing framebuffer fails closed', WsmKernelDrawFrame(@Boot[0]) <> 0);
end;

begin
  Checks := 0;
  Failures := 0;
  TestDescriptor;
  TestSurfaceFormats;
  TestRender;
  WriteLn('K0 SELFTEST: ', Checks - Failures, '/', Checks, ' passed');
  if Failures <> 0 then
    Halt(1);
end.
