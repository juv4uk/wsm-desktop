{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: ядро шука╓ контролер AHCI (клас PCI 01:06:01) ╕ опису╓ SATA-диски за ним.

  Ор╕╓нтац╕я на зал╕зо: пошук за КЛАСОМ, а не за вендором; усе ╕нше (порти, слоти,
  64-б╕тн╕ адреси) контролер оголошу╓ сам у сво╖х рег╕страх.

  Два режими, виб╕р за ознакою г╕перв╕зора в CPUID:
    inventory  (ф╕зична машина): ЛИШЕ читання. Н╕чого не вмика╓ться, PCI-команда не
               зм╕ню╓ться, жодна команда диску не вида╓ться. Якщо область пам'ят╕
               контролера вимкнена в PCI (MSE = 0), проба пропуска╓ться, а не вмика╓ ╖╖.
    active     (в╕ртуальна машина): вмика╓ пам'ять ╕ керування шиною PCI, за потреби AE,
               ╕ для кожного SATA-порту викону╓ IDENTIFY та чита╓ сектор 0. Лише читання.
  Запису на диск у цьому код╕ нема╓ взагал╕.

  Маркери для приймальн╕ (COM1):
    WSM-K6 AHCI found pci=BB:DD.F abar=0x... vs=0x... ports=N slots=N s64=B ae=B sata=N readonly=1
    WSM-K6 AHCI mode=inventory|active reason=physical|hypervisor
    WSM-K6 AHCI port=N det=D ipm=I sig=0x... kind=sata|atapi|other|none
    WSM-K6 AHCI port=N IDENTIFY=PASS sectors=N model=...      (лише active)
    WSM-K6 AHCI port=N READ=PASS | READ=FAIL err=N
    WSM-K6 AHCI port=N FRAME=PASS len=N text=... | FRAME=NONE err=N
    WSM-K6 AHCI status=absent | skip reason=... | fail stage=... err=N | done disks=N read=N
}
unit wsm.kernel_ahci;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm_block_info;

procedure WsmKernelAhciProbe(BootInfo: Pointer); cdecl;

implementation

uses
  wsm.serial,
  wsm.cpu,
  wsm.pci,
  wsm_block,
  wsm_disk_list,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_ahci,
  wsm_pci_mech1,
  wsm_virtio_pci,
  wsm.kernel_hw;

const
  PollBudget = 20000000;      { опитувань рег╕стра до таймауту; сотн╕ мс у г╕ршому раз╕ }
  MaxListed = 64;

var
  Devices: array[0..MaxListed - 1] of TWsmPciDevice;
  Arena: array[0..2 * 4096 - 1] of Byte;
  Hba: TAhciHba;
  Disk: TAhciDisk;
  { Те, що потр╕бне, щоб в╕дкрити порт знову, коли в╕кно ~Диски~ просить сектор. }
  SavedPage: PByte = nil;
  SavedPhys: QWord = 0;
  NamePrefix: ShortString = '';

procedure SayHex64(V: QWord);
begin
  SayHex(LongWord(V shr 32), 8);
  SayHex(LongWord(V and $FFFFFFFF), 8);
end;

procedure SayBdf(Bus, Dev, Func: Byte);
begin
  SayHex(Bus, 2);
  PutC(':');
  SayHex(Dev, 2);
  PutC('.');
  SayHex(Func, 1);
end;

procedure SayPort(N: LongWord);
begin
  Say('WSM-K6 AHCI port=');
  SayDec(N);
  PutC(' ');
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

procedure KindName(K: TAhciPortKind);
begin
  case K of
    apkSata: Say('sata');
    apkAtapi: Say('atapi');
    apkOther: Say('other');
  else
    Say('none');
  end;
end;

procedure ReportPorts;
var
  I: LongWord;
begin
  for I := 0 to WSM_AHCI_MAX_PORTS - 1 do
    if Hba.Ports[I].Implemented then
    begin
      SayPort(I);
      Say('det=');
      SayDec(Hba.Ports[I].Det);
      Say(' ipm=');
      SayDec(Hba.Ports[I].Ipm);
      Say(' sig=0x');
      SayHex(Hba.Ports[I].Sig, 8);
      Say(' kind=');
      KindName(Hba.Ports[I].Kind);
      Say(#10);
    end;
end;

procedure SayModel(const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    PutC(S[I]);
end;

{ В╕кно ~Диски~: порт в╕дкрива╓ться на кожне читання й закрива╓ться, як у проб╕. }
function DiskRead(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
var
  Err: TAhciError;
begin
  Result := False;
  if SavedPage = nil then
    Exit;
  if not WsmAhciPortOpen(Hba, LongWord(Context), SavedPage, SavedPhys, PollBudget, Disk, Err) then
    Exit;
  Result := WsmAhciReadSector(Disk, Lba, Buffer, Err);
  WsmAhciPortClose(Disk);
end;

{ Один порт: IDENTIFY, сектор 0, перев╕рка кадру WSMB. Лише читання. }
procedure ReadPort(Port: LongWord; ArenaPage: PByte; ArenaPhys: QWord);
var
  Err: TAhciError;
  Raw: TBlockBuffer;
  Payload: TBlockPayload;
  Len: LongWord;
  BErr: TBlockError;
  Dev: TBlockDevice;
begin
  if not WsmAhciPortOpen(Hba, Port, ArenaPage, ArenaPhys, PollBudget, Disk, Err) then
  begin
    SayPort(Port);
    Say('IDENTIFY=FAIL err=');
    SayDec(Ord(Err));
    Say(#10);
    Exit;
  end;
  SayPort(Port);
  Say('IDENTIFY=PASS sectors=');
  SayDec(Disk.Sectors);
  Say(' model=');
  SayModel(Disk.Model);
  Say(#10);
  FillChar(Raw, SizeOf(Raw), 0);
  if not WsmAhciReadSector(Disk, 0, Raw, Err) then
  begin
    SayPort(Port);
    Say('READ=FAIL err=');
    SayDec(Ord(Err));
    Say(#10);
    WsmAhciPortClose(Disk);
    Exit;
  end;
  SayPort(Port);
  Say('READ=PASS'#10);
  Inc(WsmAhciInfo.ReadOk);
  WsmDiskAdd(NamePrefix + ' порт ' + WsmHwDecName(Port), Disk.Sectors, @DiskRead, Port);
  WsmAhciAsBlockDevice(Disk, Dev);
  if not WsmBlockRead(Dev, 0, Payload, Len, BErr) then
  begin
    SayPort(Port);
    Say('FRAME=NONE err=');
    SayDec(Ord(BErr));
    Say(#10);
  end
  else
  begin
    SayPort(Port);
    Say('FRAME=PASS len=');
    SayDec(Len);
    Say(' text=');
    SayText(Payload, Len);
    Say(#10);
  end;
  WsmAhciPortClose(Disk);
end;

procedure RunActive(const D: TWsmPciDevice);
var
  ArenaPage: PByte;
  Proof: TDmaPageProof;
  DErr: TDmaError;
  AErr: TAhciError;
  I: LongWord;
begin
  { Стор╕нка DMA, доведена обходом таблиць ╕з CR3: ф╕зична адреса не вгаду╓ться. }
  ArenaPage := WsmHwAlignedPage(@Arena[0]);
  if not WsmDmaX86ProveSinglePage(Hw.DmaMap, ArenaPage, Proof, DErr) then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=dma err=');
    SayDec(Ord(DErr));
    Say(#10);
    Exit;
  end;
  SavedPage := ArenaPage;
  SavedPhys := Proof.PhysicalBase;
  if not WsmAhciEnableAhci(Hba, AErr) then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=enable-ahci err=');
    SayDec(Ord(AErr));
    Say(#10);
    Exit;
  end;
  for I := 0 to WSM_AHCI_MAX_PORTS - 1 do
    if (Hba.Ports[I].Kind = apkSata) and (Hba.Ports[I].Ipm = 1) then
      ReadPort(I, ArenaPage, Proof.PhysicalBase);
end;

procedure WsmKernelAhciProbe(BootInfo: Pointer); cdecl;
var
  Reason: PAnsiChar;
  Stored, Total, I, Found, First: LongInt;
  D: TWsmPciDevice;
  Bar, BarHi, Cmd: LongWord;
  Abar: QWord;
  Env: TAhciEnv;
  Err: TAhciError;
  Virt: Boolean;
begin
  WsmAhciInfoReset;
  WsmAhciInfo.State := bpsSkipped;
  Reason := WsmHwSetup(BootInfo);
  if Reason <> nil then
  begin
    Say('WSM-K6 AHCI status=skip reason=');
    Say(Reason);
    Say(#10);
    Exit;
  end;

  WsmPciEnumerate(@WsmPciPortRead32, Devices, Stored, Total);
  Found := 0;
  First := -1;
  for I := 0 to Stored - 1 do
    if (Devices[I].ClassCode = $01) and (Devices[I].SubClass = $06) and
      (Devices[I].ProgIf = $01) then
    begin
      if First < 0 then
        First := I;
      Inc(Found);
    end;
  if First < 0 then
  begin
    WsmAhciInfo.State := bpsAbsent;
    Say('WSM-K6 AHCI status=absent'#10);
    Exit;
  end;
  D := Devices[First];
  WsmAhciInfo.Bus := D.Bus;
  WsmAhciInfo.Dev := D.Dev;
  WsmAhciInfo.Func := D.Func;

  { ABAR це BAR5. Лише чита╓мо конф╕гурац╕ю: розм╕р BAR не вим╕рю╓мо (це запис). }
  Bar := ConfigRead(D, $24);
  if (Bar and 1) <> 0 then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=bar err=1'#10);
    Exit;
  end;
  Abar := Bar and $FFFFFFF0;
  case (Bar shr 1) and 3 of
    0: ;
    2:
      begin
        BarHi := ConfigRead(D, $28);
        Abar := Abar or (QWord(BarHi) shl 32);
      end;
  else
    begin
      WsmAhciInfo.State := bpsFailed;
      Say('WSM-K6 AHCI status=fail stage=bar err=2'#10);
      Exit;
    end;
  end;
  if Abar = 0 then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=bar err=3'#10);
    Exit;
  end;

  NamePrefix := 'SATA ' + WsmHwBdfName(D.Bus, D.Dev, D.Func);
  Virt := IsVirtual;
  Say('WSM-K6 AHCI mode=');
  if Virt then
    Say('active reason=hypervisor'#10)
  else
    Say('inventory reason=physical'#10);

  Cmd := ConfigRead(D, $04);
  if (not Virt) and ((Cmd and $02) = 0) then
  begin
    { Область пам'ят╕ контролера вимкнена. Читати за адресою BAR не можна, вмикати теж. }
    WsmAhciInfo.State := bpsSkipped;
    Say('WSM-K6 AHCI status=skip reason=memory-space-disabled'#10);
    Exit;
  end;
  if Virt and (not WsmHwEnablePci(D.Bus, D.Dev, D.Func)) then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=pci-enable err=1'#10);
    Exit;
  end;

  if not WsmHwEnsureMapped(@Hw, Abar, WSM_AHCI_HBA_BYTES) then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=map err=1'#10);
    Exit;
  end;
  Env.Context := @Hw;
  Env.MmioRead := @WsmHwMmioRead;
  Env.MmioWrite := @WsmHwMmioWrite;
  Env.Fence := @WsmHwFence;
  if not WsmAhciInventory(Hba, Env, Abar, Err) then
  begin
    WsmAhciInfo.State := bpsFailed;
    Say('WSM-K6 AHCI status=fail stage=inventory err=');
    SayDec(Ord(Err));
    Say(#10);
    Exit;
  end;
  Say('WSM-K6 AHCI found pci=');
  SayBdf(D.Bus, D.Dev, D.Func);
  Say(' abar=0x');
  SayHex64(Abar);
  Say(' vs=0x');
  SayHex(Hba.Vs, 8);
  Say(' ports=');
  SayDec(Hba.PortLimit);
  Say(' slots=');
  SayDec(Hba.SlotCount);
  Say(' s64=');
  SayDec(Ord(Hba.Addr64));
  Say(' ae=');
  SayDec(Ord(Hba.AhciEnabled));
  Say(' sata=');
  SayDec(Hba.SataCount);
  Say(' controllers=');
  SayDec(Found);
  Say(' readonly=1'#10);
  ReportPorts;
  WsmAhciInfo.State := bpsReady;
  WsmAhciInfo.Inventory := not Virt;
  WsmAhciInfo.SataDisks := Byte(Hba.SataCount);
  WsmAhciInfo.Ports := Byte(Hba.PortLimit);
  if Virt then
    RunActive(D);
  Say('WSM-K6 AHCI status=done disks=');
  SayDec(Hba.SataCount);
  Say(' read=');
  SayDec(WsmAhciInfo.ReadOk);
  Say(#10);
end;

end.
