{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ BootInfo/GOP offsets are measured in juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88:
  docs/TARGET-BOOT-HANDOFF-ABI.md and docs/GOP-CONSOLE.md.
  Перша kernel-візуалізація: валідований GOP descriptor + прості панелі.
  Це не сцена Вишні; інтеграція vy_frame/vy_text і QEMU — наступна віха. }
unit wsm.kernel_entry;

{$mode objfpc}{$H+}{$J-}

interface

procedure WsmKernelEntry(BootInfo: Pointer); cdecl;
  public name 'wsm_kernel_entry';

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface;

function ReadByteAt(Base: Pointer; Offset: PtrUInt): Byte; inline;
begin
  Result := PByte(PtrUInt(Base) + Offset)^;
end;

function ReadUInt32LE(Base: Pointer; Offset: PtrUInt): LongWord; inline;
begin
  Result :=
    LongWord(ReadByteAt(Base, Offset)) or
    (LongWord(ReadByteAt(Base, Offset + 1)) shl 8) or
    (LongWord(ReadByteAt(Base, Offset + 2)) shl 16) or
    (LongWord(ReadByteAt(Base, Offset + 3)) shl 24);
end;

function ReadUInt64LE(Base: Pointer; Offset: PtrUInt): QWord; inline;
begin
  Result :=
    QWord(ReadByteAt(Base, Offset)) or
    (QWord(ReadByteAt(Base, Offset + 1)) shl 8) or
    (QWord(ReadByteAt(Base, Offset + 2)) shl 16) or
    (QWord(ReadByteAt(Base, Offset + 3)) shl 24) or
    (QWord(ReadByteAt(Base, Offset + 4)) shl 32) or
    (QWord(ReadByteAt(Base, Offset + 5)) shl 40) or
    (QWord(ReadByteAt(Base, Offset + 6)) shl 48) or
    (QWord(ReadByteAt(Base, Offset + 7)) shl 56);
end;

procedure WsmKernelEntry(BootInfo: Pointer); cdecl;
var
  PhysicalMemoryOffset: QWord;
  Diagnostic: QWord;
  BootStatus: TWsmBootInfoStatus;
  FramebufferTag: LongWord;
  FramebufferStart, ByteLength, Width, Height, BytesPerPixel, Stride: QWord;
  PixelFormat: LongWord;
  Surface: TWsmGopSurface;
  SurfaceStatus: Byte;
  Background, Panel, Accent, Edge: TWsmGopColor;
begin
  if BootInfo = nil then
    Exit;

  BootStatus := WsmBootInfoReadPhysicalMemoryOffset(
    BootInfo, PhysicalMemoryOffset, Diagnostic
  );
  if BootStatus <> WSM_BOOTINFO_STATUS_OK then
    Exit;

  { BootInfo.framebuffer is Optional<FrameBuffer> at 0x18. }
  FramebufferTag := ReadUInt32LE(BootInfo, $18);
  if FramebufferTag <> 0 then
    Exit;

  FramebufferStart := ReadUInt64LE(BootInfo, $20);
  ByteLength := ReadUInt64LE(BootInfo, $28);
  Width := ReadUInt64LE(BootInfo, $30);
  Height := ReadUInt64LE(BootInfo, $38);
  PixelFormat := ReadUInt32LE(BootInfo, $40);
  BytesPerPixel := ReadUInt64LE(BootInfo, $48);
  Stride := ReadUInt64LE(BootInfo, $50);

  if (PixelFormat > 1) or (BytesPerPixel > 255) then
    Exit;

  SurfaceStatus := WsmGopSurfaceInit(
    Surface,
    Pointer(PtrUInt(FramebufferStart)),
    ByteLength,
    Width,
    Height,
    Stride,
    Byte(BytesPerPixel),
    Byte(PixelFormat)
  );
  if SurfaceStatus <> WSM_GOP_STATUS_OK then
    Exit;

  Background.Red := $0A;
  Background.Green := $10;
  Background.Blue := $1B;
  Panel.Red := $17;
  Panel.Green := $26;
  Panel.Blue := $36;
  Accent.Red := $D9;
  Accent.Green := $35;
  Accent.Blue := $49;
  Edge.Red := $70;
  Edge.Green := $94;
  Edge.Blue := $A8;

  WsmGopSurfaceFillRect(
    Surface, 0, 0, LongInt(Width), LongInt(Height), Background
  );
  if (Width < 80) or (Height < 56) then
    Exit;

  WsmGopSurfaceFillRect(
    Surface, 16, 16, LongInt(Width) - 16, LongInt(Height) - 16, Panel
  );
  WsmGopSurfaceFillRect(
    Surface, 16, 16, LongInt(Width) - 16, 22, Accent
  );
  WsmGopSurfaceFillRect(
    Surface, 28, 38, LongInt(Width) - 28, 40, Edge
  );
  WsmGopSurfaceFillRect(
    Surface, 28, 50, LongInt(Width) - 28, 52, Edge
  );
end;

end.
