{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 (#1329): USB-клавіатура й миша через xHCI у ядрі.

  Звичайна збірка запускає драйвер лише під гіпервізором: на фізичній машині
  контролер тільки оглядається. Пробна збірка (-dWSM_USB_PHYSICAL, рішення
  власника 24.12.2026) запускає його й на залізі: забирає контролер від BIOS і
  показує результат рядком у вікні ~Система~.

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
  wsm.power,
  wsm.power_x86_64,
  wsm_block_info,
  wsm.kernel_hw,
  wsm.kernel_input,
  wsm.serial,
  wsm.usb_hid,
  wsm.usb_hid_input,
  wsm_dma,
  wsm_dma_x86_64,
  wsm_xhci_hid;

const
  PollBudget = 30000;      { опитувань по 100 мкс: близько 3 с на одну операцію }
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

var
  Ports: TWsmPowerIo;       { доступ до портів: таймер для пауз }
  TimerDead: Boolean;       { канал 2 не відповів: паузи читаннями порту }

{ Пауза за каналом 2 таймера 8254: переривання на старті ще вимкнені, тож
  тактів PIT каналу 0 нема. Лічильник Guard не дає зависнути без таймера. }
procedure Stall(Context: Pointer; Microseconds: LongWord); cdecl;
var
  Count, Guard, Limit, I: LongWord;
  Gate, V: Byte;
begin
  if TimerDead then
  begin
    { Читання порту на залізі триває близько мікросекунди. }
    for I := 1 to Microseconds do
      Ports.ReadPort8(nil, $61, V);
    Exit;
  end;
  Count := (Microseconds * 1193) div 1000;
  if Count = 0 then
    Count := 1;
  if Count > $FFFF then
    Count := $FFFF;
  if not Ports.ReadPort8(nil, $61, Gate) then
    Exit;
  Ports.WritePort8(nil, $61, (Gate and $FC) or 1);    { ворота відкрито, динамік мовчить }
  Ports.WritePort8(nil, $43, $B0);                    { канал 2, режим 0 }
  Ports.WritePort8(nil, $42, Byte(Count and $FF));
  Ports.WritePort8(nil, $42, Byte(Count shr 8));
  Guard := 0;
  Limit := Microseconds * 50 + 2000;
  V := 0;
  repeat
    if not Ports.ReadPort8(nil, $61, V) then
      Break;
    Inc(Guard);
  until ((V and $20) <> 0) or (Guard >= Limit);
  { Таймер 8254 на платі можуть вимкнути. Один раз чекаємо даремно, далі не питаємо його. }
  if (V and $20) = 0 then
    TimerDead := True;
  Ports.WritePort8(nil, $61, Gate);
end;

procedure SayLegacy(Legacy: TXhciLegacy);
begin
  Say('WSM-K6 XHCI BIOS=');
  case Legacy of
    xlNone: Say('none');
    xlFree: Say('free');
    xlReleased: Say('released');
  else
    Say('forced');
  end;
  Say(#10);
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
{$IFNDEF WSM_USB_PHYSICAL}
  if (Cpu.Features and WSM_CPU_HYPERVISOR) = 0 then
  begin
    Say('WSM-K6 XHCI ACTIVE=SKIP reason=physical'#10);
    Exit;
  end;
{$ENDIF}
  if not ProvePages(Pages, Error) then
  begin
    WsmUsbInfo.Outcome := uoDmaFail;
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=dma err=');
    SayDec(Ord(Error));
    Say(#10);
    Exit;
  end;
  if not WsmHwEnsureMapped(@Hw, Controller.Base, WsmXhciHidMapBytes(Controller)) then
  begin
    WsmUsbInfo.Outcome := uoMapFail;
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=map'#10);
    Exit;
  end;
  if not WsmHwEnablePci(PciBus, PciDev, PciFunc) then
  begin
    WsmUsbInfo.Outcome := uoPciFail;
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=pci'#10);
    Exit;
  end;

  FillChar(Env, SizeOf(Env), 0);
  Env.Context := @Hw;
  Env.MmioRead := @WsmHwMmioRead;
  Env.MmioWrite := @WsmHwMmioWrite;
  Env.Fence := @WsmHwFence;
  Env.PollBudget := PollBudget;
  Env.Stall := nil;
  if WsmPowerX86Bind(Ports) then
    Env.Stall := @Stall;

  if not WsmXhciHidStart(Hid, Env, Controller, Pages) then
  begin
    SayLegacy(Hid.Legacy);
    WsmUsbInfo.Outcome := uoStartFail;
    WsmUsbInfo.Error := Ord(Hid.LastError);
    WsmUsbInfo.Code := Hid.LastCompletion;
    Say('WSM-K6 XHCI ACTIVE=FAIL stage=start err=');
    SayDec(Ord(Hid.LastError));
    Say(' code=');
    SayDec(Hid.LastCompletion);
    Say(#10);
    Exit;
  end;

  SayLegacy(Hid.Legacy);
  WsmUsbInfo.Outcome := uoRunning;
  WsmUsbInfo.PortFailures := Hid.PortFailures;
  for I := 0 to Hid.DeviceCount - 1 do
  begin
    if Hid.Devices[I].Kind = XhciKindKeyboard then
      Inc(WsmUsbInfo.Keyboards)
    else
      Inc(WsmUsbInfo.Mice);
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
