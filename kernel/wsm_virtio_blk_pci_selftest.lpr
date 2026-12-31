{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 самотест wsm_virtio_blk_pci: модель пристрою VirtIO 1.0 (PCI command, common cfg, notify,
  split queue) проводить повний шлях Bind -> Negotiate -> ConfigureQueue -> читання/запис/flush
  сектора через справжні wsm_virtio_blk і wsm_dma. Модель відтворює правила специфікації:
  скидання, FEATURES_OK, який пристрій може зняти, queue_enable, NEEDS_RESET. Для кожної
  відмови окремий негативний тест. Модель не є доказом поведінки справжнього пристрою:
  це робить QEMU-прогін ядра (kernel/qemu-virtio-blk.sh).
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_virtio_blk_pci_selftest;
uses wsm_block,wsm_dma,wsm_virtio_pci,wsm_virtio_blk,wsm_virtio_blk_pci;

const
  COMMON=QWord($A0000000);
  NOTIFY=QWord($A0001000);
  DEVICE=QWord($A0002000);
  NOTIFY_LEN=64;
  BUDGET=8;
type
  TFake=record
    { PCI }
    PciCmd,PciStatusHi:LongWord; PciIgnoreWrite,PciReadFails,PciWriteFails:Boolean;
    LastPciWriteHi:LongWord; PciWrites:LongInt;
    { common cfg }
    DevFeatures:QWord; DevFeatSel,DrvFeatSel:LongWord; DrvFeat:QWord;
    Status:Byte; QSel,QSize,QMax,QEnable,QNotifyOff:Word; QDesc,QDriver,QDevice:QWord;
    RejectFeatures,ResetStuck,RefuseSize,RefuseEnable,RefuseDriverOk,SetNeedsReset:Boolean;
    PreEnabled:Boolean;
    MmioFailAt:LongInt; MmioCalls:LongInt;
    NotifyWrites:LongInt; LastNotifyAddr:QWord;
    { device }
    Page:PByte; Sectors:array[0..15] of TBlockBuffer; LastSector:TBlockBuffer;
    DeviceCapacity:QWord; ConfigGeneration:Byte; BumpConfigGeneration:Boolean;
    Complete:Boolean; Flushes,Writes:LongInt;
    Fences:LongInt;
  end;
  PFake=^TFake;
  TDmaEntries=array[0..511] of QWord;
  TFakeDmaTables=record Pml4,Pdpt,Pd,Pt:TDmaEntries; end;
  PFakeDmaTables=^TFakeDmaTables;

var
  Fake:TFake; Storage:array[0..8191] of Byte; Page:PByte;
  DmaTables:TFakeDmaTables; Proof:TDmaPageProof; DmaError:TDmaError;
  Env:TVirtioBlkPciEnv; Transport:TVirtioPciTransport;
  Drv:TVirtioBlkPci; Platform:TVirtioBlkPlatform; Dev:TVirtioBlkDevice;
  BE:TVirtioBlkError; PE:TVirtioBlkPciError; Checks,Failures:LongInt;

procedure Check(const N:string; Ok:Boolean);
begin Inc(Checks); if Ok then WriteLn('PASS ',N)
  else begin Inc(Failures); WriteLn('FAIL ',N); end; end;

function B(P:PByte;O:LongWord):Byte; begin B:=(P+O)^; end;
function G16(P:PByte;O:LongWord):Word; begin G16:=Word(B(P,O)) or (Word(B(P,O+1)) shl 8); end;
function G32(P:PByte;O:LongWord):LongWord;
begin G32:=LongWord(G16(P,O)) or (LongWord(G16(P,O+2)) shl 16); end;
function G64(P:PByte;O:LongWord):QWord;
begin G64:=QWord(G32(P,O)) or (QWord(G32(P,O+4)) shl 32); end;
procedure S8(P:PByte;O:LongWord;V:Byte); begin (P+O)^:=V; end;
procedure S16(P:PByte;O:LongWord;V:Word); begin S8(P,O,Byte(V)); S8(P,O+1,Byte(V shr 8)); end;
procedure S32(P:PByte;O:LongWord;V:LongWord); begin S16(P,O,Word(V)); S16(P,O+2,Word(V shr 16)); end;

{ ---- PCI ---- }
function PciRead(C:Pointer;const Bdf:TPCIBdf;Offset:Word;var V:LongWord):Boolean; cdecl;
var F:PFake;
begin F:=PFake(C); V:=0; PciRead:=False;
  if F^.PciReadFails or (Offset<>4) then Exit;
  V:=(F^.PciStatusHi shl 16) or F^.PciCmd; PciRead:=True; end;
function PciWrite(C:Pointer;const Bdf:TPCIBdf;Offset:Word;V:LongWord):Boolean; cdecl;
var F:PFake;
begin F:=PFake(C); PciWrite:=False; Inc(F^.PciWrites);
  if F^.PciWriteFails or (Offset<>4) then Exit;
  F^.LastPciWriteHi:=V shr 16;
  if not F^.PciIgnoreWrite then F^.PciCmd:=V and $FFFF;
  PciWrite:=True; end;

{ ---- device model ---- }
procedure DevReset(var F:TFake);
begin F.Status:=0; F.QSel:=0; F.QSize:=F.QMax; F.DrvFeat:=0;
  if F.PreEnabled then F.QEnable:=1 else F.QEnable:=0;
  F.QDesc:=0; F.QDriver:=0; F.QDevice:=0; end;

function Mmio(F:PFake;Phys:QWord;Width:Byte;IsWrite:Boolean;var V:LongWord):Boolean;
var O:LongWord;
begin
  Mmio:=False; Inc(F^.MmioCalls);
  if (F^.MmioFailAt>0) and (F^.MmioCalls=F^.MmioFailAt) then Exit;
  if (Phys>=NOTIFY) and (Phys<NOTIFY+NOTIFY_LEN) then
  begin
    if not IsWrite then begin V:=0; Mmio := True; Exit; end;
    Inc(F^.NotifyWrites); F^.LastNotifyAddr:=Phys; Mmio:=True; Exit;
  end;
  if (Phys>=DEVICE) and (Phys<DEVICE+8) then
  begin
    if IsWrite or (Width<>4) then Exit;
    O:=LongWord(Phys-DEVICE);
    case O of
      0: begin
        V:=LongWord(F^.DeviceCapacity and $FFFFFFFF);
        if F^.BumpConfigGeneration then Inc(F^.ConfigGeneration);
      end;
      4: V:=LongWord(F^.DeviceCapacity shr 32);
    else Exit;
    end;
    Mmio := True; Exit;
  end;
  if (Phys<COMMON) or (Phys>=COMMON+64) then Exit;
  O:=LongWord(Phys-COMMON);
  if not IsWrite then
  begin
    V:=0;
    case O of
      $00: V:=F^.DevFeatSel;
      $04: if F^.DevFeatSel=0 then V:=LongWord(F^.DevFeatures and $FFFFFFFF)
           else if F^.DevFeatSel=1 then V:=LongWord(F^.DevFeatures shr 32);
      $08: V:=F^.DrvFeatSel;
      $0C: if F^.DrvFeatSel=0 then V:=LongWord(F^.DrvFeat and $FFFFFFFF) else V:=LongWord(F^.DrvFeat shr 32);
      $12: V:=1;
      $14: begin V:=F^.Status; if F^.SetNeedsReset and ((F^.Status and 4)<>0) then V:=V or $40; end;
      $15: V:=F^.ConfigGeneration;
      $16: V:=F^.QSel;
      $18: if F^.QSel=0 then V:=F^.QSize else V:=0;
      $1C: V:=F^.QEnable;
      $1E: V:=F^.QNotifyOff;
      $20: V:=LongWord(F^.QDesc and $FFFFFFFF); $24: V:=LongWord(F^.QDesc shr 32);
      $28: V:=LongWord(F^.QDriver and $FFFFFFFF); $2C: V:=LongWord(F^.QDriver shr 32);
      $30: V:=LongWord(F^.QDevice and $FFFFFFFF); $34: V:=LongWord(F^.QDevice shr 32);
    end;
    Mmio := True; Exit;
  end;
  case O of
    $00: F^.DevFeatSel:=V;
    $08: F^.DrvFeatSel:=V;
    $0C: if F^.DrvFeatSel=0 then F^.DrvFeat:=(F^.DrvFeat and QWord($FFFFFFFF00000000)) or QWord(V)
         else if F^.DrvFeatSel=1 then F^.DrvFeat:=(F^.DrvFeat and $FFFFFFFF) or (QWord(V) shl 32);
    $14: begin
      if V=0 then begin if not F^.ResetStuck then DevReset(F^); end
      else begin
        F^.Status:=Byte(V);
        if (V and 8)<>0 then
          { Пристрій знімає FEATURES_OK, якщо драйвер попросив бодай один біт, якого він не пропонує. }
          if F^.RejectFeatures or ((F^.DrvFeat and not F^.DevFeatures)<>0) then
            F^.Status:=F^.Status and not Byte(8);
        if ((V and 4)<>0) and F^.RefuseDriverOk then F^.Status:=F^.Status and not Byte(4);
      end;
    end;
    $16: F^.QSel:=Word(V);
    $18: if not F^.RefuseSize then F^.QSize:=Word(V);
    $1C: if not F^.RefuseEnable then F^.QEnable:=Word(V);
    $20: F^.QDesc:=(F^.QDesc and QWord($FFFFFFFF00000000)) or QWord(V);
    $24: F^.QDesc:=(F^.QDesc and $FFFFFFFF) or (QWord(V) shl 32);
    $28: F^.QDriver:=(F^.QDriver and QWord($FFFFFFFF00000000)) or QWord(V);
    $2C: F^.QDriver:=(F^.QDriver and $FFFFFFFF) or (QWord(V) shl 32);
    $30: F^.QDevice:=(F^.QDevice and QWord($FFFFFFFF00000000)) or QWord(V);
    $34: F^.QDevice:=(F^.QDevice and $FFFFFFFF) or (QWord(V) shl 32);
  else Exit;
  end;
  Mmio:=True;
end;

function MmioRd(C:Pointer;P:QWord;W:Byte;var V:LongWord):Boolean; cdecl;
begin V:=0; MmioRd:=Mmio(PFake(C),P,W,False,V); end;
function MmioWr(C:Pointer;P:QWord;W:Byte;V:LongWord):Boolean; cdecl;
var T:LongWord; Lba:QWord;
begin T:=V; MmioWr:=Mmio(PFake(C),P,W,True,T);
  { Запис у notify: пристрій обробляє запит у DMA-сторінці, як справжній virtio-blk. }
  if MmioWr and (P>=NOTIFY) and (P<NOTIFY+NOTIFY_LEN) then
    if PFake(C)^.Complete and (PFake(C)^.QEnable=1) then
    begin
        Lba:=G64(Page,WSM_VIRTIO_HEADER+8);
        case G32(Page,WSM_VIRTIO_HEADER) of
          WSM_VIRTIO_IN: begin
            if Lba<16 then Move(PFake(C)^.Sectors[LongInt(Lba)][0],(Page+WSM_VIRTIO_DATA)^,WSM_BLOCK_SIZE)
            else if Lba=PFake(C)^.DeviceCapacity-1 then Move(PFake(C)^.LastSector[0],(Page+WSM_VIRTIO_DATA)^,WSM_BLOCK_SIZE)
            else begin S8(Page,WSM_VIRTIO_STATUS,1); Lba:=High(QWord); end;
            if Lba<>High(QWord) then S8(Page,WSM_VIRTIO_STATUS,0);
          end;
          WSM_VIRTIO_OUT: begin
            if Lba<16 then Move((Page+WSM_VIRTIO_DATA)^,PFake(C)^.Sectors[LongInt(Lba)][0],WSM_BLOCK_SIZE)
            else if Lba=PFake(C)^.DeviceCapacity-1 then Move((Page+WSM_VIRTIO_DATA)^,PFake(C)^.LastSector[0],WSM_BLOCK_SIZE)
            else begin S8(Page,WSM_VIRTIO_STATUS,1); Lba:=High(QWord); end;
            if Lba<>High(QWord) then begin S8(Page,WSM_VIRTIO_STATUS,0); Inc(PFake(C)^.Writes); end;
          end;
          WSM_VIRTIO_FLUSH: begin S8(Page,WSM_VIRTIO_STATUS,0); Inc(PFake(C)^.Flushes); end;
        else S8(Page,WSM_VIRTIO_STATUS,1);
        end;
        T:=G16(Page,WSM_VIRTIO_USED+2);
        S32(Page,WSM_VIRTIO_USED+4+(T mod WSM_VIRTIO_QUEUE_SIZE)*8,0);
        S32(Page,WSM_VIRTIO_USED+8+(T mod WSM_VIRTIO_QUEUE_SIZE)*8,WSM_BLOCK_SIZE+1);
        S16(Page,WSM_VIRTIO_USED+2,Word(T+1));
      end;
end;
procedure Fence(C:Pointer); begin if C<>nil then Inc(PFake(C)^.Fences); end;

function ReadDma(Context:Pointer;PhysicalAddress:QWord;var Value:QWord):Boolean; cdecl;
var T:PFakeDmaTables; Ix:LongWord;
begin Value:=0; ReadDma:=False; if Context=nil then Exit; T:=PFakeDmaTables(Context);
  if (PhysicalAddress>=$1000) and (PhysicalAddress<$2000) then begin Ix:=LongWord((PhysicalAddress-$1000) div 8); Value:=T^.Pml4[Ix]; end
  else if (PhysicalAddress>=$2000) and (PhysicalAddress<$3000) then begin Ix:=LongWord((PhysicalAddress-$2000) div 8); Value:=T^.Pdpt[Ix]; end
  else if (PhysicalAddress>=$3000) and (PhysicalAddress<$4000) then begin Ix:=LongWord((PhysicalAddress-$3000) div 8); Value:=T^.Pd[Ix]; end
  else if (PhysicalAddress>=$4000) and (PhysicalAddress<$5000) then begin Ix:=LongWord((PhysicalAddress-$4000) div 8); Value:=T^.Pt[Ix]; end
  else Exit;
  ReadDma:=True; end;

procedure BuildProof;
var VA:QWord;
begin
  FillChar(DmaTables,SizeOf(DmaTables),0); VA:=QWord(PtrUInt(Page));
  DmaTables.Pml4[(VA shr 39) and $1FF]:=$2000 or 3;
  DmaTables.Pdpt[(VA shr 30) and $1FF]:=$3000 or 3;
  DmaTables.Pd[(VA shr 21) and $1FF]:=$4000 or 3;
  DmaTables.Pt[(VA shr 12) and $1FF]:=$100000 or 3;
  if not WsmDmaProveSinglePage(VA,$1000,@DmaTables,@ReadDma,Proof,DmaError) then
  begin WriteLn('FAIL synthetic DMA proof ',Ord(DmaError)); Halt(2); end;
end;

procedure Reset;
var I:LongInt;
begin
  FillChar(Storage,SizeOf(Storage),0);
  Page:=PByte((PtrUInt(@Storage[0])+$FFF) and not PtrUInt($FFF));
  FillChar(Fake,SizeOf(Fake),0); Fake.Page:=Page; Fake.Complete:=True;
  Fake.DeviceCapacity:=QWord($100000010);
  Fake.PciCmd:=$0100;           { SERR# вже стоїть: Bind мусить його зберегти }
  Fake.PciStatusHi:=$0010;      { біт ~є список можливостей~: не можна писати назад }
  Fake.DevFeatures:=WSM_VIRTIO_F_VERSION_1 or WSM_VIRTIO_BLK_F_FLUSH;
  Fake.QMax:=8; Fake.QSize:=8; Fake.QNotifyOff:=0;
  for I:=0 to WSM_BLOCK_SIZE-1 do
  begin
    Fake.Sectors[0][I]:=Byte(I*7+3);
    Fake.Sectors[1][I]:=Byte(255-I);
    Fake.LastSector[I]:=Byte(I xor $A5);
  end;
  FillChar(Env,SizeOf(Env),0);
  Env.Context:=@Fake; Env.PciRead32:=@PciRead; Env.PciWrite32:=@PciWrite;
  Env.MmioRead:=@MmioRd; Env.MmioWrite:=@MmioWr; Env.Fence:=@Fence;
  FillChar(Transport,SizeOf(Transport),0);
  Transport.Bdf.Bus:=0; Transport.Bdf.Device:=3; Transport.Bdf.Func:=0;
  Transport.CommonCfg.Bar:=4; Transport.CommonCfg.Physical:=COMMON; Transport.CommonCfg.Length:=56;
  Transport.NotifyCfg.Bar:=4; Transport.NotifyCfg.Physical:=NOTIFY; Transport.NotifyCfg.Length:=NOTIFY_LEN;
  Transport.DeviceCfg.Bar:=4; Transport.DeviceCfg.Physical:=DEVICE; Transport.DeviceCfg.Length:=8;
  Transport.NotifyMultiplier:=4;
  BuildProof;
  FillChar(Drv,SizeOf(Drv),0); FillChar(Dev,SizeOf(Dev),0);
end;

{ Повний ланцюг: Bind + Init. Повертає результат Init і помилки обох шарів. }
function Bring(var Bound:Boolean):Boolean;
begin
  Bound:=WsmVirtioBlkPciBind(Drv,Env,Transport,PE);
  Bring:=False;
  if not Bound then Exit;
  WsmVirtioBlkPciPlatform(Drv,Proof,BUDGET,Platform);
  Bring:=WsmVirtioBlkInit(Dev,Platform,BE);
end;

var Ok,Bound:Boolean; Buf,Buf2:TBlockBuffer; I,Total:LongInt; Same:Boolean;
    Blk:TBlockDevice;

begin
  { ---------- нормальний шлях ---------- }
  Reset;
  Fake.DevFeatures:=Fake.DevFeatures or (QWord(1) shl 28) or (QWord(1) shl 29) or
    (QWord(1) shl 33) or (QWord(1) shl 34) or (QWord(1) shl 1) or (QWord(1) shl 6);
  Ok:=Bring(Bound);
  Check('init succeeds on a spec-conforming device',Ok and Bound and (PE=vbpNone) and (BE=vbeNone));
  Check('PCI command gets MEMORY+BUSMASTER+INTX_DISABLE and keeps SERR',
    (Fake.PciCmd and $0406)=$0406) ;
  Check('existing PCI command bits are preserved',(Fake.PciCmd and $0100)=$0100);
  Check('PCI status half is written as zero (W1C not touched)',Fake.LastPciWriteHi=0);
  Check('driver accepts exactly VERSION_1|FLUSH, nothing else',
    Fake.DrvFeat=(WSM_VIRTIO_F_VERSION_1 or WSM_VIRTIO_BLK_F_FLUSH));
  Check('driver recorded the features it accepted',Drv.DriverFeatures=Fake.DrvFeat);
  Check('status ends as ACK|DRIVER|FEATURES_OK|DRIVER_OK (15)',Fake.Status=15);
  Check('queue 0 enabled with size 8',(Fake.QEnable=1) and (Fake.QSize=8));
  Check('queue ring addresses are page+0/128/148',
    (Fake.QDesc=$100000) and (Fake.QDriver=$100000+WSM_VIRTIO_AVAIL) and
    (Fake.QDevice=$100000+WSM_VIRTIO_USED));
  Check('notify address is base + off * multiplier',Drv.NotifyAddress=NOTIFY);
  FillChar(Buf,SizeOf(Buf),0);
  Check('sector 0 reads back the device sector',WsmVirtioBlkReadSector0(Dev,Buf,BE) and
    (CompareByte(Buf[0],Fake.Sectors[0][0],WSM_BLOCK_SIZE)=0));
  Check('notify write went to the computed address',(Fake.NotifyWrites=1) and (Fake.LastNotifyAddr=NOTIFY));
  Check('64-bit capacity comes from the device config',
    (Dev.CapacitySectors=QWord($100000010)) and (Drv.CapacitySectors=Dev.CapacitySectors));
  Check('nonzero LBA is read from the device config-backed queue',
    WsmVirtioBlkReadSector(Dev,1,Buf,BE) and
    (CompareByte(Buf[0],Fake.Sectors[1][0],WSM_BLOCK_SIZE)=0) and
    (G64(Page,WSM_VIRTIO_HEADER+8)=1));
  Check('last sector below 2^32 boundary is addressed with 64-bit LBA',
    WsmVirtioBlkReadSector(Dev,Dev.CapacitySectors-1,Buf,BE) and
    (CompareByte(Buf[0],Fake.LastSector[0],WSM_BLOCK_SIZE)=0) and
    (G64(Page,WSM_VIRTIO_HEADER+8)=Dev.CapacitySectors-1));
  Check('LBA at capacity is rejected before queue notification',
    (not WsmVirtioBlkReadSector(Dev,Dev.CapacitySectors,Buf,BE)) and
    (BE=vbeOutOfRange) and (Fake.NotifyWrites=3));
  for I:=0 to WSM_BLOCK_SIZE-1 do Buf2[I]:=Byte(255-I);
  Check('write sector 0 reaches the device',WsmVirtioBlkWriteSector0(Dev,Buf2,BE) and (Fake.Writes=1) and
    (CompareByte(Fake.Sectors[0][0],Buf2[0],WSM_BLOCK_SIZE)=0));
  Check('flush reaches the device',WsmVirtioBlkFlush(Dev,BE) and (Fake.Flushes=1));
  FillChar(Buf,SizeOf(Buf),0);
  Check('read after write returns written data',WsmVirtioBlkReadSector0(Dev,Buf,BE) and
    (CompareByte(Buf[0],Buf2[0],WSM_BLOCK_SIZE)=0));
  WsmVirtioBlkAsBlockDevice(Dev,Blk);
  Check('block adapter is usable',Assigned(Blk.ReadBlock) and Blk.ReadBlock(Blk.Context,0,Buf));
  Check('fences were issued around queue publication',Fake.Fences>=2);

  { ---------- пристрій відхиляє або не вміє ---------- }
  Reset; Fake.DevFeatures:=WSM_VIRTIO_BLK_F_FLUSH;
  Ok:=Bring(Bound);
  Check('legacy-only device (no VERSION_1) is refused',Bound and not Ok and (BE=vbeVersion1));
  Check('refusal leaves FAILED set',(Fake.Status and $80)<>0);

  Reset; Fake.DevFeatures:=Fake.DevFeatures or WSM_VIRTIO_BLK_F_RO;
  Ok:=Bring(Bound);
  Check('read-only device is refused',Bound and not Ok and (BE=vbeReadOnly));

  Reset; Fake.DevFeatures:=WSM_VIRTIO_F_VERSION_1;
  Ok:=Bring(Bound);
  Check('device without FLUSH is refused',Bound and not Ok and (BE=vbeNoFlush));

  Reset; Fake.RejectFeatures:=True;
  Ok:=Bring(Bound);
  Check('device clearing FEATURES_OK fails negotiation',Bound and not Ok and (BE=vbeNegotiation) and
    (Drv.LastError=vbpFeaturesRejected));
  Check('FEATURES_OK rejection marks FAILED',(Fake.Status and $80)<>0);

  Reset; Fake.ResetStuck:=True; Fake.Status:=1;
  Ok:=Bring(Bound);
  Check('device that never completes reset times out',Bound and not Ok and (Drv.LastError=vbpResetTimeout));

  { ---------- черга ---------- }
  Reset; Fake.QMax:=0;
  Ok:=Bring(Bound);
  Check('missing queue 0 is refused',not Ok and (BE=vbeQueueConfig) and (Drv.LastError=vbpQueueMissing));
  Reset; Fake.QMax:=4;
  Ok:=Bring(Bound);
  Check('queue smaller than 8 is refused',not Ok and (Drv.LastError=vbpQueueTooSmall));
  Reset; Fake.PreEnabled:=True;
  Ok:=Bring(Bound);
  Check('queue already enabled after reset is refused',not Ok and (Drv.LastError=vbpQueueEnableRefused));
  Reset; Fake.RefuseSize:=True; Fake.QMax:=16;
  Ok:=Bring(Bound);
  Check('device ignoring queue_size write is refused',not Ok and (Drv.LastError=vbpQueueSizeRefused));
  Reset; Fake.RefuseEnable:=True;
  Ok:=Bring(Bound);
  Check('queue_enable not sticking is refused',not Ok and (Drv.LastError=vbpQueueEnableRefused));
  Reset; Fake.QNotifyOff:=16;   { 16*4+2 > 64 }
  Ok:=Bring(Bound);
  Check('notify offset beyond the notify region is refused',not Ok and (Drv.LastError=vbpNotifyOffset));
  Reset; Fake.QNotifyOff:=3; Transport.NotifyMultiplier:=0;
  Ok:=Bring(Bound);
  Check('multiplier 0 puts every queue on the base address',Ok and (Drv.NotifyAddress=NOTIFY));
  Reset; Transport.NotifyCfg.Physical:=NOTIFY+1; Transport.NotifyMultiplier:=0;
  Ok:=Bring(Bound);
  Check('odd notify address is refused',not Ok and (Drv.LastError=vbpNotifyOffset));
  Reset; Fake.RefuseDriverOk:=True;
  Ok:=Bring(Bound);
  Check('DRIVER_OK not sticking is refused',not Ok and (Drv.LastError=vbpDriverOkRefused));
  Reset; Fake.SetNeedsReset:=True;
  Ok:=Bring(Bound);
  Check('NEEDS_RESET after DRIVER_OK is refused',not Ok and (Drv.LastError=vbpNeedsReset));

  { ---------- PCI та MMIO ---------- }
  Reset; Fake.PciIgnoreWrite:=True;
  Ok:=Bring(Bound);
  Check('PCI command that does not stick is refused',(not Bound) and (PE=vbpPciNotEnabled));
  Check('nothing touched MMIO when PCI enable failed',Fake.MmioCalls=0);
  Reset; Fake.PciReadFails:=True;
  Ok:=Bring(Bound);
  Check('PCI config read failure is reported',(not Bound) and (PE=vbpPciRead));
  Reset; Fake.PciWriteFails:=True;
  Ok:=Bring(Bound);
  Check('PCI config write failure is reported',(not Bound) and (PE=vbpPciWrite));
  Reset; Env.MmioRead:=nil;
  Ok:=Bring(Bound);
  Check('missing MMIO callback is refused',(not Bound) and (PE=vbpMissingCallback));
  Reset; Transport.DeviceCfg.Length:=7;
  Ok:=Bring(Bound);
  Check('device config shorter than capacity is refused',not Bound and (PE=vbpMissingDeviceConfig));
  Reset; Fake.DeviceCapacity:=0;
  Ok:=Bring(Bound);
  Check('zero device capacity is rejected',Bound and not Ok and (BE=vbeBadCapacity));
  Reset; Fake.BumpConfigGeneration:=True;
  Ok:=Bring(Bound);
  Check('capacity read retries when config generation changes',Bound and not Ok and
    (BE=vbeNegotiation) and (Drv.LastError=vbpConfigUnstable));
  Reset; Transport.CommonCfg.Length:=55;
  Ok:=Bring(Bound);
  Check('common cfg shorter than 56 is refused',(not Bound) and (PE=vbpBadTransport));
  Reset; Transport.NotifyCfg.Length:=1;
  Ok:=Bring(Bound);
  Check('notify region shorter than 2 is refused',(not Bound) and (PE=vbpBadTransport));
  Reset; Fake.MmioFailAt:=1;
  Ok:=Bring(Bound);
  Check('first MMIO access failing is reported',Bound and not Ok and (Drv.LastError=vbpMmio));
  Reset; Ok:=Bring(Bound); Total:=Fake.MmioCalls;
  Check('happy path performs a bounded number of MMIO accesses',Ok and (Total>20) and (Total<200));
  Same:=True;
  for I:=1 to Total do
  begin
    Reset; Fake.MmioFailAt:=I; Ok:=Bring(Bound);
    if Ok then Same:=False;
  end;
  Check('a failure at any single MMIO access never yields a ready device',Same);

  { ---------- запити ---------- }
  Reset; Fake.Complete:=False;
  Ok:=Bring(Bound);
  Check('init works while the device never completes requests',Ok);
  Check('request on a stalled device times out',(not WsmVirtioBlkReadSector0(Dev,Buf,BE)) and (BE=vbeTimeout));
  Reset;
  Ok:=Bring(Bound);
  Check('notify of queue 1 is refused',Ok and not Platform.Notify(Platform.Context,1));
  Reset; Bound:=WsmVirtioBlkPciBind(Drv,Env,Transport,PE);
  WsmVirtioBlkPciPlatform(Drv,Proof,BUDGET,Platform);
  Check('notify before the queue is configured is refused',Bound and not Platform.Notify(Platform.Context,0));

  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures=0 then WriteLn('WSM_VIRTIO_BLK_PCI_SELFTEST_OK') else Halt(1);
end.
