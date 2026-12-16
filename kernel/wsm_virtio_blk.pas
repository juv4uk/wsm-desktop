{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  WSM K5: bounded VirtIO 1.0 split-queue path with device-reported capacity.

  Reference/provenance: juv4uk/wsm-os-lisp @
  f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/runtime.s M2 #82,
  docs/M2-BLOCK-FALSIFIERS-EVIDENCE.md. Fresh FPC implementation, not copied.

  Platform callbacks own PCI/MMIO, feature/status registers, DMA mapping,
  notify BAR and CPU fence. ConfigureQueue must write the three supplied
  physical addresses and return only after queue_enable/DRIVER_OK readback.
  This unit does not claim PCI/MMIO or QEMU evidence.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_virtio_blk;
interface
uses wsm_block,wsm_dma;
const
  WSM_VIRTIO_PAGE_SIZE=4096;
  WSM_VIRTIO_QUEUE_SIZE=8;
  WSM_VIRTIO_DESC=0;
  WSM_VIRTIO_AVAIL=128;
  WSM_VIRTIO_USED=148;
  WSM_VIRTIO_HEADER=256;
  WSM_VIRTIO_DATA=512;
  WSM_VIRTIO_STATUS=1024;
  WSM_VIRTIO_IN=0;
  WSM_VIRTIO_OUT=1;
  WSM_VIRTIO_FLUSH=4;
type
  TVirtioBlkError=(vbeNone,vbeBadArgument,vbeMissingCallback,vbeDmaProof,
    vbeDmaPageSmall,vbeDmaZero,vbeDmaUnaligned,vbeDmaOverflow,vbeQueueSize,
    vbeNegotiation,vbeVersion1,vbeReadOnly,vbeNoFlush,vbeCapacityUnavailable,
    vbeBadCapacity,vbeSectorOutOfRange,vbeQueueConfig,vbeNotReady,vbeNotify,
    vbeTimeout,vbeUsedHead,vbeDeviceStatus);
  TVirtioNegotiate=function(Context:Pointer; out Version1,ReadOnly,
    FlushSupported:Boolean):Boolean;
  { Return a stable le64 virtio_blk_config.capacity snapshot in 512-byte
    sectors. The platform reader brackets both 32-bit halves with the common
    config_generation byte and retries if that byte changes. }
  TVirtioReadCapacity=function(Context:Pointer;
    out CapacitySectors:QWord):Boolean; cdecl;
  TVirtioConfigureQueue=function(Context:Pointer; QueueSize:Word;
    DescPhysical,AvailPhysical,UsedPhysical:QWord):Boolean;
  TVirtioNotify=function(Context:Pointer; QueueIndex:Word):Boolean;
  TVirtioFence=procedure(Context:Pointer);
  TVirtioBlkPlatform=record
    Context:Pointer;
    DmaProof:TDmaPageProof;
    QueueSize:Word;
    PollBudget:LongWord;
    Negotiate:TVirtioNegotiate;
    ReadCapacity:TVirtioReadCapacity;
    ConfigureQueue:TVirtioConfigureQueue;
    Notify:TVirtioNotify;
    Fence:TVirtioFence;
  end;
  TVirtioBlkDevice=record
    Platform:TVirtioBlkPlatform;
    Ready:Boolean;
    FlushSupported:Boolean;
    CapacitySectors:QWord;
    CompletedRequests:QWord;
    LastError:TVirtioBlkError;
  end;
  PVirtioBlkDevice=^TVirtioBlkDevice;

function WsmVirtioBlkInit(var Device:TVirtioBlkDevice;
  const Platform:TVirtioBlkPlatform; out Error:TVirtioBlkError):Boolean;
function WsmVirtioBlkReadSector(var Device:TVirtioBlkDevice;
  SectorIndex:QWord; var Buffer:TBlockBuffer;
  out Error:TVirtioBlkError):Boolean;
function WsmVirtioBlkWriteSector(var Device:TVirtioBlkDevice;
  SectorIndex:QWord; const Buffer:TBlockBuffer;
  out Error:TVirtioBlkError):Boolean;
function WsmVirtioBlkReadSector0(var Device:TVirtioBlkDevice;
  var Buffer:TBlockBuffer; out Error:TVirtioBlkError):Boolean;
function WsmVirtioBlkWriteSector0(var Device:TVirtioBlkDevice;
  const Buffer:TBlockBuffer; out Error:TVirtioBlkError):Boolean;
function WsmVirtioBlkFlush(var Device:TVirtioBlkDevice;
  out Error:TVirtioBlkError):Boolean;
procedure WsmVirtioBlkAsBlockDevice(var VirtioDevice:TVirtioBlkDevice;
  out BlockDevice:TBlockDevice);
implementation
const DESC_NEXT=1; DESC_WRITE=2; DEFAULT_POLL_BUDGET=1000000;
function B(P:PByte; O:LongWord):Byte; inline; begin Result:=(P+O)^; end;
procedure PB(P:PByte; O:LongWord; V:Byte); inline; begin (P+O)^:=V; end;
function R16(P:PByte; O:LongWord):Word; inline;
begin Result:=Word(B(P,O)) or (Word(B(P,O+1)) shl 8); end;
function R32(P:PByte; O:LongWord):LongWord; inline;
begin Result:=LongWord(B(P,O)) or (LongWord(B(P,O+1)) shl 8) or
  (LongWord(B(P,O+2)) shl 16) or (LongWord(B(P,O+3)) shl 24); end;
procedure W16(P:PByte; O:LongWord; V:Word); inline;
begin PB(P,O,Byte(V)); PB(P,O+1,Byte(V shr 8)); end;
procedure W32(P:PByte; O:LongWord; V:LongWord); inline;
begin W16(P,O,Word(V)); W16(P,O+2,Word(V shr 16)); end;
procedure W64(P:PByte; O:LongWord; V:QWord); inline;
begin W32(P,O,LongWord(V)); W32(P,O+4,LongWord(V shr 32)); end;
function AddPhys(Base:QWord; Off:LongWord; out V:QWord):Boolean;
begin V:=0; if Base>High(QWord)-QWord(Off) then Exit(False);
  V:=Base+QWord(Off); Result:=True; end;
procedure SetErr(var D:TVirtioBlkDevice; E:TVirtioBlkError;
  out EO:TVirtioBlkError);
begin D.LastError:=E; EO:=E; end;
procedure Desc(P:PByte; N:Word; A:QWord; L:LongWord; F,Next:Word);
var O:LongWord;
begin O:=LongWord(N)*16; W64(P,O,A); W32(P,O+8,L);
  W16(P,O+12,F); W16(P,O+14,Next); end;

function Submit(var D:TVirtioBlkDevice; Kind:LongWord; SectorIndex:QWord;
  var Buffer:TBlockBuffer; out Error:TVirtioBlkError):Boolean;
var P:PByte; A,H,S:QWord; OldUsed,OldAvail,WantUsed:Word;
  Ring:LongWord; Flags:Word; I:LongWord;
begin
  Result:=False; Error:=vbeNone;
  if not D.Ready then begin SetErr(D,vbeNotReady,Error); Exit; end;
  if (Kind<>WSM_VIRTIO_IN) and (Kind<>WSM_VIRTIO_OUT) and
     (Kind<>WSM_VIRTIO_FLUSH) then begin SetErr(D,vbeBadArgument,Error); Exit; end;
  if (Kind<>WSM_VIRTIO_FLUSH) and
     (SectorIndex>=D.CapacitySectors) then
  begin SetErr(D,vbeSectorOutOfRange,Error); Exit; end;
  P:=PByte(PtrUInt(D.Platform.DmaProof.VirtualBase));
  if not AddPhys(D.Platform.DmaProof.PhysicalBase,WSM_VIRTIO_HEADER,H) or
     not AddPhys(D.Platform.DmaProof.PhysicalBase,WSM_VIRTIO_DATA,A) or
     not AddPhys(D.Platform.DmaProof.PhysicalBase,WSM_VIRTIO_STATUS,S) then
  begin D.Ready:=False; SetErr(D,vbeDmaOverflow,Error); Exit; end;
  W32(P,WSM_VIRTIO_HEADER,Kind);
  W32(P,WSM_VIRTIO_HEADER+4,0);
  W64(P,WSM_VIRTIO_HEADER+8,SectorIndex);
  PB(P,WSM_VIRTIO_STATUS,$FF);
  Desc(P,0,H,16,DESC_NEXT,1);
  if Kind=WSM_VIRTIO_FLUSH then
  begin Desc(P,0,H,16,DESC_NEXT,2); Desc(P,1,0,0,0,0); end
  else
  begin
    Flags:=DESC_NEXT;
    if Kind=WSM_VIRTIO_IN then begin Flags:=Flags or DESC_WRITE;
      FillChar(Buffer,SizeOf(Buffer),0); end
    else Move(Buffer[0],(P+WSM_VIRTIO_DATA)^,SizeOf(Buffer));
    Desc(P,1,A,WSM_BLOCK_SIZE,Flags,2);
  end;
  Desc(P,2,S,1,DESC_WRITE,0);
  OldUsed:=R16(P,WSM_VIRTIO_USED+2);
  OldAvail:=R16(P,WSM_VIRTIO_AVAIL+2);
  Ring:=WSM_VIRTIO_AVAIL+4+
    LongWord(OldAvail mod WSM_VIRTIO_QUEUE_SIZE)*2;
  W16(P,Ring,0); WantUsed:=Word(OldUsed+1);
  D.Platform.Fence(D.Platform.Context);
  W16(P,WSM_VIRTIO_AVAIL+2,Word(OldAvail+1));
  D.Platform.Fence(D.Platform.Context);
  if not D.Platform.Notify(D.Platform.Context,0) then
  begin D.Ready:=False; SetErr(D,vbeNotify,Error); Exit; end;
  I:=0;
  while (I<D.Platform.PollBudget) and
    (R16(P,WSM_VIRTIO_USED+2)<>WantUsed) do Inc(I);
  if I>=D.Platform.PollBudget then
  begin D.Ready:=False; SetErr(D,vbeTimeout,Error); Exit; end;
  D.Platform.Fence(D.Platform.Context);
  Ring:=WSM_VIRTIO_USED+4+LongWord(OldUsed mod WSM_VIRTIO_QUEUE_SIZE)*8;
  if R32(P,Ring)<>0 then
  begin D.Ready:=False; SetErr(D,vbeUsedHead,Error); Exit; end;
  if B(P,WSM_VIRTIO_STATUS)<>0 then
  begin D.Ready:=False; SetErr(D,vbeDeviceStatus,Error); Exit; end;
  if Kind=WSM_VIRTIO_IN then
    Move((P+WSM_VIRTIO_DATA)^,Buffer[0],SizeOf(Buffer));
  Inc(D.CompletedRequests); D.LastError:=vbeNone; Result:=True;
end;

function WsmVirtioBlkInit(var Device:TVirtioBlkDevice;
  const Platform:TVirtioBlkPlatform; out Error:TVirtioBlkError):Boolean;
var V1,RO,Flush:Boolean; DP,AP,UP,CapacitySectors:QWord;
  DmaVirtual,DmaPhysical:QWord;
begin
  FillChar(Device,SizeOf(Device),0); Device.Platform:=Platform;
  Error:=vbeNone; Result:=False;
  if not Assigned(Platform.Negotiate) or
     not Assigned(Platform.ReadCapacity) or
     not Assigned(Platform.ConfigureQueue) or not Assigned(Platform.Notify) or
     not Assigned(Platform.Fence) then
  begin SetErr(Device,vbeMissingCallback,Error); Exit; end;
  if not Platform.DmaProof.Valid then
  begin SetErr(Device,vbeDmaProof,Error); Exit; end;
  if Platform.DmaProof.ByteLength<WSM_VIRTIO_PAGE_SIZE then
  begin SetErr(Device,vbeDmaPageSmall,Error); Exit; end;
  DmaVirtual:=Platform.DmaProof.VirtualBase;
  DmaPhysical:=Platform.DmaProof.PhysicalBase;
  if (DmaVirtual=0) or not WsmDmaIsCanonical48(DmaVirtual) or
     ((DmaVirtual and (WSM_VIRTIO_PAGE_SIZE-1))<>0) then
  begin SetErr(Device,vbeDmaProof,Error); Exit; end;
  if DmaPhysical=0 then
  begin SetErr(Device,vbeDmaZero,Error); Exit; end;
  if (DmaPhysical and (WSM_VIRTIO_PAGE_SIZE-1))<>0 then
  begin SetErr(Device,vbeDmaUnaligned,Error); Exit; end;
  if DmaPhysical>High(QWord)-(WSM_VIRTIO_PAGE_SIZE-1) then
  begin SetErr(Device,vbeDmaOverflow,Error); Exit; end;
  if Platform.QueueSize<>WSM_VIRTIO_QUEUE_SIZE then
  begin SetErr(Device,vbeQueueSize,Error); Exit; end;
  if not AddPhys(Platform.DmaProof.PhysicalBase,WSM_VIRTIO_DESC,DP) or
     not AddPhys(Platform.DmaProof.PhysicalBase,WSM_VIRTIO_AVAIL,AP) or
     not AddPhys(Platform.DmaProof.PhysicalBase,WSM_VIRTIO_USED,UP) then
  begin SetErr(Device,vbeDmaOverflow,Error); Exit; end;
  if not Platform.Negotiate(Platform.Context,V1,RO,Flush) then
  begin SetErr(Device,vbeNegotiation,Error); Exit; end;
  if not V1 then begin SetErr(Device,vbeVersion1,Error); Exit; end;
  if RO then begin SetErr(Device,vbeReadOnly,Error); Exit; end;
  if not Flush then begin SetErr(Device,vbeNoFlush,Error); Exit; end;
  CapacitySectors:=0;
  if not Platform.ReadCapacity(Platform.Context,CapacitySectors) then
  begin SetErr(Device,vbeCapacityUnavailable,Error); Exit; end;
  if CapacitySectors=0 then
  begin SetErr(Device,vbeBadCapacity,Error); Exit; end;
  { Initialize DMA page before publishing queue addresses to the device. }
  FillChar(PByte(PtrUInt(DmaVirtual))^,WSM_VIRTIO_PAGE_SIZE,0);
  Platform.Fence(Platform.Context);
  if not Platform.ConfigureQueue(Platform.Context,Platform.QueueSize,DP,AP,UP)
  then begin SetErr(Device,vbeQueueConfig,Error); Exit; end;
  Platform.Fence(Platform.Context);
  Device.CapacitySectors:=CapacitySectors;
  Device.Ready:=True; Device.FlushSupported:=True;
  if Device.Platform.PollBudget=0 then
    Device.Platform.PollBudget:=DEFAULT_POLL_BUDGET;
  Device.LastError:=vbeNone; Error:=vbeNone; Result:=True;
end;

function WsmVirtioBlkReadSector(var Device:TVirtioBlkDevice;
  SectorIndex:QWord; var Buffer:TBlockBuffer;
  out Error:TVirtioBlkError):Boolean;
begin
  Result:=Submit(Device,WSM_VIRTIO_IN,SectorIndex,Buffer,Error);
end;

function WsmVirtioBlkWriteSector(var Device:TVirtioBlkDevice;
  SectorIndex:QWord; const Buffer:TBlockBuffer;
  out Error:TVirtioBlkError):Boolean;
var CopyBuffer:TBlockBuffer;
begin
  Move(Buffer[0],CopyBuffer[0],SizeOf(CopyBuffer));
  Result:=Submit(Device,WSM_VIRTIO_OUT,SectorIndex,CopyBuffer,Error);
end;

function WsmVirtioBlkReadSector0(var Device:TVirtioBlkDevice;
  var Buffer:TBlockBuffer; out Error:TVirtioBlkError):Boolean;
begin
  Result:=WsmVirtioBlkReadSector(Device,0,Buffer,Error);
end;

function WsmVirtioBlkWriteSector0(var Device:TVirtioBlkDevice;
  const Buffer:TBlockBuffer; out Error:TVirtioBlkError):Boolean;
begin
  Result:=WsmVirtioBlkWriteSector(Device,0,Buffer,Error);
end;

function WsmVirtioBlkFlush(var Device:TVirtioBlkDevice;
  out Error:TVirtioBlkError):Boolean;
var Empty:TBlockBuffer;
begin
  FillChar(Empty,SizeOf(Empty),0);
  if not Device.FlushSupported then begin SetErr(Device,vbeNoFlush,Error); Exit(False); end;
  Result:=Submit(Device,WSM_VIRTIO_FLUSH,0,Empty,Error);
end;

function BlockRead(Context:Pointer; Index:QWord; var Buffer:TBlockBuffer):Boolean;
var E:TVirtioBlkError;
begin
  if Context=nil then Exit(False);
  Result:=WsmVirtioBlkReadSector(PVirtioBlkDevice(Context)^,Index,Buffer,E);
end;

function BlockWrite(Context:Pointer; Index:QWord; const Buffer:TBlockBuffer):Boolean;
var E:TVirtioBlkError;
begin
  if Context=nil then Exit(False);
  Result:=WsmVirtioBlkWriteSector(PVirtioBlkDevice(Context)^,Index,Buffer,E);
end;

function BlockFlush(Context:Pointer):Boolean;
var E:TVirtioBlkError;
begin
  if Context=nil then Exit(False);
  Result:=WsmVirtioBlkFlush(PVirtioBlkDevice(Context)^,E);
end;

procedure WsmVirtioBlkAsBlockDevice(var VirtioDevice:TVirtioBlkDevice;
  out BlockDevice:TBlockDevice);
begin
  FillChar(BlockDevice,SizeOf(BlockDevice),0);
  if VirtioDevice.Ready then
    BlockDevice.BlockCount:=VirtioDevice.CapacitySectors;
  BlockDevice.BlockSize:=WSM_BLOCK_SIZE;
  BlockDevice.Context:=@VirtioDevice; BlockDevice.ReadBlock:=@BlockRead;
  BlockDevice.WriteBlock:=@BlockWrite; BlockDevice.Flush:=@BlockFlush;
end;
end.
