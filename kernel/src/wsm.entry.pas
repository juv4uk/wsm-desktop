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
  wsm.kernel_frame;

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
begin
  SerialInit;
  Status := WsmKernelDrawFrame(SavedBootInfo);
  if Status = 0 then
  begin
    { Звіт про залізо друкується перед маркером, на який чекає run-qemu.sh. }
    WsmKernelHwReport(SavedBootInfo);
    Say('WSM-K0 FRAME status=ok'#10);
  end
  else
  begin
    Say('WSM-K0 FRAME status=fail code=');
    SayDec(Status);
    Say(#10);
  end;
  Stop;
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
