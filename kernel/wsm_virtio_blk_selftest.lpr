{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 VirtIO split-queue self-test: fake transport, bounded failures, WSMB bridge. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_virtio_blk_selftest;
uses wsm_block,wsm_dma,wsm_virtio_blk;
const BUDGET=8;
type
 TFake=record
  Page:PByte;
  V1,RO,Flush,NegotiationFails,QueueFails,NotifyFails,Complete,WrongHead,BadStatus:Boolean;
  CapacityReadFails:Boolean;
  NotifyCount,FenceCount,QueueCount,FlushCount,Writes:LongInt;
  LastRequest:LongWord; QSize:Word; DescPhys,AvailPhys,UsedPhys:QWord;
  CapacitySectors,LastSectorIndex:QWord;
  Sectors:array[0..3] of TBlockBuffer;
 end;
 PFake=^TFake;
 TDmaEntries=array[0..511] of QWord;
 TFakeDmaTables=record Pml4,Pdpt,Pd,Pt:TDmaEntries; end;
 PFakeDmaTables=^TFakeDmaTables;
var Storage:array[0..8191] of Byte; Page:PByte; Fake:TFake;
 DmaTables:TFakeDmaTables; DmaError:TDmaError;
 Platform:TVirtioBlkPlatform; Device:TVirtioBlkDevice; BlockDevice:TBlockDevice;
 Checks,Failures:LongInt;

procedure Check(const N:string; Ok:Boolean);
begin Inc(Checks); if Ok then WriteLn('PASS ',N)
 else begin Inc(Failures); WriteLn('FAIL ',N); end; end;
function ByteAt(P:PByte;O:LongWord):Byte; begin Result:=(P+O)^; end;
procedure PutByte(P:PByte;O:LongWord;V:Byte); begin (P+O)^:=V; end;
function Get16(P:PByte;O:LongWord):Word;
begin Result:=Word(ByteAt(P,O)) or (Word(ByteAt(P,O+1)) shl 8); end;
function Get32(P:PByte;O:LongWord):LongWord;
begin Result:=LongWord(ByteAt(P,O)) or (LongWord(ByteAt(P,O+1)) shl 8) or
 (LongWord(ByteAt(P,O+2)) shl 16) or (LongWord(ByteAt(P,O+3)) shl 24); end;
function Get64(P:PByte;O:LongWord):QWord;
begin Result:=QWord(Get32(P,O)) or (QWord(Get32(P,O+4)) shl 32); end;
procedure Put16(P:PByte;O:LongWord;V:Word);
begin PutByte(P,O,Byte(V)); PutByte(P,O+1,Byte(V shr 8)); end;
procedure Put32(P:PByte;O:LongWord;V:LongWord);
begin Put16(P,O,Word(V)); Put16(P,O+2,Word(V shr 16)); end;

function Negotiate(C:Pointer;out V1,RO,Flush:Boolean):Boolean;
var F:PFake;
begin F:=PFake(C); Result:=False; if F=nil then Exit;
 if F^.NegotiationFails then Exit;
 V1:=F^.V1; RO:=F^.RO; Flush:=F^.Flush; Result:=True; end;
function ReadCapacity(C:Pointer;out CapacitySectors:QWord):Boolean; cdecl;
var F:PFake;
begin
 CapacitySectors:=0; F:=PFake(C); Result:=False; if F=nil then Exit;
 if F^.CapacityReadFails then Exit;
 CapacitySectors:=F^.CapacitySectors; Result:=True;
end;
function Configure(C:Pointer;Q:Word;D,A,U:QWord):Boolean;
var F:PFake;
begin F:=PFake(C); Result:=False; if F=nil then Exit;
 Inc(F^.QueueCount); F^.QSize:=Q; F^.DescPhys:=D; F^.AvailPhys:=A; F^.UsedPhys:=U;
 Result:=not F^.QueueFails; end;
procedure Fence(C:Pointer);
var F:PFake;
begin F:=PFake(C); if F<>nil then Inc(F^.FenceCount); end;
function Notify(C:Pointer;Q:Word):Boolean;
var F:PFake; Kind:LongWord; I,Ring:LongWord; Used:Word;
begin
 F:=PFake(C); Result:=False; if F=nil then Exit;
 Inc(F^.NotifyCount); if F^.NotifyFails or (Q<>0) then Exit;
 Kind:=Get32(F^.Page,WSM_VIRTIO_HEADER); F^.LastRequest:=Kind;
 if (Kind=WSM_VIRTIO_IN) or (Kind=WSM_VIRTIO_OUT) then
   F^.LastSectorIndex:=Get64(F^.Page,WSM_VIRTIO_HEADER+8);
 if not F^.Complete then Exit(True);
 case Kind of
  WSM_VIRTIO_IN:
    if (F^.LastSectorIndex>=F^.CapacitySectors) or
       (F^.LastSectorIndex>QWord(High(F^.Sectors))) then
      PutByte(F^.Page,WSM_VIRTIO_STATUS,1)
    else begin
      for I:=0 to WSM_BLOCK_SIZE-1 do
        PutByte(F^.Page,WSM_VIRTIO_DATA+I,
          F^.Sectors[LongInt(F^.LastSectorIndex)][I]);
      PutByte(F^.Page,WSM_VIRTIO_STATUS,0);
    end;
  WSM_VIRTIO_OUT:
    if (F^.LastSectorIndex>=F^.CapacitySectors) or
       (F^.LastSectorIndex>QWord(High(F^.Sectors))) then
      PutByte(F^.Page,WSM_VIRTIO_STATUS,1)
    else begin
      for I:=0 to WSM_BLOCK_SIZE-1 do
        F^.Sectors[LongInt(F^.LastSectorIndex)][I]:=
          ByteAt(F^.Page,WSM_VIRTIO_DATA+I);
      PutByte(F^.Page,WSM_VIRTIO_STATUS,0); Inc(F^.Writes);
    end;
  WSM_VIRTIO_FLUSH: begin PutByte(F^.Page,WSM_VIRTIO_STATUS,0);
    Inc(F^.FlushCount); end;
 else PutByte(F^.Page,WSM_VIRTIO_STATUS,1);
 end;
 if F^.BadStatus then PutByte(F^.Page,WSM_VIRTIO_STATUS,1);
 Used:=Get16(F^.Page,WSM_VIRTIO_USED+2);
 Ring:=WSM_VIRTIO_USED+4+LongWord(Used mod WSM_VIRTIO_QUEUE_SIZE)*8;
 if F^.WrongHead then Put32(F^.Page,Ring,7) else Put32(F^.Page,Ring,0);
 Put32(F^.Page,Ring+4,WSM_BLOCK_SIZE+1);
 Put16(F^.Page,WSM_VIRTIO_USED+2,Word(Used+1));
 Result:=True;
end;

function ReadDmaTable(Context:Pointer; PhysicalAddress:QWord;
  out Value:QWord):Boolean; cdecl;
var T:PFakeDmaTables; Index:LongWord;
begin
 Value:=0; Result:=False;
 if Context=nil then Exit;
 T:=PFakeDmaTables(Context);
 if (PhysicalAddress>=$1000) and (PhysicalAddress<$2000) then
 begin Index:=LongWord((PhysicalAddress-$1000) div 8); Value:=T^.Pml4[Index]; end
 else if (PhysicalAddress>=$2000) and (PhysicalAddress<$3000) then
 begin Index:=LongWord((PhysicalAddress-$2000) div 8); Value:=T^.Pdpt[Index]; end
 else if (PhysicalAddress>=$3000) and (PhysicalAddress<$4000) then
 begin Index:=LongWord((PhysicalAddress-$3000) div 8); Value:=T^.Pd[Index]; end
 else if (PhysicalAddress>=$4000) and (PhysicalAddress<$5000) then
 begin Index:=LongWord((PhysicalAddress-$4000) div 8); Value:=T^.Pt[Index]; end
 else Exit;
 Result:=True;
end;

procedure BuildDmaProof;
var VA:QWord; I4,I3,I2,I1:LongWord;
begin
 FillChar(DmaTables,SizeOf(DmaTables),0);
 VA:=QWord(PtrUInt(Page));
 I4:=LongWord((VA shr 39) and $1FF);
 I3:=LongWord((VA shr 30) and $1FF);
 I2:=LongWord((VA shr 21) and $1FF);
 I1:=LongWord((VA shr 12) and $1FF);
 DmaTables.Pml4[I4]:=$2000 or 3;
 DmaTables.Pdpt[I3]:=$3000 or 3;
 DmaTables.Pd[I2]:=$4000 or 3;
 DmaTables.Pt[I1]:=$100000 or 3;
 if not WsmDmaProveSinglePage(VA,$1000,@DmaTables,@ReadDmaTable,
   Platform.DmaProof,DmaError) then
 begin
  WriteLn('FAIL unable to create synthetic DMA proof, error=',Ord(DmaError));
  Halt(2);
 end;
end;

procedure ResetFake;
var A:PtrUInt;
begin
 FillChar(Storage,SizeOf(Storage),0);
 A:=(PtrUInt(@Storage[0])+$FFF) and not PtrUInt($FFF); Page:=PByte(A);
 FillChar(Fake,SizeOf(Fake),0); Fake.Page:=Page;
 Fake.V1:=True; Fake.Flush:=True; Fake.Complete:=True;
 Fake.CapacitySectors:=High(Fake.Sectors)+1;
 FillChar(Platform,SizeOf(Platform),0);
 Platform.Context:=@Fake; Platform.QueueSize:=WSM_VIRTIO_QUEUE_SIZE;
 FillChar(Platform.DmaProof,SizeOf(Platform.DmaProof),0);
 Platform.PollBudget:=BUDGET; Platform.Negotiate:=@Negotiate;
 Platform.ReadCapacity:=@ReadCapacity;
 Platform.ConfigureQueue:=@Configure; Platform.Notify:=@Notify; Platform.Fence:=@Fence;
 BuildDmaProof;
 FillChar(Device,SizeOf(Device),0); FillChar(BlockDevice,SizeOf(BlockDevice),0);
end;
function Attach:Boolean;
var E:TVirtioBlkError;
begin Result:=WsmVirtioBlkInit(Device,Platform,E);
 Check('attach error result is consistent',(Result and (E=vbeNone)) or
  ((not Result) and (E<>vbeNone))); end;
function EqualBlock(const A,B:TBlockBuffer):Boolean;
var I:LongInt;
begin for I:=0 to WSM_BLOCK_SIZE-1 do if A[I]<>B[I] then Exit(False);
 Result:=True; end;
function EqualPayload(const A,B:TBlockPayload):Boolean;
var I:LongInt;
begin for I:=0 to High(A) do if A[I]<>B[I] then Exit(False);
 Result:=True; end;

procedure TestAttachAndRead;
var Buf:TBlockBuffer; E:TVirtioBlkError; I:LongInt;
begin
 ResetFake; Check('VirtIO queue attaches',Attach and Device.Ready);
 Check('queue size and configuration count',
  (Fake.QSize=8) and (Fake.QueueCount=1));
 Check('split-ring DMA addresses match geometry',
  (Fake.DescPhys=Platform.DmaProof.PhysicalBase) and
  (Fake.AvailPhys=Platform.DmaProof.PhysicalBase+128) and
  (Fake.UsedPhys=Platform.DmaProof.PhysicalBase+148));
 Check('DMA ring starts clear',
  (Get16(Page,WSM_VIRTIO_AVAIL+2)=0) and (Get16(Page,WSM_VIRTIO_USED+2)=0));
 for I:=0 to WSM_BLOCK_SIZE-1 do Fake.Sectors[0][I]:=Byte((I xor $A5) and $FF);
 Check('IN request completes',WsmVirtioBlkReadSector0(Device,Buf,E) and (E=vbeNone));
 Check('IN returns exact 512 bytes',EqualBlock(Buf,Fake.Sectors[0]));
 Check('IN descriptor chain has header/data/status',
  (Get64(Page,0)=Platform.DmaProof.PhysicalBase+WSM_VIRTIO_HEADER) and
  (Get32(Page,8)=16) and (Get16(Page,12)=1) and (Get16(Page,14)=1) and
  (Get64(Page,16)=Platform.DmaProof.PhysicalBase+WSM_VIRTIO_DATA) and
  (Get32(Page,24)=512) and (Get16(Page,28)=3) and (Get16(Page,30)=2) and
  (Get64(Page,32)=Platform.DmaProof.PhysicalBase+WSM_VIRTIO_STATUS) and
  (Get32(Page,40)=1) and (Get16(Page,44)=2));
 Check('request header identifies sector zero',
  (Get32(Page,WSM_VIRTIO_HEADER)=WSM_VIRTIO_IN) and
  (Get64(Page,WSM_VIRTIO_HEADER+8)=0));
 Check('avail ring publishes head zero and index one',
  (Get16(Page,WSM_VIRTIO_AVAIL+4)=0) and (Get16(Page,WSM_VIRTIO_AVAIL+2)=1));
 Check('completed request counter increments',Device.CompletedRequests=1);
end;

procedure TestWriteFlushAndBlockBridge;
var Buf:TBlockBuffer; Payload,Back:TBlockPayload; N:LongWord;
 E:TVirtioBlkError; BE:TBlockError; I:LongInt;
begin
 ResetFake; Attach;
 for I:=0 to WSM_BLOCK_SIZE-1 do Buf[I]:=Byte((I*17+3) and $FF);
 Check('OUT request completes',WsmVirtioBlkWriteSector0(Device,Buf,E) and (E=vbeNone));
 Check('OUT stores exact sector',EqualBlock(Buf,Fake.Sectors[0]) and (Fake.Writes=1));
 Check('OUT descriptor is device-readable',Get16(Page,28)=1);
 Check('FLUSH request completes',WsmVirtioBlkFlush(Device,E) and (E=vbeNone));
 Check('FLUSH omits data descriptor',
  (Fake.LastRequest=WSM_VIRTIO_FLUSH) and (Fake.FlushCount=1) and
  (Get16(Page,14)=2) and (Get32(Page,24)=0));
 WsmVirtioBlkAsBlockDevice(Device,BlockDevice);
 Check('TBlockDevice exposes device-reported sector capacity',
  (BlockDevice.BlockCount=4) and (BlockDevice.BlockSize=512));
 for I:=0 to High(Payload) do Payload[I]:=Byte((I*29+11) and $FF);
 Check('WSMB write passes through VirtIO and FLUSH',
  WsmBlockWrite(BlockDevice,0,Payload,WSM_BLOCK_PAYLOAD_SIZE,BE) and (BE=beNone));
 Check('WSMB read passes through same sector',
  WsmBlockRead(BlockDevice,0,Back,N,BE) and
  (BE=beNone) and (N=WSM_BLOCK_PAYLOAD_SIZE));
 Check('WSMB read-back is byte-identical',EqualPayload(Payload,Back));
 Check('WSMB can address a block beyond sector zero',
  WsmBlockWrite(BlockDevice,2,Payload,WSM_BLOCK_PAYLOAD_SIZE,BE) and
  (BE=beNone) and (Fake.LastSectorIndex=2));
 Check('WSMB reads the same nonzero block',
  WsmBlockRead(BlockDevice,2,Back,N,BE) and (BE=beNone) and
  (N=WSM_BLOCK_PAYLOAD_SIZE) and EqualPayload(Payload,Back));
 I:=Fake.NotifyCount;
 Check('sector at capacity is refused before notify',
  not WsmBlockRead(BlockDevice,4,Back,N,BE) and
  (BE=beOutOfRange) and (Fake.NotifyCount=I));
end;

procedure TestInitFailures;
var E:TVirtioBlkError;
begin
 ResetFake; Fake.V1:=False;
 Check('VERSION_1 is required',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeVersion1));
 ResetFake; Fake.RO:=True;
 Check('read-only device is refused',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeReadOnly));
 ResetFake; Fake.Flush:=False;
 Check('FLUSH feature is required for persistence',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeNoFlush));
 ResetFake; Fake.NegotiationFails:=True;
 Check('negotiation failure is propagated',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeNegotiation));
 ResetFake; Fake.QueueFails:=True;
 Check('queue readback failure is propagated',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeQueueConfig));
 ResetFake; FillChar(Platform.DmaProof,SizeOf(Platform.DmaProof),0);
 Check('unproved caller DMA address is rejected',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeDmaProof));
 ResetFake;
 Check('page-walk proof binds the actual aligned virtual arena',
  Platform.DmaProof.Valid and
  (Platform.DmaProof.VirtualBase=QWord(PtrUInt(Page))) and
  (Platform.DmaProof.PhysicalBase=$100000) and
  (Platform.DmaProof.ByteLength=WSM_VIRTIO_PAGE_SIZE));
 ResetFake; Platform.QueueSize:=4;
 Check('unsupported queue size rejected',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeQueueSize));
 ResetFake; Platform.Notify:=nil;
 Check('missing notify callback rejected',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeMissingCallback));
 ResetFake; Platform.Fence:=nil;
 Check('missing fence callback rejected',
  not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeMissingCallback));
end;

procedure TestCompletionFailuresPoisonQueue;
var Buf:TBlockBuffer; E:TVirtioBlkError; N:LongInt;
begin
 ResetFake; Attach; Fake.NotifyFails:=True;
 Check('notify failure propagates',
  not WsmVirtioBlkReadSector0(Device,Buf,E) and (E=vbeNotify));
 Check('notify failure poisons queue',not Device.Ready);
 N:=Fake.NotifyCount;
 Check('poisoned queue refuses another request',
  not WsmVirtioBlkReadSector0(Device,Buf,E) and
  (E=vbeNotReady) and (Fake.NotifyCount=N));

 ResetFake; Attach; Fake.Complete:=False;
 Check('used-ring wait is bounded',
  not WsmVirtioBlkReadSector0(Device,Buf,E) and (E=vbeTimeout));
 Check('timeout poisons queue',not Device.Ready);

 ResetFake; Attach; Fake.WrongHead:=True;
 Check('unexpected used descriptor is refused',
  not WsmVirtioBlkReadSector0(Device,Buf,E) and (E=vbeUsedHead));
 Check('wrong head poisons queue',not Device.Ready);

 ResetFake; Attach; Fake.BadStatus:=True;
 Check('nonzero device status is refused',
  not WsmVirtioBlkReadSector0(Device,Buf,E) and (E=vbeDeviceStatus));
 Check('bad status poisons queue',not Device.Ready);
end;


procedure TestCapacityAndSectorIndex;
var Buf:TBlockBuffer; E:TVirtioBlkError; I:LongInt; N:LongInt;
begin
 ResetFake; Check('multi-sector VirtIO device attaches',Attach and Device.Ready);
 Check('device capacity snapshot is retained',Device.CapacitySectors=4);
 for I:=0 to WSM_BLOCK_SIZE-1 do
   Fake.Sectors[1][I]:=Byte((I*7+19) and $FF);
 Check('IN reads a nonzero sector',
   WsmVirtioBlkReadSector(Device,1,Buf,E) and (E=vbeNone));
 Check('IN request uses exact sector index and data',
   (Fake.LastSectorIndex=1) and EqualBlock(Buf,Fake.Sectors[1]));
 for I:=0 to WSM_BLOCK_SIZE-1 do Buf[I]:=Byte((I*13+31) and $FF);
 Check('OUT writes a nonzero sector',
   WsmVirtioBlkWriteSector(Device,3,Buf,E) and (E=vbeNone));
 Check('OUT request uses exact sector index and data',
   (Fake.LastSectorIndex=3) and EqualBlock(Buf,Fake.Sectors[3]));
 N:=Fake.NotifyCount;
 Check('sector equal to capacity is refused without notify',
   not WsmVirtioBlkReadSector(Device,4,Buf,E) and
   (E=vbeSectorOutOfRange) and (Fake.NotifyCount=N));

 ResetFake; Platform.ReadCapacity:=nil;
 Check('missing capacity callback blocks initialization',
   not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeMissingCallback));
 ResetFake; Fake.CapacityReadFails:=True;
 Check('failed capacity snapshot blocks initialization',
   not WsmVirtioBlkInit(Device,Platform,E) and
   (E=vbeCapacityUnavailable));
 ResetFake; Fake.CapacitySectors:=0;
 Check('zero-capacity device is refused',
   not WsmVirtioBlkInit(Device,Platform,E) and (E=vbeBadCapacity));
end;

begin
 Checks:=0; Failures:=0;
 WriteLn('WSM K5 VirtIO split-queue self-test');
 TestAttachAndRead;
 TestCapacityAndSectorIndex;
 TestWriteFlushAndBlockBridge;
 TestInitFailures;
 TestCompletionFailuresPoisonQueue;
 WriteLn('checks=',Checks,' failures=',Failures);
 if Failures<>0 then Halt(1);
 WriteLn('WSM_VIRTIO_BLK_SELFTEST_OK');
end.
