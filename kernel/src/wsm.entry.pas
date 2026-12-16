{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H5 (ADR 0033): вхід ядра на вбудованому асемблері FPC замість окремого entry.s.
  Походження механізму: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/entry.s.

  _start отримує BootInfo в RDI, переходить на власний стек 64 КіБ і викликає KMain.
  Тут же кладеться в секцію .bootloader-config налаштування завантажувача; його байти
  генерує build-uefi-image.sh із закріпленого файлу.
}
unit wsm.entry;

{$mode objfpc}{$J-}
{$asmmode intel}

interface

implementation

uses
  wsm.serial,
  wsm.hwreport,
  wsm.kernel_frame,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.input,
  wsm.kernel_windows,
  wsm.window_manager;

const
  StackBytes = 65536;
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

procedure KMain; cdecl;
var
  Status: LongInt;
  Event: TWsmInputEvent;
begin
  SerialInit;
  Status := WsmKernelDrawFrame(SavedBootInfo);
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

  Status := WsmKernelWindowInit(SavedBootInfo);
  if Status <> 0 then
  begin
    Say('WSM-K2 FAIL window-init=');
    SayDec(Status);
    Say(#10);
    Stop;
  end;
  Say('WSM-K2 WINDOWS=READY'#10);

  asm sti end;
  while True do
  begin
    if WsmKernelInputPoll(Event) <> 0 then
    begin
      Status := WsmKernelWindowEvent(Event);
      if Status < 0 then
      begin
        Say('WSM-K2 FAIL window-paint'#10);
        Stop;
      end;
      case Event.Kind of
        WSM_EV_KEY:
          Say('WSM-K1 KEY'#10);
        WSM_EV_MOUSE_MOVE:
          begin
            Say('WSM-K1 MOUSE x=');
            SayDec(Event.X);
            Say(' y=');
            SayDec(Event.Y);
            Say(#10);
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
      WsmKernelWindowLog(Status, Event);
      WsmKernelInputDrawCursor;
    end
    else
      asm hlt end;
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
