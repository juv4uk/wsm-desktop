{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): ядро називає своє залізо в серійний порт: процесор, пам'ять, PCI. Лише читання.
  Без RTL: вивід через wsm.serial, порт налаштовує wsm.entry.
}
unit wsm.hwreport;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.acpi;

procedure WsmKernelHwReport(BootInfo: Pointer); cdecl;

{ Дані FADT про живлення, які звіт уже прочитав. Окремо не читаємо ACPI
  вдруге: ті самі таблиці, той самий момент завантаження. }
function WsmKernelAcpiPower(var Power: TWsmAcpiPowerInfo): Boolean;

implementation

uses
  wsm.serial,
  wsm.bootinfo,
  wsm.cpu,
  wsm.memmap,
  wsm.pci,
  wsm_smbios,
  wsm_hwinfo;

var
  AcpiPower: TWsmAcpiPowerInfo;
  AcpiPowerValid: Boolean = False;

function WsmKernelAcpiPower(var Power: TWsmAcpiPowerInfo): Boolean;
begin
  Power := AcpiPower;
  WsmKernelAcpiPower := AcpiPowerValid;
end;

const
  MaxListed = 64;

var
  Devices: array[0..MaxListed - 1] of TWsmPciDevice;
  PhysicalOffset: QWord;    { де відображено фізичну пам'ять; 0 означає, що ніде }

function MapPhysical(Phys: QWord; Length: LongWord): PByte;
begin
  { Завантажувач відображає фізичну пам'ять суцільно; адреси понад 2^46 не бувають справжніми. }
  if (PhysicalOffset = 0) or (Phys >= QWord(1) shl 46) then
    Exit(nil);
  MapPhysical := PByte(PtrUInt(PhysicalOffset + Phys));
end;

{ Назва процесора: листи 80000002h..80000004h, якщо процесор їх має. }
procedure CollectBrand;
var
  R: TWsmCpuidRegs;
  Regs: array[0..11] of LongWord;
  I: LongInt;
begin
  WsmCpuid($80000000, 0, R);
  if R.Eax < $80000004 then
    Exit;
  for I := 0 to 2 do
  begin
    WsmCpuid($80000002 + LongWord(I), 0, R);
    Regs[I * 4] := R.Eax;
    Regs[I * 4 + 1] := R.Ebx;
    Regs[I * 4 + 2] := R.Ecx;
    Regs[I * 4 + 3] := R.Edx;
  end;
  WsmHwInfo.Brand := WsmHwBrandText(Regs);
end;

procedure ReportCpu;
var
  Info: TWsmCpuInfo;
  I: LongInt;
begin
  WsmCpuDetect(Info);
  WsmHwInfo.Vendor[0] := #12;  { string[12]: довжина — перший байт }
  for I := 0 to 11 do
    WsmHwInfo.Vendor[I + 1] := Info.Vendor[I];
  WsmHwInfo.Family := Info.Family;
  WsmHwInfo.Model := Info.Model;
  WsmHwInfo.Level := Info.Level;
  CollectBrand;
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
  WsmHwInfo.MemKiB := Summary.UsableBytes shr 10;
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

procedure ReportAcpi(BootInfo: Pointer);
var
  Rsdp, Diagnostic: QWord;
  Summary: TWsmAcpiSummary;
begin
  PhysicalOffset := 0;
  if (WsmBootInfoReadPhysicalMemoryOffset(BootInfo, PhysicalOffset, Diagnostic) <>
    WSM_BOOTINFO_STATUS_OK) or (PhysicalOffset = 0) or
    not WsmBootInfoReadRsdp(BootInfo, Rsdp) then
  begin
    Say('WSM-HW acpi status=unavailable'#10);
    Exit;
  end;
  if not WsmAcpiRead(Rsdp, @MapPhysical, Summary) then
  begin
    Say('WSM-HW acpi status=fail'#10);
    Exit;
  end;
  AcpiPower := Summary.Power;
  AcpiPowerValid := True;
  WsmHwInfo.Threads := Summary.Cpus;
  Say('WSM-HW acpi revision=');
  SayDec(Summary.Revision);
  Say(' tables=');
  SayDec(Summary.Tables);
  Say(' bad=');
  SayDec(Summary.BadTables);
  Say(' cpus=');
  SayDec(Summary.Cpus);
  Say(' ioapics=');
  SayDec(Summary.IoApics);
  Say(' lapic=');
  SayHex(LongWord(Summary.LapicAddress), 8);
  Say(' ioapic=');
  SayHex(LongWord(Summary.IoApicAddress), 8);
  Say(' hpet=');
  SayHex(LongWord(Summary.HpetAddress), 8);
  Say(' mcfg=');
  SayHex(LongWord(Summary.McfgBase), 8);
  Say(#10);
end;

{ Плата, BIOS і модулі пам'яті. Адреси дає прошивка, тож читаємо лише нижче 4 ГіБ:
  цю частину завантажувач відображає завжди. }
procedure ReportSmbios(BootInfo: Pointer);
const
  Below = QWord(1) shl 32;
var
  Entry, Address, Stop: QWord;
  Size: LongWord;
begin
  if (PhysicalOffset = 0) or not WsmBootInfoReadSmbios(BootInfo, Entry) or
    (Entry >= Below - 32) or
    not WsmSmbiosEntry(MapPhysical(Entry, 32), 32, Address, Size) then
  begin
    Say('WSM-HW smbios status=unavailable'#10);
    Exit;
  end;
  if Size > WsmSmbiosTableMax then
    Size := WsmSmbiosTableMax;
  Stop := Size;
  Stop := Stop + Address;
  if (Address >= Below) or (Stop > Below) then
  begin
    Say('WSM-HW smbios status=out-of-window'#10);
    Exit;
  end;
  WsmSmbiosParse(MapPhysical(Address, Size), Size, WsmHwInfo.Smbios);
  Say('WSM-HW smbios slots=');
  SayDec(WsmHwInfo.Smbios.Slots);
  Say(' modules=');
  SayDec(WsmHwInfo.Smbios.ModuleCount);
  Say(#10);
end;

procedure ReportPci;
var
  Stored, Total, I: LongInt;
begin
  WsmPciEnumerate(@WsmPciPortRead32, Devices, Stored, Total);
  WsmHwInfo.PciStored := Stored;
  if WsmHwInfo.PciStored > WsmHwPciMax then
    WsmHwInfo.PciStored := WsmHwPciMax;
  WsmHwInfo.PciTotal := Total;
  for I := 0 to WsmHwInfo.PciStored - 1 do
  begin
    WsmHwInfo.Pci[I].Bus := Devices[I].Bus;
    WsmHwInfo.Pci[I].Dev := Devices[I].Dev;
    WsmHwInfo.Pci[I].Func := Devices[I].Func;
    WsmHwInfo.Pci[I].Vendor := Devices[I].VendorId;
    WsmHwInfo.Pci[I].Device := Devices[I].DeviceId;
    WsmHwInfo.Pci[I].ClassCode := Devices[I].ClassCode;
    WsmHwInfo.Pci[I].SubClass := Devices[I].SubClass;
    WsmHwInfo.Pci[I].ProgIf := Devices[I].ProgIf;
  end;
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

procedure CollectScreen(BootInfo: Pointer);
var
  Fb: TWsmFramebufferInfo;
  Diagnostic: QWord;
begin
  if WsmBootInfoReadFramebuffer(BootInfo, Fb, Diagnostic) = WSM_BOOTINFO_STATUS_OK then
  begin
    WsmHwInfo.ScreenWidth := LongWord(Fb.Width);
    WsmHwInfo.ScreenHeight := LongWord(Fb.Height);
  end;
end;

{ Те саме, що побачить вікно "Залізо": приймальня звіряє ці рядки. }
procedure ReportLines;
var
  I: LongInt;
  Line: AnsiString;
begin
  WsmHwInfo.Known := True;
  I := 0;
  while WsmHwLine(I, Line) do
  begin
    Say('WSM-HW line=');
    Say(PAnsiChar(Line));
    Say(#10);
    Inc(I);
  end;
end;

{ Викликається тільки з Pascal-коду ядра; зовнішнього ABI-споживача немає. }
procedure WsmKernelHwReport(BootInfo: Pointer); cdecl;
begin
  ReportCpu;
  ReportMemory(BootInfo);
  ReportAcpi(BootInfo);
  ReportSmbios(BootInfo);
  ReportPci;
  CollectScreen(BootInfo);
  ReportLines;
end;


end.
