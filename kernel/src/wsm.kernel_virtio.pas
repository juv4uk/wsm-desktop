{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: ядро шукає VirtIO-блочний пристрій на PCI, піднімає його й читає сектор 0.

  Це склейка модулів kernel/wsm_*.pas із живим залізом: PCI через CF8/CFC, власне вікно
  MMIO для BAR, доведена DMA-сторінка. Вона нічого не вигадує: адреси BAR беруться з
  конфігураційного простору пристрою, відображення будується лише поза ОЗП за картою
  пам'яті завантажувача, а кожна відмова друкується окремим маркером і НЕ зупиняє ядро.
  Якщо пристрою нема (так є на H170), друкується `status=absent`, а в таблицях сторінок
  не змінюється нічого.

  Читання завжди безпечне. Запис у сектор 0 робиться лише якщо сектор 0 уже містить
  кадр WSMB з корисним вмістом, що починається з `WSM-K6 SCRATCH`: так ядро ніколи не
  перезапише чужий диск.

  Маркери для приймальні (серіал COM1), у порядку появи:
    WSM-K6 VIRTIO-BLK found pci=BB:DD.F
    WSM-K6 VIRTIO-BLK mmio pml4=N common=0x... notify=0x... mult=N
    WSM-K6 VIRTIO-BLK INIT=PASS features=0x...
    WSM-K6 VIRTIO-BLK READ=PASS
    WSM-K6 VIRTIO-BLK FRAME=PASS len=N text=...
    WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=PASS      (лише на scratch-диску)
}
unit wsm.kernel_virtio;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm_block_info;

procedure WsmKernelVirtioBlkProbe(BootInfo: Pointer); cdecl;
procedure WsmKernelBlockInfoGet(var Info: TWsmKernelBlockInfo);
{ K5: read-only відкриття тому «Комори» на тому самому VirtIO-пристрої. }
procedure WsmKernelKomoraProbe;

implementation

uses
  wsm.serial,
  wsm.kernel_komora,
  wsm_komora_read,
  wsm_block,
  wsm_disk_list,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_virtio_pci,
  wsm_virtio_blk,
  wsm_virtio_blk_pci,
  wsm.kernel_hw;

const
  PollBudget = 200000000;      { спроб читання used ring; ~сотні мс у гіршому разі }
  ScratchTag = 'WSM-K6 SCRATCH';
  ScratchWritten = 'WSM-K6 SCRATCH WRITTEN';
  Lba1Tag = 'WSM-K6 LBA1 INITIAL';

var
  { Арена DMA: сторінка для кілець і буферів VirtIO, плюс запас на вирівнювання. }
  Arena: array[0..2 * 4096 - 1] of Byte;
  Transport: TVirtioPciTransport;
  Drv: TVirtioBlkPci;
  Dev: TVirtioBlkDevice;
  Blk: TBlockDevice;

procedure SayHex64(V: QWord);
begin
  SayHex(LongWord(V shr 32), 8);
  SayHex(LongWord(V and $FFFFFFFF), 8);
end;

procedure SayBdf(const B: TPCIBdf);
begin
  SayHex(B.Bus, 2);
  PutC(':');
  SayHex(B.Device, 2);
  PutC('.');
  SayHex(B.Func, 1);
end;

procedure SayText(const Payload: TBlockPayload; Len: LongWord);
var
  I, N: LongWord;
begin
  N := Len;
  if N > 40 then
    N := 40;
  I := 0;
  while I < N do
  begin
    if (Payload[I] >= 32) and (Payload[I] < 127) then
      PutC(AnsiChar(Payload[I]))
    else
      PutC('.');
    Inc(I);
  end;
end;

function StartsWith(const Payload: TBlockPayload; Len: LongWord; Tag: PAnsiChar): Boolean;
var
  I: LongWord;
begin
  I := 0;
  while Tag[I] <> #0 do
  begin
    if (I >= Len) or (Payload[I] <> Byte(Tag[I])) then
      begin StartsWith := False; Exit; end;
    Inc(I);
  end;
  StartsWith := True;
end;

{ Вікно ~Диски~ читає сектор за LBA; доступна кількість секторів береться з VirtIO device config. }
function DiskRead(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
var
  E: TVirtioBlkError;
begin
  DiskRead := WsmVirtioBlkReadSector(Dev, Lba, Buffer, E);
end;

function SectorStartsWith(const Buffer:TBlockBuffer; Tag:PAnsiChar):Boolean;
var I:LongWord;
begin
  I:=0;
  while Tag[I]<>#0 do
  begin
    if (I>=WSM_BLOCK_SIZE) or (Buffer[I]<>Byte(Tag[I])) then begin SectorStartsWith := False; Exit; end;
    Inc(I);
  end;
  SectorStartsWith:=True;
end;

procedure ReadAndReport;
var
  Raw,RawLba1: TBlockBuffer;
  Payload: TBlockPayload;
  Len: LongWord;
  BErr: TBlockError;
  VErr: TVirtioBlkError;
begin
  FillChar(Raw, SizeOf(Raw), 0);
  if not WsmVirtioBlkReadSector0(Dev, Raw, VErr) then
  begin
    Say('WSM-K6 VIRTIO-BLK READ=FAIL err=');
    SayDec(Ord(VErr));
    Say(#10);
    WsmBlockInfo.State := bpsFailed;
    Exit;
  end;
  WsmBlockInfo.ReadOk := True;
  Say('WSM-K6 VIRTIO-BLK READ=PASS'#10);
  WsmDiskAdd('VirtIO ' + WsmHwBdfName(WsmBlockInfo.Bus, WsmBlockInfo.Dev, WsmBlockInfo.Func),
    Dev.CapacitySectors, @DiskRead, 0);

  WsmVirtioBlkAsBlockDevice(Dev, Blk);
  if not WsmBlockRead(Blk, 0, Payload, Len, BErr) then
  begin
    Say('WSM-K6 VIRTIO-BLK FRAME=NONE err=');
    SayDec(Ord(BErr));
    Say(#10);
    Exit;
  end;
  WsmBlockInfo.FrameOk := True;
  WsmBlockInfo.PayloadLength := Len;
  Say('WSM-K6 VIRTIO-BLK FRAME=PASS len=');
  SayDec(Len);
  Say(' text=');
  SayText(Payload, Len);
  Say(#10);

  { Запис лише на явно позначений scratch-диск. }
  if not StartsWith(Payload, Len, ScratchTag) then
  begin
    Say('WSM-K6 VIRTIO-BLK WRITE=SKIP reason=not-scratch'#10);
    Exit;
  end;
  FillChar(RawLba1,SizeOf(RawLba1),0);
  if not WsmVirtioBlkReadSector(Dev,1,RawLba1,VErr) or
     not SectorStartsWith(RawLba1,Lba1Tag) then
  begin
    Say('WSM-K6 VIRTIO-BLK READ-LBA1=FAIL'#10);
    Exit;
  end;
  Say('WSM-K6 VIRTIO-BLK READ-LBA1=PASS'#10);
  FillChar(Payload, SizeOf(Payload), 0);
  Move(ScratchWritten[1], Payload[0], Length(ScratchWritten));
  if not WsmBlockWrite(Blk, 0, Payload, Length(ScratchWritten), BErr) then
  begin
    Say('WSM-K6 VIRTIO-BLK WRITE=FAIL err=');
    SayDec(Ord(BErr));
    Say(#10);
    Exit;
  end;
  FillChar(Payload, SizeOf(Payload), 0);
  if (not WsmBlockRead(Blk, 0, Payload, Len, BErr)) or
    (not StartsWith(Payload, Len, ScratchWritten)) or (Len <> LongWord(Length(ScratchWritten))) then
  begin
    Say('WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=FAIL'#10);
    Exit;
  end;
  WsmBlockInfo.WriteTested := True;
  Say('WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=PASS'#10);
end;

procedure WsmKernelVirtioBlkProbe(BootInfo: Pointer); cdecl;
var
  Reason: PAnsiChar;
  VErr: TVirtioPciError;
  PErr: TVirtioBlkPciError;
  BErr: TVirtioBlkError;
  Env: TVirtioBlkPciEnv;
  Platform: TVirtioBlkPlatform;
  DmaProof: TDmaPageProof;
  DErr: TDmaError;
  ArenaPage: PByte;
begin
  WsmBlockInfoReset;
  WsmBlockInfo.State := bpsSkipped;
  Reason := WsmHwSetup(BootInfo);
  if Reason <> nil then
  begin
    Say('WSM-K6 VIRTIO-BLK status=skip reason=');
    Say(Reason);
    Say(#10);
    Exit;
  end;

  if not WsmVirtioPciDiscover(@Hw, @WsmHwPciRead32, @WsmHwEnsureMapped, Transport, VErr) then
  begin
    if VErr = vpeNoDevice then
    begin
      WsmBlockInfo.State := bpsAbsent;
      Say('WSM-K6 VIRTIO-BLK status=absent'#10);
    end
    else
    begin
      WsmBlockInfo.State := bpsFailed;
      Say('WSM-K6 VIRTIO-BLK status=fail stage=discover err=');
      SayDec(Ord(VErr));
      Say(#10);
    end;
    Exit;
  end;
  WsmBlockInfo.Bus := Transport.Bdf.Bus;
  WsmBlockInfo.Dev := Transport.Bdf.Device;
  WsmBlockInfo.Func := Transport.Bdf.Func;
  Say('WSM-K6 VIRTIO-BLK found pci=');
  SayBdf(Transport.Bdf);
  Say(#10);
  Say('WSM-K6 VIRTIO-BLK mmio pml4=');
  SayDec(Hw.Window.Pml4Index);
  Say(' common=0x');
  SayHex64(Transport.CommonCfg.Physical);
  Say(' notify=0x');
  SayHex64(Transport.NotifyCfg.Physical);
  Say(' mult=');
  SayDec(Transport.NotifyMultiplier);
  Say(#10);

  { Одна сторінка DMA, доведена обходом таблиць із CR3. }
  ArenaPage := WsmHwAlignedPage(@Arena[0]);
  if not WsmDmaX86ProveSinglePage(Hw.DmaMap, ArenaPage, DmaProof, DErr) then
  begin
    WsmBlockInfo.State := bpsFailed;
    Say('WSM-K6 VIRTIO-BLK status=fail stage=dma err=');
    SayDec(Ord(DErr));
    Say(#10);
    Exit;
  end;

  FillChar(Env, SizeOf(Env), 0);
  Env.Context := @Hw;
  Env.PciRead32 := @WsmHwPciRead32;
  Env.PciWrite32 := @WsmHwPciWrite32;
  Env.MmioRead := @WsmHwMmioRead;
  Env.MmioWrite := @WsmHwMmioWrite;
  Env.Fence := @WsmHwFence;
  if not WsmVirtioBlkPciBind(Drv, Env, Transport, PErr) then
  begin
    WsmBlockInfo.State := bpsFailed;
    Say('WSM-K6 VIRTIO-BLK status=fail stage=pci-enable err=');
    SayDec(Ord(PErr));
    Say(#10);
    Exit;
  end;
  WsmVirtioBlkPciPlatform(Drv, DmaProof, PollBudget, Platform);
  if not WsmVirtioBlkInit(Dev, Platform, BErr) then
  begin
    WsmBlockInfo.State := bpsFailed;
    Say('WSM-K6 VIRTIO-BLK INIT=FAIL blk=');
    SayDec(Ord(BErr));
    Say(' transport=');
    SayDec(Ord(Drv.LastError));
    Say(#10);
    Exit;
  end;
  Say('WSM-K6 VIRTIO-BLK INIT=PASS features=0x');
  SayHex64(Drv.DriverFeatures);
  Say(#10);
  WsmBlockInfo.State := bpsReady;
  ReadAndReport;
end;

procedure WsmKernelBlockInfoGet(var Info: TWsmKernelBlockInfo);
begin
  Info := WsmBlockInfo;
end;

procedure WsmKernelKomoraProbe;
var
  Generation, Rings: QWord;
  Error: LongInt;
begin
  if not Dev.Ready then
  begin
    Say('WSM-K5 KOMORA status=skip reason=virtio-not-ready'#10);
    Exit;
  end;

  Error := WsmKernelKomoraOpen(Dev, Generation, Rings);
  if Error = KmOk then
  begin
    Say('WSM-K5 KOMORA status=opened generation=');
    SayDec(Generation);
    Say(' rings=');
    SayDec(Rings);
    Say(#10);
    Error := WsmKernelKomoraCountBoot(Generation);
    if Error = KmOk then
    begin
      Say('WSM-K5 KOMORA boots=');
      SayDec(Generation);
      Say(#10);
    end
    else if Error <> KmErrNotFound then
    begin
      Say('WSM-K5 KOMORA write=fail code=');
      SayDec(Error);
      Say(#10);
    end;
  end
  else if Error = KmErrNoVolume then
    Say('WSM-K5 KOMORA status=absent'#10)
  else
  begin
    Say('WSM-K5 KOMORA status=fail code=');
    SayDec(Error);
    Say(#10);
  end;
end;

end.
