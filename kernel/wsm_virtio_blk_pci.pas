{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: платформа VirtIO 1.0 над PCI для wsm_virtio_blk.

  Що робить цей модуль: вмикає в PCI memory space і bus mastering (з перевіркою зчитуванням),
  проводить пристрій через ініціалізацію VirtIO 1.0 (розд. 3.1) через common configuration
  і дає wsm_virtio_blk чотири колбеки: Negotiate, ConfigureQueue, Notify, Fence.

  Чого він не робить: не знає, як відображати BAR у пам'ять і яка інструкція робить fence.
  Доступ до MMIO, запис у конфігураційний простір PCI і fence передаються колбеками (див.
  TVirtioBlkPciEnv): на x86-64 це wsm_virtio_x86_64, у самотесті це модель пристрою.

  Приймаються лише біти VIRTIO_F_VERSION_1 і VIRTIO_BLK_F_FLUSH. Усе інше, що пропонує
  пристрій (indirect, event idx, packed ring, multiqueue тощо), не підтверджується.

  Reference: OASIS VIRTIO 1.0, розд. 2.1, 3.1.1, 4.1.4.3 (common cfg), 4.1.4.4 (notify).
  Походження ідеї послідовності: juv4uk/wsm-os-lisp @ f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  src/runtime.s (M2 #82). Код тут новий на FPC, не перенесений.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_virtio_blk_pci;

interface

uses wsm_virtio_pci, wsm_virtio_blk, wsm_dma;

const
  WSM_VIRTIO_STATUS_ACK=1;
  WSM_VIRTIO_STATUS_DRIVER=2;
  WSM_VIRTIO_STATUS_DRIVER_OK=4;
  WSM_VIRTIO_STATUS_FEATURES_OK=8;
  WSM_VIRTIO_STATUS_NEEDS_RESET=$40;
  WSM_VIRTIO_STATUS_FAILED=$80;

  WSM_VIRTIO_F_VERSION_1=QWord(1) shl 32;
  WSM_VIRTIO_BLK_F_RO=QWord(1) shl 5;
  WSM_VIRTIO_BLK_F_FLUSH=QWord(1) shl 9;

  { Зсуви у common configuration (VirtIO 1.0, 4.1.4.3). }
  WSM_VCC_DEVICE_FEATURE_SELECT=$00;
  WSM_VCC_DEVICE_FEATURE=$04;
  WSM_VCC_DRIVER_FEATURE_SELECT=$08;
  WSM_VCC_DRIVER_FEATURE=$0C;
  WSM_VCC_NUM_QUEUES=$12;
  WSM_VCC_DEVICE_STATUS=$14;
  WSM_VCC_CONFIG_GENERATION=$15;
  WSM_VCC_QUEUE_SELECT=$16;
  WSM_VCC_QUEUE_SIZE=$18;
  WSM_VCC_QUEUE_ENABLE=$1C;
  WSM_VCC_QUEUE_NOTIFY_OFF=$1E;
  WSM_VCC_QUEUE_DESC=$20;
  WSM_VCC_QUEUE_DRIVER=$28;
  WSM_VCC_QUEUE_DEVICE=$30;

  { PCI command register (dword 0x04, молодша половина). }
  WSM_PCI_COMMAND_OFFSET=$04;
  WSM_PCI_CMD_MEMORY=$0002;
  WSM_PCI_CMD_BUS_MASTER=$0004;
  WSM_PCI_CMD_INTX_DISABLE=$0400;

  WSM_VIRTIO_RESET_SPINS=100000;

type
  TPCIWrite32=function(Context:Pointer; const Bdf:TPCIBdf;
    Offset:Word; Value:LongWord):Boolean; cdecl;
  { Width = 1, 2 або 4 байти; адреса фізична, відображення знає платформа. }
  TMmioRead=function(Context:Pointer; Physical:QWord; Width:Byte;
    var Value:LongWord):Boolean; cdecl;
  TMmioWrite=function(Context:Pointer; Physical:QWord; Width:Byte;
    Value:LongWord):Boolean; cdecl;

  TVirtioBlkPciEnv=record
    Context:Pointer;
    PciRead32:TPCIPortRead32;
    PciWrite32:TPCIWrite32;
    MmioRead:TMmioRead;
    MmioWrite:TMmioWrite;
    Fence:TVirtioFence;
  end;

  TVirtioBlkPciError=(vbpNone,vbpMissingCallback,vbpBadTransport,
    vbpPciRead,vbpPciWrite,vbpPciNotEnabled,vbpMmio,vbpResetTimeout,
    vbpFeaturesRejected,vbpQueueMissing,vbpQueueTooSmall,vbpQueueSizeRefused,
    vbpNotifyOffset,vbpQueueEnableRefused,vbpDriverOkRefused,vbpNeedsReset,
    vbpNotifyWrite,vbpBadQueue,vbpUnsupportedDevice,
    vbpMissingDeviceConfig,vbpDeviceConfigRead,vbpConfigUnstable);

  TVirtioBlkPci=record
    Env:TVirtioBlkPciEnv;
    Transport:TVirtioPciTransport;
    DeviceFeatures:QWord;
    DriverFeatures:QWord;
    NotifyAddress:QWord;
    CapacitySectors:QWord;
    NotifyReady:Boolean;
    PciEnabled:Boolean;
    Status:LongWord;          { остання записана device_status }
    LastError:TVirtioBlkPciError;
  end;
  PVirtioBlkPci=^TVirtioBlkPci;

{ Вмикає memory space і bus mastering, вимикає INTx (драйвер опитує, а не чекає переривань).
  Успіх лише якщо біти справді встановились у зчитаному значенні. }
function WsmVirtioBlkPciBind(var Drv:TVirtioBlkPci; const Env:TVirtioBlkPciEnv;
  const Transport:TVirtioPciTransport; var Error:TVirtioBlkPciError):Boolean;

{ Заповнює платформу для wsm_virtio_blk. Drv має жити стільки ж, скільки пристрій. }
procedure WsmVirtioBlkPciPlatform(var Drv:TVirtioBlkPci;
  const Dma:TDmaPageProof; PollBudget:LongWord; var Platform:TVirtioBlkPlatform);

implementation

function Rd(var D:TVirtioBlkPci; Offset:LongWord; Width:Byte;
  var Value:LongWord):Boolean;
begin
  Value:=0;
  if (Offset+Width)>D.Transport.CommonCfg.Length then begin Rd := False; Exit; end;
  Rd:=D.Env.MmioRead(D.Env.Context,
    D.Transport.CommonCfg.Physical+Offset,Width,Value);
end;

function Wr(var D:TVirtioBlkPci; Offset:LongWord; Width:Byte;
  Value:LongWord):Boolean;
begin
  if (Offset+Width)>D.Transport.CommonCfg.Length then begin Wr := False; Exit; end;
  Wr:=D.Env.MmioWrite(D.Env.Context,
    D.Transport.CommonCfg.Physical+Offset,Width,Value);
  if Wr and (Offset=WSM_VCC_DEVICE_STATUS) then D.Status:=Value and $FF;
end;

{ Фіксує причину відмови. Якщо пристрій уже пройшов скидання, лишаємо йому FAILED
  (VirtIO 3.1.1 п.4/6): так хост бачить, що драйвер здався, а не завис. }
function Bad(var D:TVirtioBlkPci; E:TVirtioBlkPciError):Boolean;
begin
  D.LastError:=E; Bad:=False;
  if (E<>vbpMmio) and (E<>vbpPciNotEnabled) and (D.Status<>0) then
    Wr(D,WSM_VCC_DEVICE_STATUS,1,D.Status or WSM_VIRTIO_STATUS_FAILED);
end;

function EnvComplete(const E:TVirtioBlkPciEnv):Boolean;
begin
  EnvComplete:=Assigned(E.PciRead32) and Assigned(E.PciWrite32) and
    Assigned(E.MmioRead) and Assigned(E.MmioWrite) and Assigned(E.Fence);
end;

function WsmVirtioBlkPciBind(var Drv:TVirtioBlkPci; const Env:TVirtioBlkPciEnv;
  const Transport:TVirtioPciTransport; var Error:TVirtioBlkPciError):Boolean;
var Raw,Want:LongWord;
begin
  FillChar(Drv,SizeOf(Drv),0);
  Drv.Env:=Env; Drv.Transport:=Transport; Error:=vbpNone; WsmVirtioBlkPciBind:=False;
  if not EnvComplete(Env) then begin Error:=vbpMissingCallback; Drv.LastError:=Error; Exit; end;
  if (Transport.CommonCfg.Length<WSM_PCI_COMMON_MIN) or
     (Transport.CommonCfg.Physical=0) or (Transport.NotifyCfg.Physical=0) or
     (Transport.NotifyCfg.Length<2) then
  begin Error:=vbpBadTransport; Drv.LastError:=Error; Exit; end;
  if (Transport.DeviceCfg.Physical=0) or
     (Transport.DeviceCfg.Length<WSM_PCI_DEVICE_CFG_MIN) then
  begin Error:=vbpMissingDeviceConfig; Drv.LastError:=Error; Exit; end;
  if not Env.PciRead32(Env.Context,Transport.Bdf,WSM_PCI_COMMAND_OFFSET,Raw) then
  begin Error:=vbpPciRead; Drv.LastError:=Error; Exit; end;
  { Верхня половина слова це статус із write-1-to-clear: пишемо там нулі. }
  Want:=(Raw and $0000FFFF) or WSM_PCI_CMD_MEMORY or WSM_PCI_CMD_BUS_MASTER or
    WSM_PCI_CMD_INTX_DISABLE;
  if not Env.PciWrite32(Env.Context,Transport.Bdf,WSM_PCI_COMMAND_OFFSET,Want) then
  begin Error:=vbpPciWrite; Drv.LastError:=Error; Exit; end;
  if not Env.PciRead32(Env.Context,Transport.Bdf,WSM_PCI_COMMAND_OFFSET,Raw) then
  begin Error:=vbpPciRead; Drv.LastError:=Error; Exit; end;
  if (Raw and (WSM_PCI_CMD_MEMORY or WSM_PCI_CMD_BUS_MASTER))<>
     (WSM_PCI_CMD_MEMORY or WSM_PCI_CMD_BUS_MASTER) then
  begin Error:=vbpPciNotEnabled; Drv.LastError:=Error; Exit; end;
  Drv.PciEnabled:=True; Drv.LastError:=vbpNone; WsmVirtioBlkPciBind:=True;
end;

function ReadFeatures(var D:TVirtioBlkPci; var F:QWord):Boolean;
var Lo,Hi:LongWord;
begin
  F:=0; ReadFeatures:=False;
  if not Wr(D,WSM_VCC_DEVICE_FEATURE_SELECT,4,0) then Exit;
  if not Rd(D,WSM_VCC_DEVICE_FEATURE,4,Lo) then Exit;
  if not Wr(D,WSM_VCC_DEVICE_FEATURE_SELECT,4,1) then Exit;
  if not Rd(D,WSM_VCC_DEVICE_FEATURE,4,Hi) then Exit;
  F:=(QWord(Hi) shl 32) or QWord(Lo); ReadFeatures:=True;
end;

function WriteFeatures(var D:TVirtioBlkPci; F:QWord):Boolean;
begin
  WriteFeatures:=Wr(D,WSM_VCC_DRIVER_FEATURE_SELECT,4,0) and
    Wr(D,WSM_VCC_DRIVER_FEATURE,4,LongWord(F and $FFFFFFFF)) and
    Wr(D,WSM_VCC_DRIVER_FEATURE_SELECT,4,1) and
    Wr(D,WSM_VCC_DRIVER_FEATURE,4,LongWord(F shr 32));
end;

function ReadDeviceConfigDword(var D:TVirtioBlkPci; Offset:LongWord;
  var Value:LongWord):Boolean;
begin
  Value:=0;
  if Offset>D.Transport.DeviceCfg.Length then begin ReadDeviceConfigDword := False; Exit; end;
  if D.Transport.DeviceCfg.Length-Offset<4 then begin ReadDeviceConfigDword := False; Exit; end;
  if D.Transport.DeviceCfg.Physical>High(QWord)-QWord(Offset) then begin ReadDeviceConfigDword := False; Exit; end;
  ReadDeviceConfigDword:=D.Env.MmioRead(D.Env.Context,
    D.Transport.DeviceCfg.Physical+Offset,4,Value);
end;

function ReadCapacity(var D:TVirtioBlkPci; var Capacity:QWord;
  var Error:TVirtioBlkPciError):Boolean;
var BeforeGen,AfterGen,LowPart,HighPart,I:LongWord;
begin
  Capacity:=0; Error:=vbpDeviceConfigRead; ReadCapacity:=False;
  I:=0;
  while I<8 do
  begin
    if not Rd(D,WSM_VCC_CONFIG_GENERATION,1,BeforeGen) then Exit;
    if not ReadDeviceConfigDword(D,0,LowPart) then Exit;
    if not ReadDeviceConfigDword(D,4,HighPart) then Exit;
    if not Rd(D,WSM_VCC_CONFIG_GENERATION,1,AfterGen) then Exit;
    if BeforeGen=AfterGen then
    begin
      Capacity:=QWord(LowPart) or (QWord(HighPart) shl 32);
      Error:=vbpNone; ReadCapacity:=True; Exit;
    end;
    Inc(I);
  end;
  Error:=vbpConfigUnstable;
end;

function Negotiate(Context:Pointer; var Version1,ReadOnly,
  FlushSupported:Boolean; var CapacitySectors:QWord):Boolean;
var D:PVirtioBlkPci; Status,Back,I:LongWord; Accept:QWord;
  CapacityError:TVirtioBlkPciError;
begin
  Version1:=False; ReadOnly:=False; FlushSupported:=False;
  CapacitySectors:=0; Negotiate:=False;
  if Context=nil then Exit;
  D:=PVirtioBlkPci(Context);
  if not D^.PciEnabled then begin Bad(D^,vbpPciNotEnabled); Exit; end;
  { 3.1.1 п.1-2: скидання, чекаємо нуль. Пристрій повертає 0, коли скидання завершено. }
  if not Wr(D^,WSM_VCC_DEVICE_STATUS,1,0) then begin Bad(D^,vbpMmio); Exit; end;
  I:=0; Status:=$FF;
  while I<WSM_VIRTIO_RESET_SPINS do
  begin
    if not Rd(D^,WSM_VCC_DEVICE_STATUS,1,Status) then begin Bad(D^,vbpMmio); Exit; end;
    if Status=0 then Break;
    Inc(I);
  end;
  if Status<>0 then begin Bad(D^,vbpResetTimeout); Exit; end;
  { п.3-4: ACKNOWLEDGE, DRIVER. }
  Status:=WSM_VIRTIO_STATUS_ACK or WSM_VIRTIO_STATUS_DRIVER;
  if not Wr(D^,WSM_VCC_DEVICE_STATUS,1,Status) then begin Bad(D^,vbpMmio); Exit; end;
  { п.5: біти ознак. }
  if not ReadFeatures(D^,D^.DeviceFeatures) then begin Bad(D^,vbpMmio); Exit; end;
  Version1:=(D^.DeviceFeatures and WSM_VIRTIO_F_VERSION_1)<>0;
  ReadOnly:=(D^.DeviceFeatures and WSM_VIRTIO_BLK_F_RO)<>0;
  FlushSupported:=(D^.DeviceFeatures and WSM_VIRTIO_BLK_F_FLUSH)<>0;
  { Пристрій без VERSION_1 або FLUSH, чи лише для читання, нам непридатний: кажемо йому FAILED
    і повертаємо прапорці, щоб wsm_virtio_blk назвав точну причину. }
  if (not Version1) or ReadOnly or (not FlushSupported) then
  begin
    Bad(D^,vbpUnsupportedDevice);
    Negotiate:=True; Exit;
  end;
  Accept:=0;
  if Version1 then Accept:=Accept or WSM_VIRTIO_F_VERSION_1;
  if FlushSupported then Accept:=Accept or WSM_VIRTIO_BLK_F_FLUSH;
  D^.DriverFeatures:=Accept;
  if not WriteFeatures(D^,Accept) then begin Bad(D^,vbpMmio); Exit; end;
  { п.6-7: FEATURES_OK і перевірка, що пристрій його не скинув. }
  Status:=Status or WSM_VIRTIO_STATUS_FEATURES_OK;
  if not Wr(D^,WSM_VCC_DEVICE_STATUS,1,Status) then begin Bad(D^,vbpMmio); Exit; end;
  if not Rd(D^,WSM_VCC_DEVICE_STATUS,1,Back) then begin Bad(D^,vbpMmio); Exit; end;
  if (Back and WSM_VIRTIO_STATUS_FEATURES_OK)=0 then
  begin
    Wr(D^,WSM_VCC_DEVICE_STATUS,1,Status or WSM_VIRTIO_STATUS_FAILED);
    Bad(D^,vbpFeaturesRejected); Exit;
  end;
  if not ReadCapacity(D^,D^.CapacitySectors,CapacityError) then
  begin Bad(D^,CapacityError); Exit; end;
  CapacitySectors:=D^.CapacitySectors;
  D^.LastError:=vbpNone; Negotiate:=True;
end;

function ConfigureQueue(Context:Pointer; QueueSize:Word;
  DescPhysical,AvailPhysical,UsedPhysical:QWord):Boolean;
var D:PVirtioBlkPci; V,Off:LongWord; NotifyBytes:QWord;
begin
  ConfigureQueue:=False;
  if Context=nil then Exit;
  D:=PVirtioBlkPci(Context);
  if not D^.PciEnabled then begin Bad(D^,vbpPciNotEnabled); Exit; end;
  if QueueSize=0 then begin Bad(D^,vbpBadQueue); Exit; end;
  if not Wr(D^,WSM_VCC_QUEUE_SELECT,2,0) then begin Bad(D^,vbpMmio); Exit; end;
  if not Rd(D^,WSM_VCC_QUEUE_SIZE,2,V) then begin Bad(D^,vbpMmio); Exit; end;
  if V=0 then begin Bad(D^,vbpQueueMissing); Exit; end;
  if V<QueueSize then begin Bad(D^,vbpQueueTooSmall); Exit; end;
  { Після скидання черга мусить бути вимкнена: інакше стан пристрою нам невідомий. }
  if not Rd(D^,WSM_VCC_QUEUE_ENABLE,2,V) then begin Bad(D^,vbpMmio); Exit; end;
  if V<>0 then begin Bad(D^,vbpQueueEnableRefused); Exit; end;
  if not Wr(D^,WSM_VCC_QUEUE_SIZE,2,QueueSize) then begin Bad(D^,vbpMmio); Exit; end;
  if not Rd(D^,WSM_VCC_QUEUE_SIZE,2,V) then begin Bad(D^,vbpMmio); Exit; end;
  if V<>QueueSize then begin Bad(D^,vbpQueueSizeRefused); Exit; end;
  if not (Wr(D^,WSM_VCC_QUEUE_DESC,4,LongWord(DescPhysical and $FFFFFFFF)) and
    Wr(D^,WSM_VCC_QUEUE_DESC+4,4,LongWord(DescPhysical shr 32)) and
    Wr(D^,WSM_VCC_QUEUE_DRIVER,4,LongWord(AvailPhysical and $FFFFFFFF)) and
    Wr(D^,WSM_VCC_QUEUE_DRIVER+4,4,LongWord(AvailPhysical shr 32)) and
    Wr(D^,WSM_VCC_QUEUE_DEVICE,4,LongWord(UsedPhysical and $FFFFFFFF)) and
    Wr(D^,WSM_VCC_QUEUE_DEVICE+4,4,LongWord(UsedPhysical shr 32))) then
  begin Bad(D^,vbpMmio); Exit; end;
  { Адреса сповіщення: notify_base + queue_notify_off * multiplier (4.1.4.4). }
  if not Rd(D^,WSM_VCC_QUEUE_NOTIFY_OFF,2,Off) then begin Bad(D^,vbpMmio); Exit; end;
  NotifyBytes:=QWord(Off)*QWord(D^.Transport.NotifyMultiplier);
  if NotifyBytes+2>QWord(D^.Transport.NotifyCfg.Length) then
  begin Bad(D^,vbpNotifyOffset); Exit; end;
  D^.NotifyAddress:=D^.Transport.NotifyCfg.Physical+NotifyBytes;
  { 16-бітний запис сповіщення вимагає вирівнювання на 2. }
  if (D^.NotifyAddress and 1)<>0 then begin Bad(D^,vbpNotifyOffset); Exit; end;
  if not Wr(D^,WSM_VCC_QUEUE_ENABLE,2,1) then begin Bad(D^,vbpMmio); Exit; end;
  if not Rd(D^,WSM_VCC_QUEUE_ENABLE,2,V) then begin Bad(D^,vbpMmio); Exit; end;
  if V<>1 then begin Bad(D^,vbpQueueEnableRefused); Exit; end;
  { п.8: DRIVER_OK, після чого пристрій ~живий~. }
  if not Rd(D^,WSM_VCC_DEVICE_STATUS,1,V) then begin Bad(D^,vbpMmio); Exit; end;
  V:=V or WSM_VIRTIO_STATUS_DRIVER_OK;
  if not Wr(D^,WSM_VCC_DEVICE_STATUS,1,V) then begin Bad(D^,vbpMmio); Exit; end;
  if not Rd(D^,WSM_VCC_DEVICE_STATUS,1,V) then begin Bad(D^,vbpMmio); Exit; end;
  if (V and (WSM_VIRTIO_STATUS_NEEDS_RESET or WSM_VIRTIO_STATUS_FAILED))<>0 then
  begin Bad(D^,vbpNeedsReset); Exit; end;
  if (V and WSM_VIRTIO_STATUS_DRIVER_OK)=0 then
  begin Bad(D^,vbpDriverOkRefused); Exit; end;
  D^.NotifyReady:=True; D^.LastError:=vbpNone; ConfigureQueue:=True;
end;

function Notify(Context:Pointer; QueueIndex:Word):Boolean;
var D:PVirtioBlkPci;
begin
  Notify:=False;
  if Context=nil then Exit;
  D:=PVirtioBlkPci(Context);
  if (QueueIndex<>0) or not D^.NotifyReady then begin Bad(D^,vbpBadQueue); Exit; end;
  if not D^.Env.MmioWrite(D^.Env.Context,D^.NotifyAddress,2,QueueIndex) then
  begin Bad(D^,vbpNotifyWrite); Exit; end;
  Notify:=True;
end;

procedure Fence(Context:Pointer);
var D:PVirtioBlkPci;
begin
  if Context=nil then Exit;
  D:=PVirtioBlkPci(Context);
  if Assigned(D^.Env.Fence) then D^.Env.Fence(D^.Env.Context);
end;

procedure WsmVirtioBlkPciPlatform(var Drv:TVirtioBlkPci;
  const Dma:TDmaPageProof; PollBudget:LongWord; var Platform:TVirtioBlkPlatform);
begin
  FillChar(Platform,SizeOf(Platform),0);
  Platform.Context:=@Drv;
  Platform.DmaProof:=Dma;
  Platform.QueueSize:=WSM_VIRTIO_QUEUE_SIZE;
  Platform.PollBudget:=PollBudget;
  Platform.Negotiate:=@Negotiate;
  Platform.ConfigureQueue:=@ConfigureQueue;
  Platform.Notify:=@Notify;
  Platform.Fence:=@Fence;
end;

end.
