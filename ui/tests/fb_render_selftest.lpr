{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program fb_render_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_fb;

procedure Fail(const Message: string);
begin
  WriteLn('FAIL: ', Message);
  Halt(1);
end;

procedure CheckByte(const Name: string; Actual, Expected: Byte);
begin
  if Actual <> Expected then
    Fail(Name + ': expected $' + IntToHex(Expected, 2) +
      ', got $' + IntToHex(Actual, 2));
end;

procedure CheckPackedFormat(const Name: string; Bpp, BytesPerPixel: LongInt;
  RedOff, RedLen, GreenOff, GreenLen, BlueOff, BlueLen: LongInt;
  ExpectedBlack, ExpectedWhite: QWord);
var
  F: TFrame;
  I: TFbInfo;
  Buf: array[0..15] of Byte;
  X: LongInt;
begin
  FrameInit(F, 2, 1);
  FrameSet(F, 0, 0, True);
  FillChar(I, SizeOf(I), 0);
  I.Width := 2;
  I.Height := 1;
  I.Bpp := Bpp;
  I.Stride := 2 * BytesPerPixel + 1;
  I.RedOff := RedOff; I.RedLen := RedLen;
  I.GreenOff := GreenOff; I.GreenLen := GreenLen;
  I.BlueOff := BlueOff; I.BlueLen := BlueLen;
  FillChar(Buf, SizeOf(Buf), $A5);

  if not RenderToBuffer(I, F, @Buf[0]) then
    Fail(Name + ': valid mode was rejected');

  for X := 0 to BytesPerPixel - 1 do
  begin
    CheckByte(Name + ' black byte ' + IntToStr(X), Buf[X],
      Byte((ExpectedBlack shr (X * 8)) and $FF));
    CheckByte(Name + ' white byte ' + IntToStr(X), Buf[BytesPerPixel + X],
      Byte((ExpectedWhite shr (X * 8)) and $FF));
  end;
  CheckByte(Name + ' stride padding', Buf[2 * BytesPerPixel], $A5);
end;

procedure CheckScaledPaddedRender;
var
  F: TFrame;
  I: TFbInfo;
  Buf: array[0..207] of Byte;
  Scale, OffX, OffY, X, Y, Base: LongInt;
  R, G, B: Byte;
begin
  FrameInit(F, 2, 1);
  FrameSet(F, 0, 0, True);

  FillChar(I, SizeOf(I), 0);
  I.Width := 8;
  I.Height := 8;
  I.Bpp := 24;
  I.Stride := 26;  { 8 * 3 bytes + two padding bytes per row }
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  if not FbScale(I, F, Scale, OffX, OffY) then
    Fail('scale/centering: valid framebuffer was rejected');
  if (Scale <> 4) or (OffX <> 0) or (OffY <> 2) then
    Fail('scale/centering: expected scale=4, x=0, y=2');

  FillChar(Buf, SizeOf(Buf), $A5);
  if not RenderToBuffer(I, F, @Buf[0]) then
    Fail('scaled render: valid mode was rejected');

  for Y := 0 to I.Height - 1 do
  begin
    for X := 0 to I.Width - 1 do
    begin
      if (Y < 2) or (Y >= 6) then
      begin
        R := MarginR; G := MarginG; B := MarginB;
      end
      else if X < 4 then
      begin
        R := InkR; G := InkG; B := InkB;
      end
      else
      begin
        R := PaperR; G := PaperG; B := PaperB;
      end;
      Base := Y * I.Stride + X * 3;
      CheckByte('scaled pixel R at ' + IntToStr(X) + ',' + IntToStr(Y), Buf[Base + 2], R);
      CheckByte('scaled pixel G at ' + IntToStr(X) + ',' + IntToStr(Y), Buf[Base + 1], G);
      CheckByte('scaled pixel B at ' + IntToStr(X) + ',' + IntToStr(Y), Buf[Base], B);
    end;
    CheckByte('row padding byte 0 at row ' + IntToStr(Y),
      Buf[Y * I.Stride + 24], $A5);
    CheckByte('row padding byte 1 at row ' + IntToStr(Y),
      Buf[Y * I.Stride + 25], $A5);
  end;

  I.Width := 1;
  if FbScale(I, F, Scale, OffX, OffY) then
    Fail('undersized framebuffer must be rejected');
  if Scale <> 0 then
    Fail('undersized framebuffer must return scale=0');

  I.Width := 2;
  I.Height := 1;
  I.Stride := 7;
  I.Bpp := 8;
  if RenderToBuffer(I, F, @Buf[0]) then
    Fail('unsupported 8-bpp mode must be rejected');
end;

procedure CheckFbModeSupport;
begin
  if FbColorFidelityStatus <> 'NOT_VERIFIED' then
    Fail('fbdev truecolor colorimetric fidelity must remain explicitly unverified');
  if not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 0) then
    Fail('packed truecolor RGB without alpha must be supported');
  if FbModeSupported(1, 0, FbVisualTrueColor, 0) then
    Fail('planar framebuffer storage must be rejected');
  if FbModeSupported(2, 0, FbVisualTrueColor, 0) then
    Fail('interleaved-plane framebuffer storage must be rejected');
  if FbModeSupported(3, 0, FbVisualTrueColor, 0) then
    Fail('text framebuffer storage must be rejected');
  if FbModeSupported(5, 0, 6, 0) then
    Fail('FOURCC framebuffer storage must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, 0, 0) then
    Fail('MONO01 visual must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, 1, 0) then
    Fail('MONO10 visual must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, 3, 0) then
    Fail('pseudocolor visual must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, 4, 0) then
    Fail('directcolor visual must be rejected without CLUT programming');
  if FbModeSupported(FbTypePackedPixels, 0, 5, 0) then
    Fail('static pseudocolor visual must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, 6, 0) then
    Fail('FOURCC visual must be rejected');
  if FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 8) then
    Fail('alpha-bearing truecolor mode must be rejected');
  if FbModeSupported(FbTypePackedPixels, 1, FbVisualTrueColor, 0) then
    Fail('nonzero type_aux must be rejected for packed pixels');
end;

procedure CheckNearestLinearQuantization;
var
  I: TFbInfo;
  Pixel: QWord;
begin
  FillChar(I, SizeOf(I), 0);
  I.Bpp := 32;
  I.RedOff := 0; I.RedLen := 5;
  I.GreenOff := 8; I.GreenLen := 6;
  I.BlueOff := 16; I.BlueLen := 5;

  { These values are above the nearest-code threshold but below the next
    power-of-two truncation boundary: each channel must round up to code 1. }
  Pixel := PackRgb(I, 5, 3, 5);
  if Pixel <> $010101 then
    Fail('linear RGB quantization must round to the nearest component code');
end;

procedure CheckMalformedLayouts;
var
  F: TFrame;
  I: TFbInfo;
  Buf: array[0..15] of Byte;
  RequiredBytes: QWord;

  procedure MustRejectWithoutWrite(const Name: string);
  var
    X: LongInt;
  begin
    FillChar(Buf, SizeOf(Buf), $5A);
    if RenderToBuffer(I, F, @Buf[0]) then
      Fail(Name + ': malformed layout was accepted');
    for X := 0 to High(Buf) do
      CheckByte(Name + ': output changed at byte ' + IntToStr(X), Buf[X], $5A);
  end;

begin
  FrameInit(F, 2, 1);
  FrameSet(F, 0, 0, True);
  FillChar(I, SizeOf(I), 0);
  I.Width := 2;
  I.Height := 1;
  I.Bpp := 24;
  I.Stride := 6;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  if not FbBufferSize(I, RequiredBytes) then
    Fail('valid fbdev layout must produce a buffer size');
  if RequiredBytes <> 6 then
    Fail('2x1 BGR24 layout must require six bytes');
  if FbMemoryFits(I, 5, RequiredBytes) then
    Fail('fbdev memory shorter than required layout must be rejected');
  if not FbMemoryFits(I, 6, RequiredBytes) then
    Fail('fbdev memory exactly matching layout must be accepted');
  if RequiredBytes <> 6 then
    Fail('memory-fit validator must return the required byte count');

  if RenderToBuffer(I, F, nil) then
    Fail('nil output buffer must be rejected');

  I.Stride := 5;
  MustRejectWithoutWrite('short scanout stride');

  I.Stride := 6;
  I.RedLen := 9;
  MustRejectWithoutWrite('RGB field wider than eight bits');

  I.RedLen := 8;
  I.RedOff := 20;
  MustRejectWithoutWrite('RGB field outside pixel width');

  I.RedOff := 16;
  I.GreenOff := 12;
  MustRejectWithoutWrite('overlapping RGB fields');

  I.GreenOff := 8;
  I.Stride := High(LongInt);
  I.Height := 2;
  MustRejectWithoutWrite('scanout stride-height overflow');

  I.Height := 1;
  I.Stride := 0;
  MustRejectWithoutWrite('zero scanout stride');

  I.Stride := 6;
  I.Width := 0;
  MustRejectWithoutWrite('zero scanout width');

  I.Width := 2;
  F.Stride := 0;
  MustRejectWithoutWrite('zero frame stride');

  F.Stride := 1;
  SetLength(F.Bits, 0);
  MustRejectWithoutWrite('truncated frame storage');
end;


procedure CheckVirtualLayout;
var
  I: TFbInfo;
  VirtualBytes: QWord;
begin
  FillChar(I, SizeOf(I), 0);
  I.Width := 2;
  I.Height := 2;
  I.Bpp := 24;
  I.Stride := 6;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  if not FbVirtualBufferFits(I, 2, 2, 12, VirtualBytes) then
    Fail('virtual geometry exactly matching visible packed RGB mode must fit');
  if VirtualBytes <> 12 then
    Fail('exact virtual geometry must report twelve bytes');

  if FbVirtualBufferFits(I, 3, 2, 18, VirtualBytes) then
    Fail('virtual width that exceeds line_length must be rejected');
  if FbVirtualBufferFits(I, 1, 2, 12, VirtualBytes) then
    Fail('virtual width smaller than visible width must be rejected');
  if FbVirtualBufferFits(I, 2, 1, 12, VirtualBytes) then
    Fail('virtual height smaller than visible height must be rejected');

  if FbVirtualBufferFits(I, 2, 3, 17, VirtualBytes) then
    Fail('virtual rows exceeding smem_len must be rejected');
  if not FbVirtualBufferFits(I, 2, 3, 18, VirtualBytes) then
    Fail('virtual rows exactly fitting smem_len must be accepted');
  if VirtualBytes <> 18 then
    Fail('virtual geometry must return line_length times virtual height');

  if FbVirtualBufferFits(I, High(QWord), 2, High(QWord), VirtualBytes) then
    Fail('virtual width multiplication overflow must be rejected');
  if FbVirtualBufferFits(I, 2, High(QWord), High(QWord), VirtualBytes) then
    Fail('virtual height multiplication overflow must be rejected');
end;


procedure CheckMappedBufferBoundaries;
var
  I: TFbInfo;
  RequiredBytes: QWord;
begin
  FillChar(I, SizeOf(I), 0);
  I.Width := 2;
  I.Height := 2;
  I.Bpp := 24;
  I.Stride := 6;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  if not FbMappedBufferValid(I, 12, 12, RequiredBytes) then
    Fail('matching mmap and staging lengths must be accepted');
  if RequiredBytes <> 12 then
    Fail('mapped-buffer validator must return exact mode size');
  if FbMappedBufferValid(I, 12, 16, RequiredBytes) then
    Fail('grown staging array must not extend the mmap extent');
  if FbMappedBufferValid(I, 12, 8, RequiredBytes) then
    Fail('shortened staging array must not shrink the mmap extent');
  if FbMappedBufferValid(I, 8, 8, RequiredBytes) then
    Fail('mmap smaller than the mode must be rejected');
  if FbMappedBufferValid(I, 16, 16, RequiredBytes) then
    Fail('mmap larger than the exact active mode must be rejected');
end;



procedure CheckReadOnlyCaptureConversion;
var
  I: TFbInfo;
  F: TFrame;
  Pixels: array[0..15] of Byte;
begin
  FillChar(I, SizeOf(I), 0);
  I.Width := 2;
  I.Height := 2;
  I.Bpp := 24;
  I.Stride := 8;  { two padding bytes per source row }
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  FillChar(Pixels, SizeOf(Pixels), $A5);
  { Little-endian BGR24: top row black/white; bottom row dark/bright gray. }
  Pixels[0] := 0; Pixels[1] := 0; Pixels[2] := 0;
  Pixels[3] := 255; Pixels[4] := 255; Pixels[5] := 255;
  Pixels[8] := 64; Pixels[9] := 64; Pixels[10] := 64;
  Pixels[11] := 192; Pixels[12] := 192; Pixels[13] := 192;

  if not FbCaptureToFrame(I, @Pixels[0], SizeOf(Pixels), 2, 2, 128, F) then
    Fail('valid packed RGB source must convert into a 1-bit frame');
  if (F.Width <> 2) or (F.Height <> 2) or (F.Stride <> 1) then
    Fail('capture must preserve small source geometry');
  if not FrameGetPhys(F, 0, 0) then
    Fail('black RGB pixel must become a black 1-bit pixel');
  if FrameGetPhys(F, 1, 0) then
    Fail('white RGB pixel must become a white 1-bit pixel');
  if not FrameGetPhys(F, 0, 1) then
    Fail('gray below threshold must become a black 1-bit pixel');
  if FrameGetPhys(F, 1, 1) then
    Fail('gray above threshold must become a white 1-bit pixel');
  if (Pixels[6] <> $A5) or (Pixels[7] <> $A5) or
     (Pixels[14] <> $A5) or (Pixels[15] <> $A5) then
    Fail('capture must ignore row padding without modifying source bytes');

  if not FbCaptureToFrame(I, @Pixels[0], SizeOf(Pixels), 1, 1, 128, F) then
    Fail('bounded capture must downscale a source frame');
  if (F.Width <> 1) or (F.Height <> 1) then
    Fail('bounded capture must fit inside the requested 1x1 box');
  if FrameGetPhys(F, 0, 0) then
    Fail('center sampling of the bottom-right bright pixel must remain white');

  if FbCaptureToFrame(I, @Pixels[0], SizeOf(Pixels) - 1, 2, 2, 128, F) then
    Fail('truncated source memory must be rejected');
  if (F.Width <> 0) or (F.Height <> 0) then
    Fail('rejected source must leave an empty output frame');

  if FbCaptureToFrame(I, nil, SizeOf(Pixels), 2, 2, 128, F) then
    Fail('nil source pointer must be rejected');
  if FbCaptureToFrame(I, @Pixels[0], SizeOf(Pixels), 0, 2, 128, F) then
    Fail('zero maximum output width must be rejected');
  if FbCaptureToFrame(I, @Pixels[0], SizeOf(Pixels),
    FbCaptureLimitWidth + 1, 2, 128, F) then
    Fail('capture dimensions above the hard bound must be rejected');

  I.Width := 8192;
  I.Height := 8192;
  I.Bpp := 32;
  I.Stride := 8192 * 4;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;
  if FbCaptureToFrame(I, @Pixels[0], High(QWord), 2, 2, 128, F) then
    Fail('source buffers above the 64 MiB hard bound must be rejected');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  CheckPackedFormat('RGB565', 16, 2, 11, 5, 5, 6, 0, 5, $0000, $FFFF);
  CheckPackedFormat('BGR24', 24, 3, 16, 8, 8, 8, 0, 8, $00000000, $00FFFFFF);
  CheckPackedFormat('BGRX32', 32, 4, 16, 8, 8, 8, 0, 8, $00000000, $00FFFFFF);
  CheckScaledPaddedRender;
  CheckFbModeSupport;
  CheckNearestLinearQuantization;
  CheckMalformedLayouts;
  CheckVirtualLayout;
  CheckMappedBufferBoundaries;
  CheckReadOnlyCaptureConversion;
  WriteLn('PASS: framebuffer packing, stride, scaling, centering, read-only capture and refusal cases');
end.
