{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H5 (ADR 0033): вх╕д ядра на вбудованому асемблер╕ FPC зам╕сть окремого entry.s.
  Походження механ╕зму: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/entry.s.

  _start отриму╓ BootInfo в RDI, переходить на власний стек 1 М╕Б ╕ виклика╓ KMain.
  Тут же кладеться в секц╕ю .bootloader-config налаштування завантажувача; його байти
  генеру╓ build-uefi-image.sh ╕з закр╕пленого файлу.
}
unit wsm.entry;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
{$asmmode intel}

interface

implementation

uses
  wsm.serial,
  wsm.hwreport,
  wsm.runtime,
  wsm.desktop,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.rtc,
  wsm.kernel_virtio,
  wsm.kernel_ahci,
  wsm.kernel_nvme,
  wsm.kernel_xhci,
  wsm.kernel_disks,
  wsm_block_info,
  vy_os_types,
  vy_os,
  wsm.input;

const
  StackBytes = 1024 * 1024;
  BootConfigBytes = 133;

var
  Stack: array[0..StackBytes - 1] of Byte;
  SavedBootInfo: Pointer;
  BootConfig: array[0..BootConfigBytes - 1] of Byte = (
    {$I bootloader_config.inc}
  ); public name 'wsm_bootloader_config'; section '.bootloader-config';

procedure Stop;
begin
  asm
    cli
  @again:
    hlt
    jmp @again
  end;
end;

{ М╕ст ~шар -> RTC~. vy_clock пита╓ час через OsClockNow; у ядр╕
  джерело - CMOS. Годинник да╓ лише години й хвилини, решти нема╓ -
  тому нул╕ в Y/Mo/D/S чесн╕: ядро справд╕ ╖х не зна╓. }
function KernelClock(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
var
  Hour, Min: LongInt;
begin
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  Result := WsmRtcRead(Hour, Min);
  if Result then
  begin
    H := Hour;
    Mi := Min;
  end;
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

  { Рух миш╕ пишемо в порт не част╕ше н╕ж раз на 200 такт╕в (PIT 1000 Гц, тобто 0,2 с): вив╕д кожного
    пакета гальму╓ курсор. Остання позиц╕я завжди доходить. }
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
  { Без цього vy_clock у ядр╕ показував би нул╕: шар ма╓ джерело часу,
    лише якщо його п╕дставили. }
  OsSetClockHook(@KernelClock);
  { В╕кно ~Система~ бере рядок про диск зв╕дси: ядро каже лише те, що довела проба K6. }
  OsSetStorageHook(@WsmStorageLine);
  { В╕кно ~Диски~ чита╓ сектори лише через ре╓стр, який наповнюють проби K6 у в╕ртуальн╕й машин╕. }
  WsmKernelDisksInstall;
  { Маркер для приймальн╕. Мало п╕дставити джерело - треба знати, що
    воно В╤ДДА╢. Тому друку╓мо те, що прочитали з CMOS: приймальня
    перев╕рить, що години й хвилини в межах ╕ що це не см╕ття. }
  Say('WSM-K1 CLOCK source=rtc');
  if OsClockNow(ClockY, ClockMo, ClockD, ClockH, ClockMi, ClockS) then
  begin
    Say(' hh=');
    SayDec(QWord(ClockH));
    Say(' mm=');
    SayDec(QWord(ClockMi));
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

  { K6: VirtIO-диск. П╕сля встановлення обробник╕в винятк╕в, щоб зб╕й був видно маркером
    WSM-EXCEPTION, а не мовчазним перезапуском. В╕дмова проби не зупиня╓ ядро. }
  WsmKernelVirtioBlkProbe(SavedBootInfo);
  { K6: SATA. На ф╕зичн╕й машин╕ лише огляд рег╕стр╕в, у в╕ртуальн╕й ще й читання сектор╕в. }
  WsmKernelAhciProbe(SavedBootInfo);
  { K6: NVMe. На ф╕зичн╕й машин╕ лише огляд рег╕стр╕в, у в╕ртуальн╕й ще й читання сектора. }
  WsmKernelNvmeProbe(SavedBootInfo);
  WsmKernelXhciProbe(SavedBootInfo);
  { Те, що побачить в╕кно ~Система~: той самий хук, який вона викличе. Приймальня зв╕ря╓. }
  for StorageIdx := 0 to OsStorageLines - 1 do
  if OsStorageLine(StorageIdx, StorageLine) then
  begin
    Say('WSM-K6 WINDOW line=');
    Say(PAnsiChar(StorageLine));
    Say(''#10);
  end;
  { Те, що покаже в╕кно ~Диски~: т╕ сам╕ рядки перегляду, що малю╓ програма. }
  WsmKernelDisksReport;

  MovePending := False;
  MoveLogged := 0;
  MoveX := 0;
  MoveY := 0;
  ClockSeen := 0;
  asm sti end;
  Say('WSM-K1 LOOP=READY'#10);
  while True do
  begin
    { Переривання таймера будить цикл щом╕л╕секунди; годинник чита╓мо раз на секунду. }
    if WsmKernelIrqTicksRead - ClockSeen >= 1000 then
    begin
      ClockSeen := WsmKernelIrqTicksRead;
      WsmDesktopTick;
    end;
    { Перев╕рка черги з вимкненими перериваннями: sti одразу перед hlt не да╓
      пропустити байт, що прийшов м╕ж перев╕ркою та сном. }
    asm cli end;
    if WsmKernelInputPoll(Event) <> 0 then
    begin
      asm sti end;
      WsmDesktopEvent(Event);
      if Event.Kind <> WSM_EV_MOUSE_MOVE then
        FlushMove;
      case Event.Kind of
        WSM_EV_KEY:
          Say('WSM-K1 KEY'#10);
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
  // Не поклада╓мось на вир╕внювання й тривал╕сть стека, з яким прийшли.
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
