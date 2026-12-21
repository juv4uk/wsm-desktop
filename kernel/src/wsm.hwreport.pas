{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): ядро збирає факти про залізо і називає їх у серійний порт.
  Тепер ті самі факти живуть у структурованому TWsmHwSnapshot.

  Без RTL: вивід через wsm.serial, порт налаштовує wsm.entry.
  Лише читання.
}
unit wsm.hwreport;

{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.cpu,
  wsm.memmap,
  wsm.acpi,
  wsm.pci;

const
  WsmHwMaxPci = 64;

type
  { Один знімок фактів, які ядро зібрало при старті (ADR 0033).
    Усе, що система й Bazar знають про залізо, починається звідси. }
  TWsmHwSnapshot = record
    Valid: Boolean;                 { True, якщо DetectHw вже викликано }
    Cpu: TWsmCpuInfo;
    Mem: TWsmMemSummary;
    MemOk: Boolean;
    Acpi: TWsmAcpiSummary;
    AcpiOk: Boolean;
    Pci: array[0..WsmHwMaxPci - 1] of TWsmPciDevice;
    PciStored: LongInt;             { скільки вмістилося }
    PciTotal: LongInt;              { скільки знайдено }
  end;

{ Глобальний знімок. Заповнюється WsmKernelHwReport / WsmHwDetect. }
var
  WsmHw: TWsmHwSnapshot;

{ Зібрати факти (без друку). Повертає True, якщо хоча б CPU прочитано. }
function WsmHwDetect(BootInfo: Pointer): Boolean;

{ Друкує вже зібраний (або щойно зібраний) знімок у serial і заповнює WsmHw. }
procedure WsmKernelHwReport(BootInfo: Pointer); cdecl;

implementation

uses
  wsm.serial,
  wsm.bootinfo;

var
  PhysicalOffset: QWord;    { де відображено фізичну пам'ять; 0 означає, що ніде }

function MapPhysical(Phys: QWord; Length: LongWord): PByte;
begin
  { Завантажувач відображає фізичну пам'ять суцільно; адреси понад 2^46 не бувають справжніми. }
  if (PhysicalOffset = 0) or (Phys >= QWord(1) shl 46) then
    Exit(nil);
  Result := PByte(PtrUInt(PhysicalOffset + Phys));
end;

procedure ClearSnapshot;
begin
  FillChar(WsmHw, SizeOf(WsmHw), 0);
end;

function WsmHwDetect(BootInfo: Pointer): Boolean;
var
  Rsdp, Diagnostic: QWord;
begin
  ClearSnapshot;
  WsmCpuDetect(WsmHw.Cpu);
  WsmHw.Valid := True;

  WsmHw.MemOk := WsmMemMapFromBootInfo(PByte(BootInfo), WsmHw.Mem);

  PhysicalOffset := 0;
  if (WsmBootInfoReadPhysicalMemoryOffset(BootInfo, PhysicalOffset, Diagnostic) =
    WSM_BOOTINFO_STATUS_OK) and (PhysicalOffset <> 0) and
    WsmBootInfoReadRsdp(BootInfo, Rsdp) then
    WsmHw.AcpiOk := WsmAcpiRead(Rsdp, @MapPhysical, WsmHw.Acpi)
  else
    WsmHw.AcpiOk := False;

  WsmPciEnumerate(@WsmPciPortRead32, WsmHw.Pci, WsmHw.PciStored, WsmHw.PciTotal);
  Result := True;
end;

procedure ReportCpu;
var
  I: LongInt;
begin
  Say('WSM-HW cpu vendor=');
  for I := 0 to 11 do
    PutC(WsmHw.Cpu.Vendor[I]);
  Say(' family=');
  SayDec(WsmHw.Cpu.Family);
  Say(' model=');
  SayDec(WsmHw.Cpu.Model);
  Say(' level=');
  SayDec(WsmHw.Cpu.Level);
  Say(#10);
end;

procedure ReportMemory;
begin
  if not WsmHw.MemOk then
  begin
    Say('WSM-HW mem status=fail'#10);
    Exit;
  end;
  Say('WSM-HW mem regions=');
  SayDec(WsmHw.Mem.Regions);
  Say(' usable_kib=');
  SayDec(WsmHw.Mem.UsableBytes shr 10);
  Say(' loader_kib=');
  SayDec(WsmHw.Mem.BootloaderBytes shr 10);
  Say(' other_kib=');
  SayDec(WsmHw.Mem.OtherBytes shr 10);
  Say(#10);
end;

procedure ReportAcpi;
begin
  if not WsmHw.AcpiOk then
  begin
    { Розрізняємо "нема RSDP" і "не вдалося розібрати". Для сумісності
      з попереднім маркером лишаємо unavailable, якщо AcpiOk=False. }
    Say('WSM-HW acpi status=unavailable'#10);
    Exit;
  end;
  Say('WSM-HW acpi revision=');
  SayDec(WsmHw.Acpi.Revision);
  Say(' tables=');
  SayDec(WsmHw.Acpi.Tables);
  Say(' bad=');
  SayDec(WsmHw.Acpi.BadTables);
  Say(' cpus=');
  SayDec(WsmHw.Acpi.Cpus);
  Say(' ioapics=');
  SayDec(WsmHw.Acpi.IoApics);
  Say(' lapic=');
  SayHex(LongWord(WsmHw.Acpi.LapicAddress), 8);
  Say(' ioapic=');
  SayHex(LongWord(WsmHw.Acpi.IoApicAddress), 8);
  Say(' hpet=');
  SayHex(LongWord(WsmHw.Acpi.HpetAddress), 8);
  Say(' mcfg=');
  SayHex(LongWord(WsmHw.Acpi.McfgBase), 8);
  Say(#10);
end;

procedure ReportPci;
var
  I: LongInt;
begin
  for I := 0 to WsmHw.PciStored - 1 do
  begin
    Say('WSM-HW pci ');
    SayHex(WsmHw.Pci[I].Bus, 2);
    PutC(':');
    SayHex(WsmHw.Pci[I].Dev, 2);
    PutC('.');
    SayHex(WsmHw.Pci[I].Func, 1);
    PutC(' ');
    SayHex(WsmHw.Pci[I].VendorId, 4);
    PutC(':');
    SayHex(WsmHw.Pci[I].DeviceId, 4);
    Say(' class=');
    SayHex(WsmHw.Pci[I].ClassCode, 2);
    SayHex(WsmHw.Pci[I].SubClass, 2);
    SayHex(WsmHw.Pci[I].ProgIf, 2);
    Say(#10);
  end;
  Say('WSM-HW pci count=');
  SayDec(WsmHw.PciTotal);
  Say(#10);
end;

procedure WsmKernelHwReport(BootInfo: Pointer); cdecl; public name 'wsm_kernel_hw_report';
begin
  WsmHwDetect(BootInfo);
  ReportCpu;
  ReportMemory;
  ReportAcpi;
  ReportPci;
end;

end.
