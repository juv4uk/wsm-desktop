{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 (#1329): USB-клавіатура й миша через xHCI у ядрі.

  Запускається лише під гіпервізором. На фізичній машині контролер не чіпається:
  скидання, DMA і дзвінки на реальному залізі потребують окремого рішення
  власника (там же ще потрібне передавання керування від BIOS).

  Опитування висить на гачку wsm.kernel_input: таймер будить головний цикл
  щомілісекунди, і порожнє кільце подій коштує одного читання пам'яті.
}
{$mode objfpc}{$J-}{$CODEPAGE UTF8}
unit wsm.kernel_xhci_hid;

interface

uses
  wsm_pci_mech1,
  wsm_xhci;

{ Піднімає оглянутий контролер. PciBus/Dev/Func це його адреса на шині. }
procedure WsmKernelXhciHidStart(PciBus, PciDev, PciFunc: Byte;
  const Controller: TXhciController);

implementation

uses
  wsm.cpu,
  wsm.input,
  wsm.kernel_hw,
  wsm.kernel_input,
  wsm.serial,
  wsm.usb_hid,
  wsm.usb_hid_input,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_xhci_hid;

const
  PollBudget = 2000000;    { опитувань до таймауту однієї операції }
  ReportsPerPoll = 16;

var
  { Сторінки драйвера й запас на вирівнювання. }
  Arena: array[0..(XhciHidPages + 1) * 4096 - 1] of Byte;
  Hid: TXhciHid;
  SaidKeyboard: Boolean = False;
  SaidMouse: Boolean = False;
  SaidErrors: LongInt = 0;

procedure SayKind(Kind: Byte);
begin
  if Kind = XhciKindKeyboard then
    Say('keyboard')
  else
    Say('mouse');
end;

procedure Poll;
var
  Report: TXhciReport;
  Keyboard: TWsmHidKeyboardReport;
  Mouse: TWsmHidMouseReport;
  N: LongInt;
begin
  N := 0;
  while (N < ReportsPerPoll) and WsmXhciHidPoll(Hid, Report) do
  begin
    Inc(N);
    if Report.Kind = XhciKindKeyboard then
    begin
      Move(Report.Data[0], Keyboard, SizeOf(Keyboard));
      WsmHidInputKeyboard(Keyboard, Report.Length);
      if not SaidKeyboard then
        Say('WSM-K6 USB REPORT kind=keyboard'#10);
      SaidKeyboard := True;
    end
    else
    begin
      Move(Report.Data[0], Mouse, SizeOf(Mouse));
      WsmHidInputMouse(Mouse, Report.Length);
      if not SaidMouse then
        Say('WSM-K6 USB REPORT kind=mouse'#10);
      SaidMouse := True;
    end;
  end;
  if Hid.TransferErrors > SaidErrors then
  begin
    SaidErrors := Hid.TransferErrors;
    Say('WSM-K6 USB TRANSFER=FAIL code=');
    SayDec(Hid.LastCompletion);
    Say(#10);
  end;
end;

{ Кожна сторінка доводиться окремо: суцільність драйверу не потрібна. }
function ProvePages(out Pages: TXhciPages; out Error: TDmaError): Boolean;
var
  I: LongInt;
  Proof: TDmaPageProof;
  Page: PByte;
begin
  Page := WsmHwAlignedPage(@Arena[0]);
  for I := 0 to XhciHidPages - 1 do
  begin
    if not WsmDmaX86ProveSinglePage(Hw.DmaMap, Page, Proof, Error) then
      Exit(False);
    Pages[I].Virt := Page;
    Pages[I].Phys := Proof.PhysicalBase;
    Inc(Page, 4096);
  end;
  Result := True;
end;

procedure WsmKernelXhciHidStart(PciBus, PciDev, PciFunc: Byte;
  const Controller: TXhciController);
var
  Cpu: TWsmCpuInfo;
  Env: TXhciHidEnv;
  Pages: TXhciPages;
  Error: TDmaError;
  I: LongInt;
begin
  WsmCpuDetect(Cpu);
  if (Cpu.Features and WSM_CPU_HYPERVISOR) = 0 then
  begin
    Say('WSM-K6 XHCI ACTIVE=SKIP reason=physical'#10);
    Exit;
  end;
  if not ProvePages(Pages, Error) then
  begin
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=dma err=');
    SayDec(Ord(Error));
    Say(#10);
    Exit;
  end;
  if not WsmHwEnsureMapped(@Hw, Controller.Base, WsmXhciHidMapBytes(Controller)) then
  begin
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=map'#10);
    Exit;
  end;
  if not WsmHwEnablePci(PciBus, PciDev, PciFunc) then
  begin
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=pci'#10);
    Exit;
  end;

  FillChar(Env, SizeOf(Env), 0);
  Env.Context := @Hw;
  Env.MmioRead := @WsmHwMmioRead;
  Env.MmioWrite := @WsmHwMmioWrite;
  Env.Fence := @WsmHwFence;
  Env.PollBudget := PollBudget;

  if not WsmXhciHidStart(Hid, Env, Controller, Pages) then
  begin
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=start err=');
    SayDec(Ord(Hid.LastError));
    Say(' code=');
    SayDec(Hid.LastCompletion);
    Say(#10);
    Exit;
  end;

  for I := 0 to Hid.DeviceCount - 1 do
  begin
    Say('WSM-K6 USB DEVICE port=');
    SayDec(Hid.Devices[I].Port);
    Say(' speed=');
    SayDec(Hid.Devices[I].Speed);
    Say(' slot=');
    SayDec(Hid.Devices[I].Slot);
    Say(' kind=');
    SayKind(Hid.Devices[I].Kind);
    Say(#10);
  end;
  Say('WSM-K6 XHCI ACTIVE=PASS devices=');
  SayDec(Hid.DeviceCount);
  Say(' skipped=');
  SayDec(Hid.Skipped);
  Say(' portfail=');
  SayDec(Hid.PortFailures);
  if Hid.PortFailures > 0 then
  begin
    Say(' err=');
    SayDec(Ord(Hid.LastError));
    Say(' code=');
    SayDec(Hid.LastCompletion);
  end;
  Say(#10);

  if Hid.DeviceCount > 0 then
  begin
    WsmHidInputReset;
    WsmKernelInputUsbPoll := @Poll;
  end;
end;

end.
