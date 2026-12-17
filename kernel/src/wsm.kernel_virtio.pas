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

{$mode objfpc}{$J-}

interface

uses
  wsm_block_info;

procedure WsmKernelVirtioBlkProbe(BootInfo: Pointer); cdecl;
procedure WsmKernelBlockInfoGet(out Info: TWsmKernelBlockInfo);

implementation

uses
  wsm.serial,
  wsm.bootinfo,
  wsm.memmap,
  wsm_block,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_pci_mech1,
  wsm_pci_x86_64,
  wsm_virtio_pci,
  wsm_virtio_blk,
  wsm_virtio_blk_pci,
  wsm_mmio_map,
  wsm_virtio_x86_64;

const
  PollBudget = 200000000;      { спроб читання used ring; ~сотні мс у гіршому разі }
  ScratchTag = 'WSM-K6 SCRATCH';
  ScratchWritten = 'WSM-K6 SCRATCH WRITTEN';

type
  PProbe = ^TProbe;
  TProbe = record
    Pci: TPciMechanism1Context;
    PciCpu: TPciX86CriticalState;
    PciLock: LongWord;
    DmaMap: TDmaX86MemoryMap;
    Regions: PByte;
    RegionCount: QWord;
    PhysOffset: QWord;
    Window: TMmioWindow;
    WindowReady: Boolean;
    WindowFailed: Boolean;
  end;

var
  P: TProbe;
  { Сторінки, що живуть, поки живе ядро: DMA-арена й три таблиці вікна MMIO. }
  Arena: array[0..2 * 4096 - 1] of Byte;
  TablePool: array[0..4 * 4096 - 1] of Byte;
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

{ ---- колбеки: усі приймають Context = @P ---- }

function CbPciRead32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  out Value: LongWord): Boolean; cdecl;
begin
  Result := WsmPciMechanism1Read32(@PProbe(Context)^.Pci, Bdf, Offset, Value);
end;

function CbPciWrite32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  Value: LongWord): Boolean; cdecl;
begin
  Result := WsmPciMechanism1Write32(@PProbe(Context)^.Pci, Bdf, Offset, Value);
end;

function CbMmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  out Value: LongWord): Boolean; cdecl;
begin
  Result := WsmVirtioX86MmioRead(@PProbe(Context)^.Window, Physical, Width, Value);
end;

function CbMmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
begin
  Result := WsmVirtioX86MmioWrite(@PProbe(Context)^.Window, Physical, Width, Value);
end;

{ Діапазон придатний для читання через пряме відображення лише якщо його цілком покриває
  карта пам'яті завантажувача: завантажувач відображає все до кінця карти. }
function CbReadable(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  Result := WsmMemMapRange(PProbe(Context)^.Regions, PProbe(Context)^.RegionCount,
    Physical, Length, Ov, Cov) and Cov;
end;

{ ОЗП (вільна чи зайнята завантажувачем) відображати як MMIO не можна. Невідоме це відмова. }
function CbIsRam(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  if not WsmMemMapRange(PProbe(Context)^.Regions, PProbe(Context)^.RegionCount,
    Physical, Length, Ov, Cov) then
    Exit(True);
  Result := Ov;
end;

function AlignedPage(Base: PByte): PByte;
begin
  Result := PByte((PtrUInt(Base) + 4095) and not PtrUInt(4095));
end;

{ Вікно MMIO народжується при першому відображенні: на машині без VirtIO до нього не дійде,
  і таблиці сторінок лишаться як лишив завантажувач. }
function EnsureWindow: Boolean;
var
  Cr3, Pml4Phys, Phys1, Phys2, Phys3: QWord;
  Tables: PByte;
  Err: TDmaError;
  MErr: TMmioError;
begin
  if P.WindowReady then
    Exit(True);
  if P.WindowFailed then
    Exit(False);
  P.WindowFailed := True;
  Cr3 := WsmPciX86ReadCr3;
  Pml4Phys := Cr3 and QWord($000FFFFFFFFFF000);
  if not CbReadable(@P, Pml4Phys, 4096) then
    Exit(False);
  Tables := AlignedPage(@TablePool[0]);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)), @P.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys1, Err) then
    Exit(False);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)) + 4096, @P.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys2, Err) then
    Exit(False);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)) + 8192, @P.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys3, Err) then
    Exit(False);
  if not WsmMmioWindowInit(P.Window, PQWord(PtrUInt(P.PhysOffset + Pml4Phys)),
    PQWord(Tables), PQWord(Tables + 4096), PQWord(Tables + 8192),
    Phys1, Phys2, Phys3, @P, @CbIsRam, MErr) then
    Exit(False);
  P.WindowReady := True;
  P.WindowFailed := False;
  Result := True;
end;

function CbEnsureMapped(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
begin
  if not EnsureWindow then
    Exit(False);
  Result := WsmVirtioX86EnsureMapped(@P.Window, Physical, Length);
end;

procedure CbFence(Context: Pointer);
begin
  WsmVirtioX86Fence(nil);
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
      Exit(False);
    Inc(I);
  end;
  Result := True;
end;

procedure SetupMemory(BootInfo: Pointer; out Ok: Boolean);
var
  Diag: QWord;
begin
  Ok := False;
  FillChar(P, SizeOf(P), 0);
  if WsmBootInfoReadPhysicalMemoryOffset(BootInfo, P.PhysOffset, Diag) <>
    WSM_BOOTINFO_STATUS_OK then
  begin
    Say('WSM-K6 VIRTIO-BLK status=skip reason=no-physical-offset'#10);
    Exit;
  end;
  if not WsmMemMapRegionsFromBootInfo(PByte(BootInfo), P.Regions, P.RegionCount) then
  begin
    Say('WSM-K6 VIRTIO-BLK status=skip reason=no-memory-map'#10);
    Exit;
  end;
  if not WsmDmaX86Init(P.DmaMap, P.PhysOffset, @P, @CbReadable) then
  begin
    Say('WSM-K6 VIRTIO-BLK status=skip reason=bad-direct-map'#10);
    Exit;
  end;
  if not WsmPciMechanism1BindX86(P.Pci, @P.PciLock, @P.PciCpu) then
  begin
    Say('WSM-K6 VIRTIO-BLK status=skip reason=pci-bind'#10);
    Exit;
  end;
  Ok := True;
end;

procedure ReadAndReport;
var
  Raw: TBlockBuffer;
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
  Ok: Boolean;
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
  SetupMemory(BootInfo, Ok);
  if not Ok then
    Exit;

  if not WsmVirtioPciDiscover(@P, @CbPciRead32, @CbEnsureMapped, Transport, VErr) then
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
  SayDec(P.Window.Pml4Index);
  Say(' common=0x');
  SayHex64(Transport.CommonCfg.Physical);
  Say(' notify=0x');
  SayHex64(Transport.NotifyCfg.Physical);
  Say(' mult=');
  SayDec(Transport.NotifyMultiplier);
  Say(#10);

  { Одна сторінка DMA, доведена обходом таблиць із CR3. }
  ArenaPage := AlignedPage(@Arena[0]);
  if not WsmDmaX86ProveSinglePage(P.DmaMap, ArenaPage, DmaProof, DErr) then
  begin
    WsmBlockInfo.State := bpsFailed;
    Say('WSM-K6 VIRTIO-BLK status=fail stage=dma err=');
    SayDec(Ord(DErr));
    Say(#10);
    Exit;
  end;

  FillChar(Env, SizeOf(Env), 0);
  Env.Context := @P;
  Env.PciRead32 := @CbPciRead32;
  Env.PciWrite32 := @CbPciWrite32;
  Env.MmioRead := @CbMmioRead;
  Env.MmioWrite := @CbMmioWrite;
  Env.Fence := @CbFence;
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

procedure WsmKernelBlockInfoGet(out Info: TWsmKernelBlockInfo);
begin
  Info := WsmBlockInfo;
end;

end.
