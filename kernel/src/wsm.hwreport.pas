{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): ядро називає своє залізо в серійний порт: процесор, пам'ять, PCI. Лише читання.
  Без RTL: вивід через wsm.serial, порт налаштовує wsm.entry.
}
unit wsm.hwreport;

{$mode objfpc}{$J-}

interface

procedure WsmKernelHwReport(BootInfo: Pointer); cdecl;

implementation

uses
  wsm.serial,
  wsm.cpu,
  wsm.memmap,
  wsm.pci;

const
  MaxListed = 64;

var
  Devices: array[0..MaxListed - 1] of TWsmPciDevice;

procedure ReportCpu;
var
  Info: TWsmCpuInfo;
  I: LongInt;
begin
  WsmCpuDetect(Info);
  Say('WSM-HW cpu vendor=');
  for I := 0 to 11 do
    PutC(Info.Vendor[I]);
  Say(' family=');
  SayDec(Info.Family);
  Say(' model=');
  SayDec(Info.Model);
  Say(' level=');
  SayDec(Info.Level);
  Say(#10);
end;

procedure ReportMemory(BootInfo: Pointer);
var
  Summary: TWsmMemSummary;
begin
  if not WsmMemMapFromBootInfo(PByte(BootInfo), Summary) then
  begin
    Say('WSM-HW mem status=fail'#10);
    Exit;
  end;
  Say('WSM-HW mem regions=');
  SayDec(Summary.Regions);
  Say(' usable_kib=');
  SayDec(Summary.UsableBytes shr 10);
  Say(' loader_kib=');
  SayDec(Summary.BootloaderBytes shr 10);
  Say(' other_kib=');
  SayDec(Summary.OtherBytes shr 10);
  Say(#10);
end;

procedure ReportPci;
var
  Stored, Total, I: LongInt;
begin
  WsmPciEnumerate(@WsmPciPortRead32, Devices, Stored, Total);
  for I := 0 to Stored - 1 do
  begin
    Say('WSM-HW pci ');
    SayHex(Devices[I].Bus, 2);
    PutC(':');
    SayHex(Devices[I].Dev, 2);
    PutC('.');
    SayHex(Devices[I].Func, 1);
    PutC(' ');
    SayHex(Devices[I].VendorId, 4);
    PutC(':');
    SayHex(Devices[I].DeviceId, 4);
    Say(' class=');
    SayHex(Devices[I].ClassCode, 2);
    SayHex(Devices[I].SubClass, 2);
    SayHex(Devices[I].ProgIf, 2);
    Say(#10);
  end;
  Say('WSM-HW pci count=');
  SayDec(Total);
  Say(#10);
end;

procedure WsmKernelHwReport(BootInfo: Pointer); cdecl; public name 'wsm_kernel_hw_report';
begin
  ReportCpu;
  ReportMemory(BootInfo);
  ReportPci;
end;

end.
