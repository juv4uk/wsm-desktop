{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5 bounded PCI discovery for modern VirtIO block.

  Reference: juv4uk/wsm-os-lisp @ f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  src/runtime.s PCI scan/capability/BAR/range-validation path.
  Fresh FPC parser. Port I/O, BAR mapping, bus mastering and MMIO remain
  explicit platform-owned mechanisms. IsMapped must verify the whole interval.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_virtio_pci;

interface

const
  WSM_PCI_VIRTIO_VENDOR=$1AF4;
  WSM_PCI_VIRTIO_BLK_DEVICE=$1042;
  WSM_PCI_CAP_FIRST=$40;
  WSM_PCI_CAP_ID_VIRTIO=$09;
  WSM_PCI_CAP_COMMON_CFG=1;
  WSM_PCI_CAP_NOTIFY_CFG=2;
  WSM_PCI_CAP_DEVICE_CFG=4;
  WSM_PCI_COMMON_MIN=56;
  WSM_PCI_NOTIFY_MIN=20;
  WSM_PCI_DEVICE_CFG_MIN=8;

type
  TPCIBdf=record Bus,Device,Func:Byte; end;
  TVirtioPciError=(vpeNone,vpeMissingCallback,vpeConfigRead,vpeNoDevice,
    vpeNoCapabilityList,vpeBadCapabilityPointer,vpeCapabilityCycle,
    vpeCapabilityRead,vpeCapabilityTooShort,vpeDuplicateCapability,
    vpeMissingCommon,vpeMissingNotify,vpeMissingDevice,vpeDeviceConfigTooSmall,
    vpeBadBarIndex,vpeIoBar,vpeReservedBarType,vpeZeroBar,
    vpeAddressOverflow,vpeCommonTooSmall,vpeNotifyTooSmall,
    vpeBadNotifyMultiplier,vpeRangeNotMapped);
  TPCIPortRead32=function(Context:Pointer; const Bdf:TPCIBdf;
    Offset:Word; var Value:LongWord):Boolean; cdecl;
  TPCIIsMapped=function(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
  TPciMmioRegion=record Bar:Byte; Physical:QWord; Length:LongWord; end;
  TVirtioPciTransport=record
    Bdf:TPCIBdf;
    CommonCfg:TPciMmioRegion;
    NotifyCfg:TPciMmioRegion;
    DeviceCfg:TPciMmioRegion;
    NotifyMultiplier:LongWord;
  end;

function WsmVirtioPciDiscover(Context:Pointer; ReadConfig32:TPCIPortRead32;
  IsMapped:TPCIIsMapped; var Transport:TVirtioPciTransport;
  var Error:TVirtioPciError):Boolean;

implementation

function ReadCfg(Context:Pointer; Read32:TPCIPortRead32; const Bdf:TPCIBdf;
  Offset:Word; var Value:LongWord; var Error:TVirtioPciError):Boolean;
begin
  Value:=0;
  if (Offset>$FC) or ((Offset and 3)<>0) then
  begin Error:=vpeBadCapabilityPointer; Exit(False); end;
  if not Read32(Context,Bdf,Offset,Value) then
  begin Error:=vpeConfigRead; Exit(False); end;
  ReadCfg:=True;
end;

function FindDevice(Context:Pointer; Read32:TPCIPortRead32;
  var Bdf:TPCIBdf; var Error:TVirtioPciError):Boolean;
var B,D,F:LongInt; Raw:LongWord;
begin
  FindDevice:=False; Error:=vpeNone;
  for B:=0 to 1 do
    for D:=0 to 31 do
      for F:=0 to 7 do
      begin
        Bdf.Bus:=Byte(B); Bdf.Device:=Byte(D); Bdf.Func:=Byte(F);
        if not ReadCfg(Context,Read32,Bdf,0,Raw,Error) then Exit;
        if ((Raw and $FFFF)=WSM_PCI_VIRTIO_VENDOR) and
           (((Raw shr 16) and $FFFF)=WSM_PCI_VIRTIO_BLK_DEVICE) then
          Exit(True);
      end;
  Error:=vpeNoDevice;
end;

function BarPhysical(Context:Pointer; Read32:TPCIPortRead32; const Bdf:TPCIBdf;
  Bar:Byte; var Physical:QWord; var Error:TVirtioPciError):Boolean;
var Lo,Hi,Kind:LongWord; Offset:Word;
begin
  BarPhysical:=False; Physical:=0;
  if Bar>=6 then begin Error:=vpeBadBarIndex; Exit; end;
  Offset:=Word($10+Word(Bar)*4);
  if not ReadCfg(Context,Read32,Bdf,Offset,Lo,Error) then Exit;
  if (Lo and 1)<>0 then begin Error:=vpeIoBar; Exit; end;
  Kind:=(Lo shr 1) and 3;
  case Kind of
    0: Physical:=QWord(Lo and $FFFFFFF0);
    2: begin
      if Bar>=5 then begin Error:=vpeBadBarIndex; Exit; end;
      if not ReadCfg(Context,Read32,Bdf,Offset+4,Hi,Error) then Exit;
      Physical:=(QWord(Hi) shl 32) or QWord(Lo and $FFFFFFF0);
    end;
  else Error:=vpeReservedBarType; Exit;
  end;
  if Physical=0 then begin Error:=vpeZeroBar; Exit; end;
  Error:=vpeNone; BarPhysical:=True;
end;

function MakeRegion(Context:Pointer; Read32:TPCIPortRead32; IsMapped:TPCIIsMapped;
  const Bdf:TPCIBdf; Bar:Byte; OffsetInBar,Len,MinLen:LongWord;
  var Region:TPciMmioRegion; var Error:TVirtioPciError):Boolean;
var Base,EndDelta:QWord;
begin
  MakeRegion:=False; FillChar(Region,SizeOf(Region),0);
  if Len<MinLen then
  begin
    if MinLen=WSM_PCI_COMMON_MIN then Error:=vpeCommonTooSmall
    else if MinLen=WSM_PCI_NOTIFY_MIN then Error:=vpeNotifyTooSmall
    else Error:=vpeDeviceConfigTooSmall;
    Exit;
  end;
  if not BarPhysical(Context,Read32,Bdf,Bar,Base,Error) then Exit;
  if Base>High(QWord)-QWord(OffsetInBar) then
  begin Error:=vpeAddressOverflow; Exit; end;
  Region.Physical:=Base+QWord(OffsetInBar);
  Region.Length:=Len; Region.Bar:=Bar;
  EndDelta:=QWord(Len)-1;
  if Region.Physical>High(QWord)-EndDelta then
  begin Error:=vpeAddressOverflow; Exit; end;
  if not IsMapped(Context,Region.Physical,QWord(Len)) then
  begin Error:=vpeRangeNotMapped; Exit; end;
  Error:=vpeNone; MakeRegion:=True;
end;

function WsmVirtioPciDiscover(Context:Pointer; ReadConfig32:TPCIPortRead32;
  IsMapped:TPCIIsMapped; var Transport:TVirtioPciTransport;
  var Error:TVirtioPciError):Boolean;
var
  Bdf:TPCIBdf;
  Status,PtrDword,Hdr:LongWord;
  Ptr,NextPtr,CapLen,CfgType:Byte;
  Visited:array[0..63] of Byte;
  CommonFound,NotifyFound,DeviceFound:Boolean;
  CapCount:LongWord;
  BarDword,RegionOffset,RegionLength,Multiplier:LongWord;
begin
  WsmVirtioPciDiscover:=False; Error:=vpeNone;
  FillChar(Transport,SizeOf(Transport),0);
  FillChar(Visited,SizeOf(Visited),0);
  if not Assigned(ReadConfig32) or not Assigned(IsMapped) then
  begin Error:=vpeMissingCallback; Exit; end;
  if not FindDevice(Context,ReadConfig32,Bdf,Error) then Exit;
  Transport.Bdf:=Bdf;

  { PCI Status bit 4 (upper half of config dword 0x04) advertises capabilities. }
  if not ReadCfg(Context,ReadConfig32,Bdf,$04,Status,Error) then Exit;
  if (Status and $00100000)=0 then
  begin Error:=vpeNoCapabilityList; Exit; end;
  if not ReadCfg(Context,ReadConfig32,Bdf,$34,PtrDword,Error) then Exit;
  Ptr:=Byte(PtrDword and $FF);
  if (Ptr<WSM_PCI_CAP_FIRST) or (Ptr>=$100) or ((Ptr and 3)<>0) then
  begin Error:=vpeBadCapabilityPointer; Exit; end;

  CommonFound:=False; NotifyFound:=False; DeviceFound:=False; CapCount:=0;
  while Ptr<>0 do
  begin
    if (Ptr<WSM_PCI_CAP_FIRST) or (Ptr>=$100) or ((Ptr and 3)<>0) then
    begin Error:=vpeBadCapabilityPointer; Exit; end;
    if Visited[Ptr shr 2]<>0 then
    begin Error:=vpeCapabilityCycle; Exit; end;
    Visited[Ptr shr 2]:=1; Inc(CapCount);
    if CapCount>48 then begin Error:=vpeCapabilityCycle; Exit; end;

    if not ReadCfg(Context,ReadConfig32,Bdf,Ptr,Hdr,Error) then
    begin Error:=vpeCapabilityRead; Exit; end;
    NextPtr:=Byte((Hdr shr 8) and $FF);
    CapLen:=Byte((Hdr shr 16) and $FF);
    CfgType:=Byte(Hdr shr 24);

    if ((Hdr and $FF)=WSM_PCI_CAP_ID_VIRTIO) and
       ((CfgType=WSM_PCI_CAP_COMMON_CFG) or
        (CfgType=WSM_PCI_CAP_NOTIFY_CFG) or
        (CfgType=WSM_PCI_CAP_DEVICE_CFG)) then
    begin
      if (CapLen<16) or (Word(Ptr)+Word(CapLen)>256) then
      begin Error:=vpeCapabilityTooShort; Exit; end;
      if not ReadCfg(Context,ReadConfig32,Bdf,Ptr+4,BarDword,Error) then
      begin Error:=vpeCapabilityRead; Exit; end;
      if not ReadCfg(Context,ReadConfig32,Bdf,Ptr+8,RegionOffset,Error) then
      begin Error:=vpeCapabilityRead; Exit; end;
      if not ReadCfg(Context,ReadConfig32,Bdf,Ptr+12,RegionLength,Error) then
      begin Error:=vpeCapabilityRead; Exit; end;

      if CfgType=WSM_PCI_CAP_COMMON_CFG then
      begin
        if CommonFound then begin Error:=vpeDuplicateCapability; Exit; end;
        if not MakeRegion(Context,ReadConfig32,IsMapped,Bdf,
          Byte(BarDword and $FF),RegionOffset,RegionLength,
          WSM_PCI_COMMON_MIN,Transport.CommonCfg,Error) then Exit;
        CommonFound:=True;
      end
      else if CfgType=WSM_PCI_CAP_NOTIFY_CFG then
      begin
        if NotifyFound then begin Error:=vpeDuplicateCapability; Exit; end;
        if CapLen<WSM_PCI_NOTIFY_MIN then
        begin Error:=vpeCapabilityTooShort; Exit; end;
        if not ReadCfg(Context,ReadConfig32,Bdf,Ptr+16,Multiplier,Error) then
        begin Error:=vpeCapabilityRead; Exit; end;
        if (Multiplier<>0) and (((Multiplier and 1)<>0) or
          ((Multiplier and (Multiplier-1))<>0)) then
        begin Error:=vpeBadNotifyMultiplier; Exit; end;
        if not MakeRegion(Context,ReadConfig32,IsMapped,Bdf,
          Byte(BarDword and $FF),RegionOffset,RegionLength,2,
          Transport.NotifyCfg,Error) then Exit;
        Transport.NotifyMultiplier:=Multiplier;
        NotifyFound:=True;
      end;
      if CfgType=WSM_PCI_CAP_DEVICE_CFG then
      begin
        if DeviceFound then begin Error:=vpeDuplicateCapability; Exit; end;
        if not MakeRegion(Context,ReadConfig32,IsMapped,Bdf,
          Byte(BarDword and $FF),RegionOffset,RegionLength,
          WSM_PCI_DEVICE_CFG_MIN,Transport.DeviceCfg,Error) then Exit;
        DeviceFound:=True;
      end;
    end;
    Ptr:=NextPtr;
  end;

  if not CommonFound then begin Error:=vpeMissingCommon; Exit; end;
  if not NotifyFound then begin Error:=vpeMissingNotify; Exit; end;
  if not DeviceFound then begin Error:=vpeMissingDevice; Exit; end;
  Error:=vpeNone; WsmVirtioPciDiscover:=True;
end;

end.
