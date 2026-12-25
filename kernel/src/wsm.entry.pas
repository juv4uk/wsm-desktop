{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H5 (ADR 0033): вхід ядра на вбудованому асемблері FPC замість окремого entry.s.
  Походження механізму: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/entry.s.

  _start отримує BootInfo в RDI, переходить на власний стек 1 МіБ і викликає KMain.
}
unit wsm.entry;

{$mode objfpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

implementation

uses
  wsm.serial,
  wsm.hwreport,
  wsm_hwinfo,
  wsm.runtime,
  wsm.desktop,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.rtc,
  wsm.time,
  vy_clock,
  wsm.kernel_virtio,
  wsm.kernel_ahci,
  wsm.kernel_komora,
  wsm.kernel_nvme,
  wsm.kernel_xhci,
  wsm.kernel_xhci_hid,
  wsm.kernel_disks,
  wsm_block_info,
  vy_os_types,
  vy_os,
  vy_actions_system,
  vy_desk_app,
  wsm.acpi,
  wsm.kernel_power,
  wsm.kernel_heci,
  {$IFDEF WSM_HYPERVISOR}
  wsm.vmx,
  {$ENDIF}
  wsm.input,
  wsm.bootinfo;

const
  StackBytes = 1024 * 1024;

var
  Stack: array[0..StackBytes - 1] of Byte;
  SavedBootInfo: Pointer;
  PowerInfo: TWsmAcpiPowerInfo;
  PowerMessage: AnsiString;
  PowerDone: Boolean;

procedure Stop;
begin
  asm
    cli
  @again:
    hlt
    jmp @again
  end;
end;

{ Чи відображена сторінка за адресою 0: обхід чинних таблиць із CR3 через вікно
  фізичної пам'яті. False лише тоді, коли запис справді відсутній. }
function NullPageMapped(Offset: QWord): Boolean;
var
  Entry: QWord;
  Level: Integer;
begin
  asm
    mov rax, cr3
    mov Entry, rax
  end;
  for Level := 4 downto 1 do
  begin
    Entry := PQWord(PtrUInt(Offset + (Entry and QWord($000FFFFFFFFFF000))))^;
    if (Entry and 1) = 0 then
      Exit(False);
    if (Level < 4) and (Level > 1) and ((Entry and $80) <> 0) then
      Break;                                     { велика сторінка покриває нуль }
  end;
  Result := True;
end;

procedure ReportNullPage;
var
  Offset, Diagnostic: QWord;
begin
  if WsmBootInfoReadPhysicalMemoryOffset(SavedBootInfo, Offset, Diagnostic) <> WSM_BOOTINFO_STATUS_OK then
    Say('WSM-K2 NULL=unknown'#10)
  else if NullPageMapped(Offset) then
    Say('WSM-K2 NULL=mapped'#10)
  else
    Say('WSM-K2 NULL=guarded'#10);
end;

{ Права сторінки з адресою Addr за чинними таблицями: запис дозволений лише
  коли дозволений на кожному рівні, виконання заборонене, коли заборонене хоч
  на одному. False: сторінка не відображена. }
function PageRights(Addr, Offset: QWord; out CanWrite, NoExec: Boolean): Boolean;
var
  Entry: QWord;
  Level: Integer;
begin
  asm
    mov rax, cr3
    mov Entry, rax
  end;
  CanWrite := True;
  NoExec := False;
  for Level := 4 downto 1 do
  begin
    Entry := PQWord(PtrUInt(Offset + (Entry and QWord($000FFFFFFFFFF000)) +
      ((Addr shr (12 + 9 * (Level - 1))) and 511) * 8))^;
    if (Entry and 1) = 0 then
      Exit(False);
    CanWrite := CanWrite and ((Entry and 2) <> 0);
    NoExec := NoExec or ((Entry shr 63) <> 0);
    if (Level < 4) and (Level > 1) and ((Entry and $80) <> 0) then
      Break;
  end;
  Result := True;
end;

{ Код не переписується, дані не виконуються, і це діє й на саме ядро (CR0.WP). }
{$IFDEF WSM_HYPERVISOR}
{ Рядки ME, а за ними підсумок проби VMX. }
function FirmwareLine(Index: LongInt; out Line: AnsiString): Boolean;
var
  Count: LongInt;
  Skip: AnsiString;
begin
  if WsmHeciLine(Index, Line) then
    Exit(True);
  Count := 0;
  while (Count < Index) and WsmHeciLine(Count, Skip) do
    Inc(Count);
  Result := (Count = Index) and WsmVmxLine(Line);
end;
{$ENDIF}

procedure ReportWriteXorExecute;
var
  Offset, Diagnostic, WpBits: QWord;
  CodeWrite, CodeNoExec, DataWrite, DataNoExec: Boolean;
begin
  asm
    mov rax, cr0
    mov WpBits, rax
  end;
  if (WsmBootInfoReadPhysicalMemoryOffset(SavedBootInfo, Offset, Diagnostic) <> WSM_BOOTINFO_STATUS_OK) or
     not PageRights(QWord(PtrUInt(@Stop)), Offset, CodeWrite, CodeNoExec) or
     not PageRights(QWord(PtrUInt(@PowerDone)), Offset, DataWrite, DataNoExec) then
    Say('WSM-K2 WX=unknown'#10)
  else if ((WpBits and $10000) <> 0) and not CodeWrite and not CodeNoExec and
          DataWrite and DataNoExec then
    Say('WSM-K2 WX=guarded'#10)
  else
Say('WSM-K2 WX=open'#10);
end;

{ Годинник плати в місцевому часі: так його пише Windows, поруч з якою стоїть
  машина власника. Налаштуванням стане, коли з'явиться постійне сховище. }
const
  RtcIsLocal = True;

{ Один раз на старті: далі час рахує таймер ядра (wsm.time). }
procedure KernelTimeStart;
var
  C: TWsmCivil;
begin
  if WsmRtcRead(C.Year, C.Month, C.Day, C.Hour, C.Min, C.Sec) then
    WsmTimeStart(C, RtcIsLocal, WsmKernelIrqTicksRead);
end;

{ Міст ~шар -> час ядра~: vy_clock питає через OsClockNow. }
function KernelClock(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
var
  C: TWsmCivil;
  Offset: LongInt;
begin
  Result := WsmTimeLocal(WsmKernelIrqTicksRead, C, Offset);
  Y := C.Year; Mo := C.Month; D := C.Day; H := C.Hour; Mi := C.Min; S := C.Sec;
end;

function KernelZoneOffset: LongInt;
var
  C: TWsmCivil;
begin
  if not WsmTimeLocal(WsmKernelIrqTicksRead, C, Result) then
    Result := 0;
end;

procedure KMain; cdecl;
var
  Status: LongInt;
  StorageLine: AnsiString;
  StorageIdx: LongInt;
  Event: TWsmInputEvent;
  MovePending: Boolean;
  MoveX, MoveY: LongInt;
  ClockSeen: QWord;
  ClockY, ClockMo, ClockD, ClockH, ClockMi, ClockS: LongInt;
  MoveLogged: QWord;
  DeskCap: TPowerCapability;
  DeskReason: AnsiString;

  { Рух миші пишемо в порт не частіше ніж раз на 200 тактів (PIT 1000 Гц, тобто 0,2 с): вивід кожного
    пакета гальмує курсор. Остання позиція завжди доходить. }
  procedure FlushMove;
  begin
    if not MovePending then
      Exit;
    MovePending := False;
    MoveLogged := WsmKernelIrqTicksRead;
    Say('WSM-K1 MOUSE x=');
    SayDec(MoveX);
    Say(' y=');
    SayDec(MoveY);
    Say(#10);
  end;

begin
  SerialInit;
  WsmRuntimeInit;
  { Без цього vy_clock у ядрі показував би нулі: шар має джерело часу,
    лише якщо його підставили. }
  KernelTimeStart;
  OsSetClockHook(@KernelClock);
  ClockZoneHook := @KernelZoneOffset;
  { Вікно ~Система~ бере рядок про диск звідси: ядро каже лише те, що довела проба K6. }
{$IFDEF WSM_USB_PHYSICAL}
  OsSetStorageHook(@WsmTrialStorageLine);
{$ELSE}
  OsSetStorageHook(@WsmStorageLine);
{$ENDIF}
  { Вікно ~Залізо~: факти збирає wsm.hwreport нижче, читаються вони вже з вікна. }
  OsSetHardwareHook(@WsmHwLine);
  { Вікно ~Диски~ читає сектори лише через реєстр, який наповнюють проби K6 у віртуальній машині. }
  WsmKernelDisksInstall;
  { Маркер для приймальні. Мало підставити джерело - треба знати, що
    воно ВІДДАЄ. Тому друкуємо те, що прочитали з CMOS: приймальня
    перевірить, що години й хвилини в межах і що це не сміття. }
  Say('WSM-K1 CLOCK source=rtc');
  if OsClockNow(ClockY, ClockMo, ClockD, ClockH, ClockMi, ClockS) then
  begin
    Say(' hh=');
    SayDec(QWord(ClockH));
    Say(' mm=');
    SayDec(QWord(ClockMi));
    Say(' date=');
    SayDec(QWord(ClockY));
    Say('-');
    SayDec(QWord(ClockMo));
    Say('-');
    SayDec(QWord(ClockD));
    Say(' zone_min=');
    SayDec(QWord(KernelZoneOffset));
  end
  else
    Say(' hh=-1 mm=-1');
  Say(#10);
  Status := WsmDesktopInit(SavedBootInfo);
  if Status <> 0 then
  begin
    Say('WSM-K0 FRAME status=fail code=');
    SayDec(Status);
    Say(#10);
    Stop;
  end;

  { H1 is emitted before the stable K0 success marker. }
  WsmKernelHwReport(SavedBootInfo);
  Say('WSM-K0 FRAME status=ok'#10);

  { Живлення (#1817): беремо вже прочитані дані FADT, зв'язуємо порти й
    віддаємо столові можливість і виконавця. Відмова не зупиняє ядро:
    без живлення стіл просто показує дії недоступними. }
  if WsmKernelAcpiPower(PowerInfo) then
    WsmKernelPowerInit(PowerInfo);
  OsSetPowerHooks(WsmKernelPowerCapability, @WsmKernelPowerExecute);
  WsmKernelPowerReport;

  { Стіл уже зареєстрований: WsmDesktopInit вище кличе ProgramsRegister, а той —
    DeskRegister(DeskHostCapability). У ту мить хуків живлення ще не було, тож
    можливість була нульова і обидві дії стали вимкненими з причиною
    «Хост-режим». Тепер можливість відома. Без цього кроку «Вимкнути» й
    «Перезавантажити» лишаються сірими назавжди, хоч ядро їх уміє: Крона
    відхиляє вимкнену дію, і стіл до виконавця не доходить.
    Маркер нижче — доказ для приймання, що можливість дійшла саме до стола. }
  DeskCap := DeskHostCapability;
  if DeskApplyCapability(DeskCap) then
  begin
    Say('WSM-POWER desk');
    if DeskCap.CanShutdown then
      Say(' shutdown=yes')
    else
      Say(' shutdown=no');
    if DeskCap.CanReboot then
      Say(' reboot=yes')
    else
      Say(' reboot=no');
    Say(#10);
  end
  else
  begin
    Say('WSM-POWER desk=FAIL reason=');
    DeskReason := DeskError;
    Say(PAnsiChar(DeskReason));
    Say(#10);
  end;

  Status := WsmKernelInputInit(SavedBootInfo);
  if Status <> 0 then
  begin
    Say('WSM-K1 FAIL input-init=');
    SayDec(Status);
    Say(#10);
    Stop;
  end;

  WsmDesktopInputReady;
  WsmKernelIrqInit;
  Say('WSM-K1 EXCEPTIONS=READY'#10);
  if WsmKernelIrqTimerSelfTest = 0 then
  begin
    Say('WSM-K1 FAIL timer'#10);
    Stop;
  end;
  Say('WSM-K1 TIMER=PASS'#10);

  if WsmKernelPs2Init = 0 then
  begin
    Say('WSM-K1 FAIL ps2-init'#10);
    Stop;
  end;
  WsmKernelIrqEnablePs2;
  Say('WSM-K1 INPUT=READY'#10);
  ReportNullPage;
  ReportWriteXorExecute;

  { Intel ME: стан і версія прошивки для вікна ~Система~. }
  WsmKernelHeciProbe(SavedBootInfo);
{$IFDEF WSM_HYPERVISOR}
  OsSetFirmwareHook(@FirmwareLine);
{$ELSE}
  OsSetFirmwareHook(@WsmHeciLine);
{$ENDIF}
{$IFDEF WSM_HYPERVISOR}
  { Гіпервізор, етап 1: після обробників винятків, щоб збій був видно. Окремий
    режим: у типовій збірці його нема зовсім. }
  WsmKernelVmxProbe(SavedBootInfo);
{$ENDIF}

  { K6: VirtIO-диск. Після встановлення обробників винятків, щоб збій був видно маркером
    WSM-EXCEPTION, а не мовчазним перезапуском. Відмова проби не зупиняє ядро. }
  WsmKernelVirtioBlkProbe(SavedBootInfo);
  WsmKernelKomoraProbe;
  { K6: SATA. На фізичній машині лише огляд регістрів, у віртуальній ще й читання секторів. }
  WsmKernelAhciProbe(SavedBootInfo);
  { Нема власного тому на VirtIO: шукаємо його на SATA-диску (лише віртуальна машина). }
  if not WsmKernelKomoraStateWritable then
    WsmKernelAhciKomoraProbe;
  WsmDesktopSettingsLoad;
  WsmDesktopFilesAttach;
  { K6: NVMe. На фізичній машині лише огляд регістрів, у віртуальній ще й читання сектора. }
  WsmKernelNvmeProbe(SavedBootInfo);
{$IFDEF WSM_USB_PHYSICAL}
  WsmUsbDriveChosen := WsmBootInfoUsbDriveChosen(SavedBootInfo);
  if WsmUsbDriveChosen then
    Say('WSM-K6 USB CHOICE=drive'#10)
  else
    Say('WSM-K6 USB CHOICE=inspect'#10);
{$ENDIF}
  WsmKernelXhciProbe(SavedBootInfo);
  { Те, що побачить вікно ~Система~: той самий хук, який вона викличе. Приймальня звіряє. }
  for StorageIdx := 0 to OsStorageLines - 1 do
  if OsStorageLine(StorageIdx, StorageLine) then
  begin
    Say('WSM-K6 WINDOW line=');
    Say(PAnsiChar(StorageLine));
    Say(''#10);
  end;
  { Те, що покаже вікно ~Диски~: ті самі рядки перегляду, що малює програма. }
  WsmKernelDisksReport;

  MovePending := False;
  MoveLogged := 0;
  MoveX := 0;
  MoveY := 0;
  ClockSeen := 0;
{$IFDEF WSM_USB_PHYSICAL}
  { Пробна збірка: результат про USB видно одразу, без клавіатури й миші. }
  WsmDesktopShowSystem;
  Say('WSM-K6 USB TRIAL=1'#10);
{$ENDIF}
  asm sti end;
  Say('WSM-K1 LOOP=READY'#10);
  while True do
  begin
    { Переривання таймера будить цикл щомілісекунди; годинник читаємо раз на секунду. }
    if WsmKernelIrqTicksRead - ClockSeen >= 1000 then
    begin
      ClockSeen := WsmKernelIrqTicksRead;
      WsmDesktopTick;
    end;
    { Перевірка черги з вимкненими перериваннями: sti одразу перед hlt не дає
      пропустити байт, що прийшов між перевіркою та сном. }
    asm cli end;
    if WsmKernelInputPoll(Event) <> 0 then
    begin
      asm sti end;
      WsmDesktopEvent(Event);
      if Event.Kind <> WSM_EV_MOUSE_MOVE then
        FlushMove;
      case Event.Kind of
        WSM_EV_KEY:
          begin
            Say('WSM-K1 KEY'#10);
            { Шлях ядра до живлення (#1817): Ctrl+Alt+Shift+Del перезавантажує,
              Ctrl+Alt+Shift+Backspace вимикає. Shift обов'язковий навмисно:
              приймання ISO надсилає звичайний Ctrl+Alt+Del у своєму сценарії
              столу, і ядро не має гасити машину під чужою перевіркою. }
            if (Event.Mods and (WSM_MOD_CTRL or WSM_MOD_ALT or WSM_MOD_SHIFT)) =
               (WSM_MOD_CTRL or WSM_MOD_ALT or WSM_MOD_SHIFT) then
            begin
              if Event.Key = WSM_KEY_DEL then
                PowerDone := WsmKernelPowerExecute(osPowerReboot, PowerMessage)
              else if Event.Key = WSM_KEY_BACKSPACE then
                PowerDone := WsmKernelPowerExecute(osPowerShutdown, PowerMessage);
            end;
          end;
        WSM_EV_MOUSE_MOVE:
          begin
            MovePending := True;
            MoveX := Event.X;
            MoveY := Event.Y;
          end;
        WSM_EV_MOUSE_DOWN:
          begin
            Say('WSM-K1 BUTTON'#10);
            Say('WSM-K1 BUTTON_DOWN'#10);
          end;
        WSM_EV_MOUSE_UP:
          begin
            Say('WSM-K1 BUTTON'#10);
            Say('WSM-K1 BUTTON_UP'#10);
          end;
        WSM_EV_MOUSE_MENU:
          Say('WSM-K1 BUTTON_MENU'#10);
      end;
      WsmKernelInputDrawCursor;
      if WsmKernelIrqTicksRead - MoveLogged >= 200 then
        FlushMove;
    end
    else if MovePending and (WsmKernelIrqTicksRead - MoveLogged >= 200) then
    begin
      asm sti end;
      FlushMove;
    end
    else
      asm
        sti
        hlt
      end;
  end;
end;

procedure WsmStart; assembler; nostackframe; public name '_start';
asm
  cli
  mov qword ptr [rip + SavedBootInfo], rdi
  // Не покладаємось на вирівнювання й тривалість стека, з яким прийшли.
  lea rax, [rip + Stack]
  add rax, StackBytes
  and rax, -16
  mov rsp, rax
  xor rbp, rbp
  call KMain
@hang:
  hlt
  jmp @hang
end;

end.
