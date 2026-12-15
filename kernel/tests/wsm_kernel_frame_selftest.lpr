{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_kernel_frame_selftest;
{$mode objfpc}{$H+}
uses SysUtils,wsm.bootinfo,wsm.kernel_frame;
const FW=320; FH=200; FS=FW; FB=FS*FH*4;
var Boot:array[0..127] of Byte; Buffer:array[0..FB-1] of Byte; Checks,Failures:LongInt;
procedure Check(const N:string; OK:Boolean);
begin Inc(Checks); if OK then WriteLn('PASS ',N) else begin WriteLn('FAIL ',N); Inc(Failures); end; end;
procedure Put32(O:LongInt; V:LongWord);
var I:LongInt;
begin for I:=0 to 3 do Boot[O+I]:=Byte(V shr (I*8)); end;
procedure Put64(O:LongInt; V:QWord);
var I:LongInt;
begin for I:=0 to 7 do Boot[O+I]:=Byte(V shr (I*8)); end;
procedure Setup;
begin
  FillChar(Boot,SizeOf(Boot),0); FillChar(Buffer,SizeOf(Buffer),0);
  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET,0);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BUFFER_OFFSET,QWord(PtrUInt(@Buffer[0])));
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET,FB);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_WIDTH_OFFSET,FW);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_HEIGHT_OFFSET,FH);
  Put32(WSM_BOOTINFO_FRAMEBUFFER_PIXEL_FORMAT_OFFSET,0);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET,4);
  Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET,FS);
end;
procedure TestDescriptor;
var F:TWsmFramebufferInfo; D:QWord; S:TWsmBootInfoStatus;
begin
  Setup; S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('valid descriptor',S=WSM_BOOTINFO_STATUS_OK);
  Check('virtual address',F.Buffer=@Buffer[0]);
  Check('dimensions and stride',(F.Width=FW) and (F.Height=FH) and (F.Stride=FS));
  Check('RGB32 fields',(F.BytesPerPixel=4) and (F.PixelFormat=0));
  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET,1);
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('optional none rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_NONE);
  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET,2);
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('invalid tag rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_INVALID_TAG);
  Setup; Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTES_PER_PIXEL_OFFSET,2);
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('unsupported format rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_FORMAT);
  Setup; Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET,FW-1);
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('short stride rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_BAD_GEOMETRY);
  Setup; Put64(WSM_BOOTINFO_FRAMEBUFFER_BYTE_LENGTH_OFFSET,32);
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('short buffer rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_SHORT_BUFFER);
  Setup; Put64(WSM_BOOTINFO_FRAMEBUFFER_STRIDE_OFFSET,High(QWord));
  S:=WsmBootInfoReadFramebuffer(@Boot[0],F,D);
  Check('overflow rejected',S=WSM_BOOTINFO_STATUS_FRAMEBUFFER_ADDRESS_OVERFLOW);
  S:=WsmBootInfoReadFramebuffer(nil,F,D);
  Check('nil BootInfo rejected',S=WSM_BOOTINFO_STATUS_MISSING);
end;
procedure TestRender;
var P,BG,Status:LongInt;
begin
  Setup; Status:=WsmKernelDrawFrame(@Boot[0]);
  Check('frame renderer success',Status=0);
  P:=((FH*56 div 100)*FS+(FW div 2-10))*4;
  Check('cherry pixel rendered',(Buffer[P]=228) and (Buffer[P+1]=42) and (Buffer[P+2]=71));
  BG:=(20*FS)*4;
  Check('background rendered',(Buffer[BG]=13) and (Buffer[BG+1]=23) and (Buffer[BG+2]=39));
  Put32(WSM_BOOTINFO_FRAMEBUFFER_TAG_OFFSET,1);
  Check('missing framebuffer fails closed',WsmKernelDrawFrame(@Boot[0])<>0);
end;
begin
  Checks:=0; Failures:=0; TestDescriptor; TestRender;
  WriteLn('K0 SELFTEST: ',Checks-Failures,'/',Checks,' passed');
  if Failures<>0 then Halt(1);
end.
