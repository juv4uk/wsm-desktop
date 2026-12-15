unit wsm.kernel;

{$mode objfpc}{$H+}{$J-}

{
  SPDX-License-Identifier: LicenseRef-VOLNOSTI

  K0 bring-up boundary:
  - assembly owns entry, stack, and the bootloader handoff;
  - this unit validates the measured BootInfo fields;
  - GOP is a borrowed framebuffer view; no UEFI calls and no allocation;
  - the red strip is only a surface-write marker, not the Cherry desktop.

  BootInfo layout source:
  juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  docs/GOP-CONSOLE.md and docs/TARGET-BOOT-HANDOFF-ABI.md.
}

interface

implementation

uses
  wsm.bootinfo,
  wsm.gop_surface;

const
  BOOTINFO_FRAMEBUFFER_TAG_OFFSET = $18;
  BOOTINFO_FRAMEBUFFER_BASE_OFFSET = $20;
  BOOTINFO_FRAMEBUFFER_LENGTH_OFFSET = $28;
  BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET = $30;
  BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET = $38;
  BOOTINFO_FRAMEBUFFER_FORMAT_OFFSET = $40;
  BOOTINFO_FRAMEBUFFER_BPP_OFFSET = $48;
  BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET = $50;

  BOOTINFO_OPTIONAL_SOME = 0;
  GOP_PIXEL_RGB = 0;
  GOP_PIXEL_BGR = 1;

var
  KernelSurface: TWsmGopSurface;

function ReadU32LE(Base: Pointer; Offset: PtrUInt): LongWord;
var
  P: PByte;
begin
  P := PByte(PtrUInt(Base) + Offset);
  Result :=
    LongWord(P[0]) or
    (LongWord(P[1]) shl 8) or
    (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function ReadU64LE(Base: Pointer; Offset: PtrUInt): QWord;
var
  P: PByte;
begin
  P := PByte(PtrUInt(Base) + Offset);
  Result :=
    QWord(P[0]) or
    (QWord(P[1]) shl 8) or
    (QWord(P[2]) shl 16) or
    (QWord(P[3]) shl 24) or
    (QWord(P[4]) shl 32) or
    (QWord(P[5]) shl 40) or
    (QWord(P[6]) shl 48) or
    (QWord(P[7]) shl 56);
end;

procedure WsmKernelMain(BootInfo: Pointer); cdecl;
  public name 'wsm_kernel_main';
var
  BootInfoStatus: TWsmBootInfoStatus;
  PhysicalMemoryOffset: QWord;
  DiagnosticValue: QWord;
  FramebufferTag: LongWord;
  BufferAddress: QWord;
  ByteLength: QWord;
  Width: QWord;
  Height: QWord;
  PixelFormatRaw: LongWord;
  BytesPerPixelRaw: QWord;
  Stride: QWord;
  InitStatus: Byte;
  Marker: TWsmGopColor;
begin
  if BootInfo = nil then
    Exit;

  { Validate the separately specified Optional<u64> physical-memory field.
    None is valid; malformed tags and Some(0) are refused by the decoder. }
  BootInfoStatus := WsmBootInfoReadPhysicalMemoryOffset(
    BootInfo,
    PhysicalMemoryOffset,
    DiagnosticValue
  );
  if BootInfoStatus <> WSM_BOOTINFO_STATUS_OK then
    Exit;

  { The BootInfo framebuffer field is Optional<FrameBuffer>; tag 0 = Some,
    tag 1 = None. Unknown tags are refused, never reinterpreted. }
  FramebufferTag := ReadU32LE(BootInfo, BOOTINFO_FRAMEBUFFER_TAG_OFFSET);
  if FramebufferTag <> BOOTINFO_OPTIONAL_SOME then
    Exit;

  BufferAddress := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_BASE_OFFSET);
  ByteLength := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_LENGTH_OFFSET);
  Width := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET);
  Height := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET);
  PixelFormatRaw := ReadU32LE(BootInfo, BOOTINFO_FRAMEBUFFER_FORMAT_OFFSET);
  BytesPerPixelRaw := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_BPP_OFFSET);
  Stride := ReadU64LE(BootInfo, BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET);

  if (BufferAddress = 0) or
     (BufferAddress > QWord(High(PtrUInt))) or
     ((PixelFormatRaw <> GOP_PIXEL_RGB) and
      (PixelFormatRaw <> GOP_PIXEL_BGR)) or
     ((BytesPerPixelRaw <> 3) and (BytesPerPixelRaw <> 4)) then
    Exit;

  InitStatus := WsmGopSurfaceInit(
    KernelSurface,
    Pointer(PtrUInt(BufferAddress)),
    ByteLength,
    Width,
    Height,
    Stride,
    Byte(BytesPerPixelRaw),
    Byte(PixelFormatRaw)
  );
  if InitStatus <> WSM_GOP_STATUS_OK then
    Exit;

  { Visible bring-up marker only. The actual Cherry frame is a later K0/K3
    integration gate and is deliberately not faked here. }
  Marker.Red := 220;
  Marker.Green := 32;
  Marker.Blue := 64;
  WsmGopSurfaceFillRect(KernelSurface, 0, 0, 32, 4, Marker);
end;

end.
