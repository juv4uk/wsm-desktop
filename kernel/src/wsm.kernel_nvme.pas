{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: ядро шукає контролер NVMe (клас PCI 01:08:02) і описує його.

  Орієнтація на залізо: пошук за КЛАСОМ, а не за вендором; межі черг, крок дверних дзвінків,
  версію й набір команд контролер оголошує сам у регістрах CAP і VS.

  Два режими, вибір за ознакою гіпервізора в CPUID (як у AHCI):
    inventory  (фізична машина): ЛИШЕ читання регістрів керування. Контролер не вимикається й
               не перенастроюється (його може використовувати прошивка), PCI-команда не
               змінюється, жодна команда не відправляється. Якщо область пам'яті контролера
               вимкнена в PCI (MSE = 0), проба пропускається, а не вмикає її.
    active     (віртуальна машина): вмикає пам'ять і керування шиною PCI, вимикає контролер,
               ставить власні черги, робить Identify, створює пару I/O-черг і читає сектор 0.
               Лише читання; наприкінці черги видаляються, контролер лишається вимкненим.
  Запису на носій у цьому коді немає взагалі.

  Маркери для приймальні (COM1):
    WSM-K6 NVME mode=inventory reason=physical | mode=active reason=hypervisor
    WSM-K6 NVME found pci=BB:DD.F bar=0x... vs=0x... mqes=N dstrd=N to=N css=B page4k=B en=B rdy=B cfs=B controllers=N readonly=1
    WSM-K6 NVME IDENTIFY=PASS nsid=N sectors=N model=...   (серійний номер не друкується)
    WSM-K6 NVME IDENTIFY=FAIL err=N status=N
    WSM-K6 NVME READ=PASS | READ=FAIL err=N status=N
    WSM-K6 NVME FRAME=PASS len=N text=... | FRAME=NONE err=N
    WSM-K6 NVME CLOSE=PASS
    WSM-K6 NVME status=done read=N | absent | skip reason=... | fail stage=... err=N
}
unit wsm.kernel_nvme;

{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm_block_info;

procedure WsmKernelNvmeProbe(BootInfo: Pointer); cdecl;

implementation

uses
  wsm.serial,
  wsm.cpu,
  wsm.pci,
  wsm_block,
  wsm_disk_list,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_nvme,
  wsm_pci_mech1,
  wsm_virtio_pci,
  wsm.kernel_hw;

const
  PollBudget = 200000000;     { опитувань до таймауту, як у virtio-blk: бюджет лічить
                                опитування, а не час, тож на завантаженому хості 20 млн
                                спливали раніше, ніж QEMU завершував команду }
  MaxListed = 64;

var
  Devices: array[0..MaxListed - 1] of TWsmPciDevice;
  { Шість сторінок арени й запас на вирівнювання. }
  Arena: array[0..(WSM_NVME_DMA_PAGES + 1) * 4096 - 1] of Byte;
  Ctrl: TNvmeCtrl;
  Disk: TNvmeDisk;
  SavedPage: PByte = nil;
  SavedPhys: QWord = 0;
  NamePrefix: ShortString = '';

procedure SayHex64(V: QWord);
begin
  SayHex(LongWord(V shr 32), 8);
  SayHex(LongWord(V and $FFFFFFFF), 8);
end;

{ Друкує чужий запис завершення, якщо відмова саме neBadCompletion.
  Без цього в лозі видно лише err=14 status=0 і неможливо назвати, чиє
  завершення сіло в чергу: CID, SQID і сирі DW2/DW3 лишалися невидимими.
  Нічого не змінює в рішенні драйвера — це тільки діагностика. }
procedure SayBadCompletion(const D: TNvmeDisk; Err: TNvmeError);
begin
  if Err <> neBadCompletion then
    Exit;
  Say(' badcid=');
  SayHex(D.BadCid, 4);
  Say(' badsqid=');
  SayHex(D.BadSqid, 4);
  Say(' wantcid=');
  SayHex(D.BadWantedCid, 4);
  Say(' wantsqid=');
  SayHex(D.BadWantedSqid, 4);
  Say(' dw2=');
  SayHex(D.BadDw2, 8);
  Say(' dw3=');
  SayHex(D.BadDw3, 8);
end;

{ Прибрані на межі сесії записи завершень: назвати їх треба в лозі, бо саме
  вони раніше валили приймання без сліду (err=14 status=0). Мовчить, коли
  черга починалася з чистого аркуша — тоді говорити нічого. }
procedure SayStaleCq(const D: TNvmeDisk);
begin
  if D.StaleCq = 0 then
    Exit;
  Say(' stalecq=');
  SayDec(D.StaleCq);
  Say(' staledw3=');
  SayHex(D.StaleDw3, 8);
end;

procedure SayBdf(Bus, Dev, Func: Byte);
begin
  SayHex(Bus, 2);
  PutC(':');
  SayHex(Dev, 2);
  PutC('.');
  SayHex(Func, 1);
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

procedure SayModel(const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    PutC(S[I]);
end;

function IsVirtual: Boolean;
var
  Info: TWsmCpuInfo;
begin
  WsmCpuDetect(Info);
  Result := (Info.Features and WSM_CPU_HYPERVISOR) <> 0;
end;

function ConfigRead(const D: TWsmPciDevice; Offset: LongWord): LongWord;
begin
  Result := WsmPciPortRead32(D.Bus, D.Dev, D.Func, Offset);
end;

{ Шість сторінок арени, кожна доведена обходом таблиць із CR3, і суцільні за фізичними
  адресами: драйвер рахує адреси сторінок від першої. }
function ProveArena(out ArenaPage: PByte; out Phys: QWord; out Err: TDmaError): Boolean;
var
  I: LongInt;
  Proof: TDmaPageProof;
  First: QWord;
begin
  Result := False;
  Phys := 0;
  ArenaPage := WsmHwAlignedPage(@Arena[0]);
  First := 0;
  for I := 0 to WSM_NVME_DMA_PAGES - 1 do
  begin
    if not WsmDmaX86ProveSinglePage(Hw.DmaMap, ArenaPage + I * 4096, Proof, Err) then
      Exit;
    if I = 0 then
      First := Proof.PhysicalBase
    else if Proof.PhysicalBase <> First + QWord(I) * 4096 then
    begin
      Err := deNonContiguous;
      Exit;
    end;
  end;
  Phys := First;
  Result := True;
end;

{ Вікно ~Диски~: контролер відкривається на кожне читання й закривається, як у пробі. }
function DiskRead(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
var
  Err: TNvmeError;
begin
  Result := False;
  if SavedPage = nil then
    Exit;
  if not WsmNvmeOpen(Ctrl, SavedPage, SavedPhys, PollBudget, Disk, Err) then
  begin
    { Запізніле завершення попередньої сесії сідає вже в нову чергу з новою
      фазою: QEMU 8.2 не скасовує вже відправлені запити при скиданні
      контролера. Відкриття тоді падає neBadCompletion, хоч пристрій справний,
      і вікно показує «байтів нема» замість даних. Невдала спроба сама прибрала
      чужий запис із голови черги, тож одна повторна спроба відкриває сесію на
      чистій черзі. Якщо не вдалася й вона — це вже справжня відмова, і її
      видно в лозі без прикрас. }
    if Err = neBadCompletion then
    begin
      Say('WSM-K6 NVME REOPEN stale=1');
      Say(#10);
      WsmNvmeClose(Disk);
      if not WsmNvmeOpen(Ctrl, SavedPage, SavedPhys, PollBudget, Disk, Err) then
      begin
        Say('WSM-K6 NVME DISKREAD open=FAIL err=');
        SayDec(Ord(Err));
        Say(' status=');
        SayDec(Disk.LastStatus);
        SayBadCompletion(Disk, Err);
        Say(#10);
        Exit;
      end;
    end
    else
    begin
      Say('WSM-K6 NVME DISKREAD open=FAIL err=');
      SayDec(Ord(Err));
      Say(' status=');
      SayDec(Disk.LastStatus);
      SayBadCompletion(Disk, Err);
      Say(#10);
      Exit;
    end;
  end;
  if Disk.StaleCq > 0 then
  begin
    { Черга починалася не з чистого аркуша: назвімо це в лозі, щоб наступний
      розбір не починався з err=14 без сліду. }
    Say('WSM-K6 NVME REOPEN ok=1');
    SayStaleCq(Disk);
    Say(#10);
  end;
  Result := WsmNvmeReadSector(Disk, Lba, Buffer, Err);
  if not Result then
  begin
    Say('WSM-K6 NVME DISKREAD read=FAIL err=');
    SayDec(Ord(Err));
    Say(' status=');
    SayDec(Disk.LastStatus);
    { Той самий розбір чужого запису, що й при відкритті: без нього
      черговий err=14 у лозі знову не назве ні CID, ні SQID. }
    SayBadCompletion(Disk, Err);
    Say(#10);
  end;
  WsmNvmeClose(Disk);
end;

procedure RunActive;
var
  ArenaPage: PByte;
  ArenaPhys: QWord;
  DErr: TDmaError;
  Err: TNvmeError;
  Raw: TBlockBuffer;
  Payload: TBlockPayload;
  Len: LongWord;
  BErr: TBlockError;
  Dev: TBlockDevice;
begin
  if not ProveArena(ArenaPage, ArenaPhys, DErr) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=dma err=');
    SayDec(Ord(DErr));
    Say(#10);
    Exit;
  end;
  SavedPage := ArenaPage;
  SavedPhys := ArenaPhys;
  { Дверні дзвінки лежать за $1000: відображаємо стільки, скільки каже CAP.DSTRD. }
  if not WsmHwEnsureMapped(@Hw, Ctrl.Base, WsmNvmeMapBytes(Ctrl)) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=map-doorbells err=1'#10);
    Exit;
  end;
  if not WsmNvmeOpen(Ctrl, ArenaPage, ArenaPhys, PollBudget, Disk, Err) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME IDENTIFY=FAIL err=');
    SayDec(Ord(Err));
    Say(' status=');
    SayDec(Disk.LastStatus);
    SayBadCompletion(Disk, Err);
    Say(#10);
    Exit;
  end;
  Say('WSM-K6 NVME IDENTIFY=PASS nsid=');
  SayDec(Disk.NsId);
  Say(' sectors=');
  SayDec(Disk.Sectors);
  Say(' model=');
  SayModel(Disk.Model);
  SayStaleCq(Disk);
  Say(#10);
  FillChar(Raw, SizeOf(Raw), 0);
  if not WsmNvmeReadSector(Disk, 0, Raw, Err) then
  begin
    Say('WSM-K6 NVME READ=FAIL err=');
    SayDec(Ord(Err));
    Say(' status=');
    SayDec(Disk.LastStatus);
    Say(#10);
    WsmNvmeClose(Disk);
    Exit;
  end;
  Say('WSM-K6 NVME READ=PASS'#10);
  WsmNvmeInfo.ReadOk := True;
  WsmDiskAdd(NamePrefix, Disk.Sectors, @DiskRead, 0);
  WsmNvmeAsBlockDevice(Disk, Dev);
  if not WsmBlockRead(Dev, 0, Payload, Len, BErr) then
  begin
    Say('WSM-K6 NVME FRAME=NONE err=');
    SayDec(Ord(BErr));
    Say(#10);
  end
  else
  begin
    Say('WSM-K6 NVME FRAME=PASS len=');
    SayDec(Len);
    Say(' text=');
    SayText(Payload, Len);
    Say(#10);
  end;
  WsmNvmeClose(Disk);
  Say('WSM-K6 NVME CLOSE=PASS'#10);
end;

procedure WsmKernelNvmeProbe(BootInfo: Pointer); cdecl;
var
  Reason: PAnsiChar;
  Stored, Total, I, Found, First: LongInt;
  D: TWsmPciDevice;
  Bar, BarHi, Cmd: LongWord;
  Bar0: QWord;
  Env: TNvmeEnv;
  Err: TNvmeError;
  Virt: Boolean;
begin
  WsmNvmeInfoReset;
  WsmNvmeInfo.State := bpsSkipped;
  Reason := WsmHwSetup(BootInfo);
  if Reason <> nil then
  begin
    Say('WSM-K6 NVME status=skip reason=');
    Say(Reason);
    Say(#10);
    Exit;
  end;

  WsmPciEnumerate(@WsmPciPortRead32, Devices, Stored, Total);
  Found := 0;
  First := -1;
  for I := 0 to Stored - 1 do
    if (Devices[I].ClassCode = $01) and (Devices[I].SubClass = $08) and
      (Devices[I].ProgIf = $02) then
    begin
      if First < 0 then
        First := I;
      Inc(Found);
    end;
  if First < 0 then
  begin
    WsmNvmeInfo.State := bpsAbsent;
    Say('WSM-K6 NVME status=absent'#10);
    Exit;
  end;
  D := Devices[First];
  WsmNvmeInfo.Bus := D.Bus;
  WsmNvmeInfo.Dev := D.Dev;
  WsmNvmeInfo.Func := D.Func;

  { BAR0 це регістри керування. Лише читаємо конфігурацію: розмір BAR не вимірюємо (це запис). }
  Bar := ConfigRead(D, $10);
  if (Bar and 1) <> 0 then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=bar err=1'#10);
    Exit;
  end;
  Bar0 := Bar and $FFFFFFF0;
  case (Bar shr 1) and 3 of
    0: ;
    2:
      begin
        BarHi := ConfigRead(D, $14);
        Bar0 := Bar0 or (QWord(BarHi) shl 32);
      end;
  else
    begin
      WsmNvmeInfo.State := bpsFailed;
      Say('WSM-K6 NVME status=fail stage=bar err=2'#10);
      Exit;
    end;
  end;
  if Bar0 = 0 then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=bar err=3'#10);
    Exit;
  end;

  NamePrefix := 'NVMe ' + WsmHwBdfName(D.Bus, D.Dev, D.Func);
  Virt := IsVirtual;
  Say('WSM-K6 NVME mode=');
  if Virt then
    Say('active reason=hypervisor'#10)
  else
    Say('inventory reason=physical'#10);

  Cmd := ConfigRead(D, $04);
  if (not Virt) and ((Cmd and $02) = 0) then
  begin
    { Область пам'яті контролера вимкнена. Читати за адресою BAR не можна, вмикати теж. }
    WsmNvmeInfo.State := bpsSkipped;
    Say('WSM-K6 NVME status=skip reason=memory-space-disabled'#10);
    Exit;
  end;
  if Virt and (not WsmHwEnablePci(D.Bus, D.Dev, D.Func)) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=pci-enable err=1'#10);
    Exit;
  end;

  if not WsmHwEnsureMapped(@Hw, Bar0, WSM_NVME_REG_BYTES) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=map err=1'#10);
    Exit;
  end;
  Env.Context := @Hw;
  Env.MmioRead := @WsmHwMmioRead;
  Env.MmioWrite := @WsmHwMmioWrite;
  Env.Fence := @WsmHwFence;
  if not WsmNvmeInventory(Ctrl, Env, Bar0, Err) then
  begin
    WsmNvmeInfo.State := bpsFailed;
    Say('WSM-K6 NVME status=fail stage=inventory err=');
    SayDec(Ord(Err));
    Say(#10);
    Exit;
  end;
  Say('WSM-K6 NVME found pci=');
  SayBdf(D.Bus, D.Dev, D.Func);
  Say(' bar=0x');
  SayHex64(Bar0);
  Say(' vs=0x');
  SayHex(Ctrl.Vs, 8);
  Say(' mqes=');
  SayDec(Ctrl.Mqes);
  Say(' dstrd=');
  SayDec(Ctrl.Dstrd);
  Say(' to=');
  SayDec(Ctrl.TimeoutUnits);
  Say(' css=');
  SayDec(Ord(Ctrl.NvmCss));
  Say(' page4k=');
  SayDec(Ord(Ctrl.Page4K));
  Say(' en=');
  SayDec(Ord(Ctrl.Enabled));
  Say(' rdy=');
  SayDec(Ord(Ctrl.Ready));
  Say(' cfs=');
  SayDec(Ord(Ctrl.Fatal));
  Say(' controllers=');
  SayDec(Found);
  Say(' readonly=1'#10);
  WsmNvmeInfo.State := bpsReady;
  WsmNvmeInfo.Inventory := not Virt;
  WsmNvmeInfo.VsMajor := Byte(Ctrl.Vs shr 16);
  WsmNvmeInfo.VsMinor := Byte(Ctrl.Vs shr 8);
  if Virt then
    RunActive;
  Say('WSM-K6 NVME status=done read=');
  SayDec(Ord(WsmNvmeInfo.ReadOk));
  Say(#10);
end;

end.
