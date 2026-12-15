{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K0 host self-test: виміряний BootInfo ABI -> FPC GOP surface.
  Не є QEMU/firmware evidence; перевіряє descriptor adapter і fail-closed. }
program wsm_kernel_entry_selftest;

{$mode objfpc}{$H+}

uses
  wsm.kernel_entry;

const
  ScreenWidth = 96;
  ScreenHeight = 72;
  PixelBytes = 4;
  BufferBytes = ScreenWidth * ScreenHeight * PixelBytes;
  Sentinel = $CC;

type
  TBootInfo = array[0..$E7] of Byte;
  TFrameBuffer = array[0..BufferBytes - 1] of Byte;

var
  BootInfo: TBootInfo;
  FrameBuffer: TFrameBuffer;
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Put32(var Bytes: TBootInfo; Offset: LongInt; Value: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 3 do
    Bytes[Offset + I] := Byte(Value shr (I * 8));
end;

procedure Put64(var Bytes: TBootInfo; Offset: LongInt; Value: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    Bytes[Offset + I] := Byte(Value shr (I * 8));
end;

function PixelByte(X, Y: LongInt; Channel: LongInt): Byte;
var
  Offset: LongInt;
begin
  Offset := ((Y * ScreenWidth) + X) * PixelBytes + Channel;
  Result := FrameBuffer[Offset];
end;

procedure PrepareBootInfo(
  PhysicalTag: Byte;
  PhysicalOffset: QWord;
  FramebufferTag: LongWord;
  PixelFormat: LongWord;
  BytesPerPixel: QWord;
  ByteLength: QWord
);
begin
  FillChar(BootInfo, SizeOf(BootInfo), 0);
  Put32(BootInfo, $18, FramebufferTag);
  Put64(BootInfo, $20, QWord(PtrUInt(@FrameBuffer[0])));
  Put64(BootInfo, $28, ByteLength);
  Put64(BootInfo, $30, ScreenWidth);
  Put64(BootInfo, $38, ScreenHeight);
  Put32(BootInfo, $40, PixelFormat);
  Put64(BootInfo, $48, BytesPerPixel);
  Put64(BootInfo, $50, ScreenWidth);
  BootInfo[$58] := PhysicalTag;
  Put64(BootInfo, $60, PhysicalOffset);
end;

procedure ResetPixels;
begin
  FillChar(FrameBuffer, SizeOf(FrameBuffer), Sentinel);
end;

procedure CheckUntouched(const Name: string);
begin
  Check(Name, (FrameBuffer[0] = Sentinel) and
    (FrameBuffer[BufferBytes - 1] = Sentinel));
end;

begin
  WriteLn('== BootInfo -> GOP ==');

  ResetPixels;
  WsmKernelEntry(nil);
  CheckUntouched('nil BootInfo fails closed');

  ResetPixels;
  PrepareBootInfo(0, $100000, 0, 0, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  Check('RGB background red', PixelByte(0, 0, 0) = $0A);
  Check('RGB background green', PixelByte(0, 0, 1) = $10);
  Check('RGB background blue', PixelByte(0, 0, 2) = $1B);
  Check('32-bit reserved channel zero', PixelByte(0, 0, 3) = 0);
  Check('accent strip', (PixelByte(16, 16, 0) = $D9) and
    (PixelByte(16, 16, 1) = $35) and (PixelByte(16, 16, 2) = $49));
  Check('panel fill', (PixelByte(30, 30, 0) = $17) and
    (PixelByte(30, 30, 1) = $26) and (PixelByte(30, 30, 2) = $36));
  Check('separator', (PixelByte(30, 38, 0) = $70) and
    (PixelByte(30, 38, 1) = $94) and (PixelByte(30, 38, 2) = $A8));

  ResetPixels;
  PrepareBootInfo(1, 0, 0, 1, 3, ScreenWidth * ScreenHeight * 3);
  WsmKernelEntry(@BootInfo[0]);
  Check('BGR 24-bit background', (FrameBuffer[0] = $1B) and
    (FrameBuffer[1] = $10) and (FrameBuffer[2] = $0A));
  Check('BGR 24-bit accent', (FrameBuffer[((16 * ScreenWidth) + 16) * 3] = $49) and
    (FrameBuffer[((16 * ScreenWidth) + 16) * 3 + 1] = $35) and
    (FrameBuffer[((16 * ScreenWidth) + 16) * 3 + 2] = $D9));

  ResetPixels;
  PrepareBootInfo(2, $100000, 0, 0, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('unknown physical Optional tag fails closed');

  ResetPixels;
  PrepareBootInfo(0, 0, 0, 0, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('Some(0) physical offset fails closed');

  ResetPixels;
  PrepareBootInfo(1, 0, 1, 0, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('missing framebuffer fails closed');

  ResetPixels;
  PrepareBootInfo(1, 0, 2, 0, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('unknown framebuffer Optional tag fails closed');

  ResetPixels;
  PrepareBootInfo(1, 0, 0, 2, 4, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('unknown pixel format fails closed');

  ResetPixels;
  PrepareBootInfo(1, 0, 0, 0, 4, 16);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('short framebuffer fails closed');

  ResetPixels;
  PrepareBootInfo(1, 0, 0, 0, 2, BufferBytes);
  WsmKernelEntry(@BootInfo[0]);
  CheckUntouched('unsupported bytes per pixel fails closed');

  WriteLn('CHECKS=', Checks, ' FAILURES=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_KERNEL_ENTRY_SELFTEST=PASS');
end.
