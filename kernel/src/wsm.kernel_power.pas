{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Міст між ядром і виконавцем живлення (#1817).

  wsm.power знає, як вимкнути й перезавантажити машину, але сам не знає ні
  про ACPI-таблиці, ні про BootInfo. wsm.acpi знає таблиці, але не має права
  на I/O. Тут вони сходяться: розібрані дані S5 і таблиця портів зберігаються
  один раз, і кожна спроба дії йде через них.

  Attach відділений від Bind навмисно: у hosted-самотесті BootInfo немає, і
  без цього поділу можна було б перевірити лише відмову. Підроблені порти й
  підроблений S5 проходять тим самим кодом, що й справжні.

  True означає "команду видано", а не доказ фізичної дії: доказ дає
  приймання в QEMU, а не цей модуль.
}
unit wsm.kernel_power;

{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.acpi,
  wsm.power;

type
  TWsmKernelPowerError = string[95];

{ Готує виконавця з уже розібраного ACPI й таблиці портів. Відмовляє, якщо
  немає жодного шляху: ні S5 для вимкнення, ні reset для перезавантаження.
  Мовчазного "наче готово" немає. }
function WsmKernelPowerAttach(const Info: TWsmAcpiPowerInfo;
  const Io: TWsmPowerIo; out Error: TWsmKernelPowerError): Boolean;

{ Розбирає ACPI з BootInfo і зв'язує справжні порти x86. У hosted-збірці не
  викликається: там немає ні BootInfo, ні фізичної карти. }
function WsmKernelPowerBind(BootInfo: Pointer): Boolean;

{ Чи є кому виконувати дію. }
function WsmKernelPowerReady: Boolean;

{ Reboot = False — вимкнути, True — перезавантажити. Незв'язаний виконавець
  відмовляє, а не вдає спробу. }
function WsmKernelPowerRequest(Reboot: Boolean): Boolean;

{ Причина останньої відмови; порожній рядок, коли команду видано. }
function WsmKernelPowerError: TWsmKernelPowerError;

implementation

uses
  wsm.bootinfo,
  wsm.power_x86_64;

var
  Ready: Boolean = False;
  CanShutdown: Boolean = False;
  CanReboot: Boolean = False;
  Power: TWsmAcpiPowerInfo;
  Ports: TWsmPowerIo;
  LastError: TWsmKernelPowerError = '';
  MapOffset: QWord = 0;

{ Та сама межа, що в wsm.hwreport: адреси понад 2^46 не бувають справжніми,
  а нульовий зсув означає, що фізична пам'ять не відображена. }
function MapPhysical(Phys: QWord; Length: LongWord): PByte;
begin
  if (MapOffset = 0) or (Phys >= QWord(1) shl 46) then
    Exit(nil);
  Result := PByte(PtrUInt(MapOffset + Phys));
end;

function WsmKernelPowerAttach(const Info: TWsmAcpiPowerInfo;
  const Io: TWsmPowerIo; out Error: TWsmKernelPowerError): Boolean;
begin
  Ready := False;
  CanShutdown := False;
  CanReboot := False;
  LastError := '';
  Error := '';
  Power := Info;
  Ports := Io;

  { Шляхи рахуються окремо: пристрій може мати S5 і не мати reset, і тоді
    вимкнення працює, а перезавантаження чесно відмовляє. }
  CanShutdown := Info.ShutdownValid and Assigned(Io.ReadPort16) and
    Assigned(Io.WritePort16);
  CanReboot := ((Info.ResetValid) and (Info.ResetPort <> 0) and
    Assigned(Io.WritePort8)) or (Assigned(Io.ReadPort8) and Assigned(Io.WritePort8));

  if not (CanShutdown or CanReboot) then
  begin
    Error := 'ACPI gives neither usable S5 nor reset path';
    LastError := Error;
    Exit(False);
  end;
  Ready := True;
  Result := True;
end;

function WsmKernelPowerRequest(Reboot: Boolean): Boolean;
var
  Error: TWsmPowerError;
begin
  Result := False;
  Error := '';
  if not Ready then
  begin
    LastError := 'power executor is not attached';
    Exit(False);
  end;
  if Reboot and (not CanReboot) then
  begin
    LastError := 'ACPI gives no usable reset path';
    Exit(False);
  end;
  if (not Reboot) and (not CanShutdown) then
  begin
    LastError := 'ACPI gives no usable S5 path';
    Exit(False);
  end;
  if Reboot then
    Result := WsmPowerReboot(Power, Ports, Error)
  else
    Result := WsmPowerShutdown(Power, Ports, Error);
  if Result then
    LastError := ''
  else
    LastError := Error;
end;

function WsmKernelPowerBind(BootInfo: Pointer): Boolean;
var
  Offset, Rsdp, Diagnostic: QWord;
  Summary: TWsmAcpiSummary;
  Io: TWsmPowerIo;
  Error: TWsmKernelPowerError;
begin
  Result := False;
  Offset := 0;
  if (WsmBootInfoReadPhysicalMemoryOffset(BootInfo, Offset, Diagnostic) <>
    WSM_BOOTINFO_STATUS_OK) or (Offset = 0) then
    Exit;
  if not WsmBootInfoReadRsdp(BootInfo, Rsdp) then
    Exit;
  MapOffset := Offset;
  if not WsmAcpiRead(Rsdp, @MapPhysical, Summary) then
    Exit;
  if not WsmPowerX86Bind(Io) then
    Exit;
  Result := WsmKernelPowerAttach(Summary.Power, Io, Error);
end;

function WsmKernelPowerReady: Boolean;
begin
  Result := Ready;
end;

function WsmKernelPowerError: TWsmKernelPowerError;
begin
  Result := LastError;
end;

end.
