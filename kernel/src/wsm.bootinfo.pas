{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/wsm.bootinfo.pas; зміни: декодер виміряного GOP BootInfo. }
unit wsm.bootinfo;
{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}
interface
type
  TWsmBootInfoStatus = type Byte;
  TWsmFramebufferInfo = record
    Buffer: Pointer; { borrowed UEFI virtual address }
    ByteLength, Width, Height, Stride: QWord;
    BytesPerPixel, PixelFormat: Byte;
  end;
const
  WSM_BOOTINFO_STATUS_OK: TWsmBootInfoStatus = 0;
  WSM_BOOTINFO_STATUS_MISSING: TWsmBootInfoStatus = 1;
  WSM_BOOTINFO_STATUS_INVALID_TAG: TWsmBootInfoStatus = 2;
  WSM_BOOTINFO_STATUS_ZERO_OFFSET: TWsmBootInfoStatus = 3;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_NONE: TWsmBootInfoStatus = 4;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_INVALID_TAG: TWsmBootInfoStatus = 5;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_GEOMETRY: TWsmBootInfoStatus = 6;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_FORMAT: TWsmBootInfoStatus = 7;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_SHORT_BUFFER: TWsmBootInfoStatus = 8;
  WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW: TWsmBootInfoStatus = 9;
  WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET = $18;
  WSM_BOOTINFO_FRAMEBUFFER_BUFFER_OFFSET = $20;
  WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET = $28;
  WSM_BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET = $30;
  WSM_BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET = $38;
  WSM_BOOTINFO_FRAMEBUFFER_PIXEL_FORMAT_OFFSET = $40;
  WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET = $48;
  WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET = $50;
  WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET = $58;
  WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET = $60;
  WSM_BOOTINFO_RSDP_TAG_OFFSET = $70;
  WSM_BOOTINFO_RSDP_VALUE_OFFSET = $78;
  { Пробна збірка USB: завантажувач пише $55, коли людина натиснула U. }
  WSM_BOOTINFO_USB_CHOICE_OFFSET = $80;
  { Фізична адреса точки входу SMBIOS. }
  WSM_BOOTINFO_SMBIOS_TAG_OFFSET = $88;
  WSM_BOOTINFO_SMBIOS_VALUE_OFFSET = $90;
  WSM_BOOTINFO_OPTIONAL_SOME_TAG = 0;
  WSM_BOOTINFO_OPTIONAL_NONE_TAG = 1;
function WsmBootInfoReadPhysicalMemoryOffset(
  BootInfo: Pointer; var PhysicalMemoryOffset: QWord;
  var DiagnosticValue: QWord
): TWsmBootInfoStatus; cdecl;
function WsmBootInfoReadFramebuffer(
  BootInfo: Pointer; var Framebuffer: TWsmFramebufferInfo;
  var DiagnosticValue: QWord
): TWsmBootInfoStatus; cdecl;
{ Фізична адреса RSDP; False, якщо завантажувач її не дав. }
{ Чи вибрано при завантаженні, щоб ядро керувало USB на справжньому залізі. }
function WsmBootInfoUsbDriveChosen(BootInfo: Pointer): Boolean;
function WsmBootInfoReadRsdp(BootInfo: Pointer; var Rsdp: QWord): Boolean;
{ Фізична адреса точки входу SMBIOS; False, якщо прошивка її не дала. }
function WsmBootInfoReadSmbios(BootInfo: Pointer; var Entry: QWord): Boolean;
implementation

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


type TBytePtr = ^Byte;
function ReadByte(Base: TBytePtr; Offset: PtrUInt): Byte; inline;
begin ReadByte := (Base + Offset)^; end;
function ReadUInt32LE(Base: TBytePtr; Offset: PtrUInt): LongWord;
begin
  ReadUInt32LE := LongWord(ReadByte(Base,Offset)) or
    (LongWord(ReadByte(Base,Offset+1)) shl 8) or
    (LongWord(ReadByte(Base,Offset+2)) shl 16) or
    (LongWord(ReadByte(Base,Offset+3)) shl 24);
end;
function ReadUInt64LE(Base: TBytePtr; Offset: PtrUInt): QWord;
begin
  ReadUInt64LE := QWord(ReadByte(Base,Offset)) or
    (QWord(ReadByte(Base,Offset+1)) shl 8) or
    (QWord(ReadByte(Base,Offset+2)) shl 16) or
    (QWord(ReadByte(Base,Offset+3)) shl 24) or
    (QWord(ReadByte(Base,Offset+4)) shl 32) or
    (QWord(ReadByte(Base,Offset+5)) shl 40) or
    (QWord(ReadByte(Base,Offset+6)) shl 48) or
    (QWord(ReadByte(Base,Offset+7)) shl 56);
end;
function WsmBootInfoReadPhysicalMemoryOffset(
  BootInfo: Pointer; var PhysicalMemoryOffset: QWord;
  var DiagnosticValue: QWord
): TWsmBootInfoStatus; cdecl;
var Base:TBytePtr; Tag:Byte;
begin
  PhysicalMemoryOffset:=0; DiagnosticValue:=0;
  if BootInfo=nil then begin WsmBootInfoReadPhysicalMemoryOffset := WSM_BOOTINFO_STATUS_MISSING; Exit; end;
  Base:=TBytePtr(BootInfo);
  Tag:=ReadByte(Base,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET);
  if Tag=WSM_BOOTINFO_OPTIONAL_NONE_TAG then begin WsmBootInfoReadPhysicalMemoryOffset := WSM_BOOTINFO_STATUS_OK; Exit; end;
  if Tag<>WSM_BOOTINFO_OPTIONAL_SOME_TAG then
  begin DiagnosticValue:=QWord(Tag); WsmBootInfoReadPhysicalMemoryOffset := WSM_BOOTINFO_STATUS_INVALID_TAG; Exit; end;
  PhysicalMemoryOffset:=ReadUInt64LE(Base,WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET);
  if PhysicalMemoryOffset=0 then begin WsmBootInfoReadPhysicalMemoryOffset := WSM_BOOTINFO_STATUS_ZERO_OFFSET; Exit; end;
  WsmBootInfoReadPhysicalMemoryOffset:=WSM_BOOTINFO_STATUS_OK;
end;
function WsmBootInfoReadRsdp(BootInfo: Pointer; var Rsdp: QWord): Boolean;
begin
  Rsdp:=0;
  if BootInfo=nil then begin WsmBootInfoReadRsdp := False; Exit; end;
  if ReadByte(TBytePtr(BootInfo),WSM_BOOTINFO_RSDP_TAG_OFFSET)<>WSM_BOOTINFO_OPTIONAL_SOME_TAG then begin WsmBootInfoReadRsdp := False; Exit; end;
  Rsdp:=ReadUInt64LE(TBytePtr(BootInfo),WSM_BOOTINFO_RSDP_VALUE_OFFSET);
  WsmBootInfoReadRsdp:=Rsdp<>0;
end;
function WsmBootInfoReadSmbios(BootInfo: Pointer; var Entry: QWord): Boolean;
begin
  Entry:=0;
  if BootInfo=nil then begin WsmBootInfoReadSmbios := False; Exit; end;
  if ReadByte(TBytePtr(BootInfo),WSM_BOOTINFO_SMBIOS_TAG_OFFSET)<>WSM_BOOTINFO_OPTIONAL_SOME_TAG then begin WsmBootInfoReadSmbios := False; Exit; end;
  Entry:=ReadUInt64LE(TBytePtr(BootInfo),WSM_BOOTINFO_SMBIOS_VALUE_OFFSET);
  WsmBootInfoReadSmbios:=Entry<>0;
end;
function WsmBootInfoReadFramebuffer(
  BootInfo: Pointer; var Framebuffer: TWsmFramebufferInfo;
  var DiagnosticValue: QWord
): TWsmBootInfoStatus; cdecl;
var
  Base:TBytePtr; Tag,PixelFormatValue:LongWord;
  Bpp,RowBytes,RequiredBytes,BaseAddress:QWord;
begin
  WsmZeroBytes(@Framebuffer,SizeOf(Framebuffer));
  DiagnosticValue:=0;
  if BootInfo=nil then begin WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_MISSING; Exit; end;
  Base:=TBytePtr(BootInfo);
  Tag:=ReadUInt32LE(Base,WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET);
  if Tag=1 then begin WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_NONE; Exit; end;
  if Tag<>0 then begin DiagnosticValue:=Tag; WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_INVALID_TAG; Exit; end;
  BaseAddress:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_BUFFER_OFFSET);
  Framebuffer.ByteLength:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET);
  Framebuffer.Width:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET);
  Framebuffer.Height:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET);
  PixelFormatValue:=ReadUInt32LE(Base,WSM_BOOTINFO_FRAMEBUFFER_PIXEL_FORMAT_OFFSET);
  Bpp:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET);
  Framebuffer.Stride:=ReadUInt64LE(Base,WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET);
  if (BaseAddress=0) or (Framebuffer.Width=0) or (Framebuffer.Height=0) or
     (Framebuffer.Stride<Framebuffer.Width) or
     (Framebuffer.Width>QWord(High(LongInt))) or (Framebuffer.Height>QWord(High(LongInt))) then
  begin DiagnosticValue:=Framebuffer.Width; WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_GEOMETRY; Exit; end;
  if ((Bpp<>3) and (Bpp<>4)) or (PixelFormatValue>1) then
  begin DiagnosticValue:=Bpp; WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_FORMAT; Exit; end;
  if Framebuffer.Stride>High(QWord) div Bpp then begin WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW; Exit; end;
  RowBytes:=Framebuffer.Stride*Bpp;
  if Framebuffer.Height>High(QWord) div RowBytes then begin WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW; Exit; end;
  RequiredBytes:=RowBytes*Framebuffer.Height;
  if Framebuffer.ByteLength<RequiredBytes then
  begin DiagnosticValue:=Framebuffer.ByteLength; WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_SHORT_BUFFER; Exit; end;
  if (RequiredBytes>QWord(High(PtrUInt))) or
     (BaseAddress>QWord(High(PtrUInt))-RequiredBytes) then
    begin WsmBootInfoReadFramebuffer := WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW; Exit; end;
  Framebuffer.Buffer:=Pointer(PtrUInt(BaseAddress));
  Framebuffer.BytesPerPixel:=Byte(Bpp);
  Framebuffer.PixelFormat:=Byte(PixelFormatValue);
  WsmBootInfoReadFramebuffer:=WSM_BOOTINFO_STATUS_OK;
end;
function WsmBootInfoUsbDriveChosen(BootInfo: Pointer): Boolean;
begin
  WsmBootInfoUsbDriveChosen := (BootInfo <> nil) and (ReadByte(TBytePtr(BootInfo), WSM_BOOTINFO_USB_CHOICE_OFFSET) = $55);
end;

end.
