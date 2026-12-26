{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: xHCI controller inventory. Тільки PCI config read і CAP MMIO read.
  Запуск контролера й USB-ввід роблять окремо wsm.kernel_xhci_hid (#1329).
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$J-}{$CODEPAGE UTF8}
unit wsm.kernel_xhci;

interface

procedure WsmKernelXhciProbe(BootInfo: Pointer); cdecl;

implementation

uses
  wsm.serial,
  wsm.pci,
  wsm_pci_mech1,
  wsm_xhci,
  wsm.kernel_hw,
  wsm.kernel_xhci_hid;

const
  MaxDevices = 64;

var
  Devices: array[0..MaxDevices - 1] of TWsmPciDevice;

procedure SayBdf(Bus, Dev, Func: Byte);
begin
  SayHex(Bus, 2);
  PutC(':');
  SayHex(Dev, 2);
  PutC('.');
  SayHex(Func, 1);
end;

procedure SayHex64(V: QWord);
begin
  SayHex(LongWord(V shr 32), 8);
  SayHex(LongWord(V and $FFFFFFFF), 8);
end;

function ConfigRead(const D: TWsmPciDevice; Offset: LongWord): LongWord;
begin
  Result := WsmPciPortRead32(D.Bus, D.Dev, D.Func, Offset);
end;

procedure WsmKernelXhciProbe(BootInfo: Pointer); cdecl;
var
  Reason: PAnsiChar;
  Stored, Total, I, First, Found: LongInt;
  D: TWsmPciDevice;
  Bar, BarHi, Cmd: LongWord;
  Base: QWord;
  Env: TXhciEnv;
  Controller: TXhciController;
  Error: TXhciError;
begin
  Reason := WsmHwSetup(BootInfo);
  if Reason <> nil then
  begin
    Say('WSM-K6 XHCI status=skip reason=');
    Say(Reason);
    Say(#10);
    Exit;
  end;

  WsmPciEnumerate(@WsmPciPortRead32, Devices, Stored, Total);
  First := -1;
  Found := 0;
  for I := 0 to Stored - 1 do
    if (Devices[I].ClassCode = $0C) and
       (Devices[I].SubClass = $03) and
       (Devices[I].ProgIf = $30) then
    begin
      Inc(Found);
      if First < 0 then
        First := I;
    end;

  if First < 0 then
  begin
    Say('WSM-K6 XHCI status=absent'#10);
    Exit;
  end;

  D := Devices[First];
  Say('WSM-K6 XHCI mode=inventory reason=read-only'#10);
  Say('WSM-K6 XHCI pci=');
  SayBdf(D.Bus, D.Dev, D.Func);
  Say(' found=');
  SayDec(Found);
  Say(#10);

  { Перевіряємо MSE без зміни PCI command register. }
  Cmd := ConfigRead(D, $04);
  if (Cmd and $02) = 0 then
  begin
    Say('WSM-K6 XHCI status=skip reason=memory-space-disabled'#10);
    Exit;
  end;

  { BAR0 читається без destructive BAR sizing write. }
  Bar := ConfigRead(D, $10);
  if (Bar and 1) <> 0 then
  begin
    Say('WSM-K6 XHCI status=fail stage=bar reason=io-space'#10);
    Exit;
  end;
  Base := Bar and $FFFFFFF0;
  case (Bar shr 1) and 3 of
    0: ;
    2:
      begin
        BarHi := ConfigRead(D, $14);
        Base := Base or (QWord(BarHi) shl 32);
      end;
  else
    begin
      Say('WSM-K6 XHCI status=fail stage=bar reason=reserved-type'#10);
      Exit;
    end;
  end;
  if Base = 0 then
  begin
    Say('WSM-K6 XHCI status=skip reason=bar-unassigned'#10);
    Exit;
  end;

  if not WsmHwEnsureMapped(@Hw, Base, WSM_XHCI_CAP_MAP_BYTES) then
  begin
    Say('WSM-K6 XHCI status=skip reason=cap-mmio-unmapped'#10);
    Exit;
  end;

  FillChar(Env, SizeOf(Env), 0);
  Env.Context := @Hw;
  Env.MmioRead := @WsmHwMmioRead;
  Env.Fence := @WsmHwFence;

  if not WsmXhciInventory(Controller, Env, Base, WSM_XHCI_CAP_MAP_BYTES, Error) then
  begin
    Say('WSM-K6 XHCI status=fail stage=cap-inventory err=');
    SayDec(Ord(Error));
    Say(#10);
    Exit;
  end;

  Say('WSM-K6 XHCI found bar=0x');
  SayHex64(Base);
  Say(' version=0x');
  SayHex(Controller.Version, 4);
  Say(' caplen=');
  SayDec(Controller.CapLength);
  Say(' slots=');
  SayDec(Controller.MaxSlots);
  Say(' interrupters=');
  SayDec(Controller.MaxInterrupters);
  Say(' ports=');
  SayDec(Controller.MaxPorts);
  Say(' ac64=');
  SayDec(Ord(Controller.Address64));
  Say(' csz64=');
  SayDec(Ord(Controller.ContextSize64));
  Say(' dboff=0x');
  SayHex(Controller.Dboff, 8);
  Say(' rtsoff=0x');
  SayHex(Controller.Rtsoff, 8);
  Say(' readonly=1'#10);
  Say('WSM-K6 XHCI status=done inventoried=1 found=');
  SayDec(Found);
  Say(#10);
  WsmKernelXhciHidStart(D.Bus, D.Dev, D.Func, Controller);
end;

end.
