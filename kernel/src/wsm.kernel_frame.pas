{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K0: показує готовий еталонний кадр M4 через borrowed GOP surface.

  Джерело кадру:
    ui/expected/m4-showcase.pbm (P4, 960x540)
    ui/expected/m4-showcase.replay
    ui/src/vy_frame.pas + ui/src/vy_text.pas
  Цей target unit не тягне файлову систему, heap, Math або UI event loop:
  байтовий bitmap вбудовується frame-data.s через .incbin.
}
unit wsm.kernel_frame;

{$mode objfpc}{$H+}{$J-}

interface

uses
  wsm.bootinfo,
  wsm.gop_surface;

function WsmKernelDrawFrame(BootInfo: Pointer): LongInt; cdecl;

implementation

const
  GoldenWidth = 960;
  GoldenHeight = 540;
  GoldenStride = (GoldenWidth + 7) div 8;
  GoldenFrameBytes = GoldenStride * GoldenHeight;

function WsmKernelFrameBitsPtr: PByte; cdecl;
  external name 'wsm_kernel_frame_bits_ptr';

function WsmKernelDrawFrame(BootInfo: Pointer): LongInt; cdecl;
  public name 'wsm_kernel_draw_frame';
var
  FB: TWsmFramebufferInfo;
  S: TWsmGopSurface;
  Diagnostic: QWord;
  BootStatus: TWsmBootInfoStatus;
  GopStatus: Byte;
  Bitmap: PByte;
  RowAddress: PtrUInt;
  PixelAddress: PtrUInt;
  OriginX, OriginY: LongInt;
  X, Y, RunStart: LongInt;
  PixelsWritten: QWord;
  White, Black: TWsmGopColor;
begin
  Result := 1;
  BootStatus := WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic);
  if BootStatus <> WSM_BOOTINFO_STATUS_OK then
    Exit;

  GopStatus := WsmGopSurfaceInit(
    S,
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

  if (S.Width < GoldenWidth) or (S.Height < GoldenHeight) or
     (S.Width > 16384) or (S.Height > 16384) then
  begin
    Result := 3;
    Exit;
  end;

  Bitmap := WsmKernelFrameBitsPtr;
  if Bitmap = nil then
  begin
    Result := 4;
    Exit;
  end;

  { PBM P4 polarity: bit 1 = black, bit 0 = white.
    GOP outside the image is white, so the whole screenshot is deterministic. }
  White.Red := 255;
  White.Green := 255;
  White.Blue := 255;
  Black.Red := 0;
  Black.Green := 0;
  Black.Blue := 0;

  WsmGopSurfaceSetClipWhole(S);
  PixelsWritten := WsmGopSurfaceFillRect(S, 0, 0, LongInt(S.Width), LongInt(S.Height), White);
  if PixelsWritten <> (QWord(S.Width) * QWord(S.Height)) then
  begin
    Result := 6;
    Exit;
  end;

  OriginX := (LongInt(S.Width) - GoldenWidth) div 2;
  OriginY := (LongInt(S.Height) - GoldenHeight) div 2;

  { Coalesce adjacent set PBM bits into one GOP span. This preserves every
    pixel but avoids one PutPixel call per black bit in the 960x540 golden. }
  for Y := 0 to GoldenHeight - 1 do
  begin
    RowAddress := PtrUInt(Bitmap) + PtrUInt(Y) * GoldenStride;
    X := 0;
    while X < GoldenWidth do
    begin
      PixelAddress := RowAddress + PtrUInt(X shr 3);
      if (PByte(PixelAddress)^ and (Byte($80) shr (X and 7))) = 0 then
      begin
        Inc(X);
        Continue;
      end;

      RunStart := X;
      Inc(X);
      while X < GoldenWidth do
      begin
        PixelAddress := RowAddress + PtrUInt(X shr 3);
        if (PByte(PixelAddress)^ and (Byte($80) shr (X and 7))) = 0 then
          Break;
        Inc(X);
      end;

      PixelsWritten := WsmGopSurfaceFillSpan(
        S,
        OriginX + RunStart,
        OriginX + X,
        OriginY + Y,
        Black
      );
      if PixelsWritten <> QWord(X - RunStart) then
      begin
        Result := 5;
        Exit;
      end;
    end;
  end;

  Result := 0;
end;

end.
