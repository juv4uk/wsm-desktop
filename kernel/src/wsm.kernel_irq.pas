{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K1: IDT/PIC/PIT/PS2 primitives implemented only in FPC inline assembler.
  Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  src/runtime.s (IDT/PIC/PIT/IRQ0) and src/drivers.s (i8042/PS2).
  Перенесення: окремі .s-коди замінені FPC asm-блоками згідно ADR 0033/H5.
}
unit wsm.kernel_irq;

{$mode fpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

procedure WsmKernelIrqInit; cdecl;
procedure WsmKernelIrqEnablePs2; cdecl;
function WsmKernelIrqTimerSelfTest: LongInt; cdecl;
function WsmKernelPs2Init: LongInt; cdecl;
function WsmKernelIrqPopRaw(var Raw: LongInt): LongInt; cdecl;
function WsmKernelIrqTicksRead: QWord; cdecl;
function WsmKernelIrqRawDroppedRead: QWord; cdecl;

{ Сторожовий таймер: озброїти, оновити позначку, зняти, спитати стан.
  Перевірка живе в обробнику IRQ0, бо саме він є життєвим пульсом ядра. }
procedure WsmKernelWatchdogArm(TimeoutTicks: QWord); cdecl;
procedure WsmKernelWatchdogKick; cdecl;
procedure WsmKernelWatchdogDisarm; cdecl;
function WsmKernelWatchdogArmed: Boolean; cdecl;

implementation

uses
  wsm.serial,
  wsm.crashlog,
  wsm.crash_screen,
  wsm.watchdog;

type
  TWsmIdtGate = packed record
    OffsetLow: Word;
    Selector: Word;
    Ist: Byte;
    Attributes: Byte;
    OffsetMiddle: Word;
    OffsetHigh: LongWord;
    Reserved: LongWord;
  end;

  TWsmIdtr = packed record
    Limit: Word;
    Base: QWord;
  end;

  TWsmIrqRawItems = array[0..255] of LongWord;

var
  WsmIrqIdt: array[0..255] of TWsmIdtGate;
  WsmIrqIdtr: TWsmIdtr;
  WsmIrqTicks: QWord = 0;
  WsmIrqRawDropped: QWord = 0;
  WsmIrqRawHead: LongWord = 0;
  WsmIrqRawTail: LongWord = 0;
  WsmIrqRawItems: TWsmIrqRawItems;

procedure PortOut(PortValue: Word; DataValue: Byte);
var
  PortLocal: Word;
  DataLocal: Byte;
begin
  PortLocal := PortValue;
  DataLocal := DataValue;
  asm
    mov dx, PortLocal
    mov al, DataLocal
    out dx, al
  end ['RAX', 'RDX'];
end;

function PortIn(PortValue: Word): Byte;
var
  PortLocal: Word;
  DataLocal: Byte;
begin
  PortLocal := PortValue;
  asm
    mov dx, PortLocal
    in al, dx
    mov DataLocal, al
  end ['RAX', 'RDX'];
  PortIn := DataLocal;
end;

function CurrentCodeSelector: Word;
var
  SelectorValue: Word;
begin
  asm
    mov ax, cs
    mov SelectorValue, ax
  end ['RAX'];
  CurrentCodeSelector := SelectorValue;
end;

procedure InstallGate(Vector: LongInt; Handler: Pointer; Selector: Word);
var
  AddressValue: QWord;
  Gate: ^TWsmIdtGate;
begin
  AddressValue := QWord(PtrUInt(Handler));
  Gate := @WsmIrqIdt[Vector];
  Gate^.OffsetLow := Word(AddressValue and $FFFF);
  Gate^.Selector := Selector;
  Gate^.Ist := 0;
  Gate^.Attributes := $8E;
  Gate^.OffsetMiddle := Word((AddressValue shr 16) and $FFFF);
  Gate^.OffsetHigh := LongWord(AddressValue shr 32);
  Gate^.Reserved := 0;
end;

procedure WsmLoadIdt; assembler; nostackframe;
asm
  lea rax, [rip + WsmIrqIdtr]
  lidt [rax]
  ret
end;

var
  { Сторожовий таймер. Нульовий дедлайн означає «не озброєний»; asm-обробник
    IRQ0 читає саме цю змінну, тому вона мусить лишатися тут, поруч із тіками. }
  WsmWatchdogDeadlineTick: QWord = WsmWatchdogDeadlineDisarmed;
  WsmWatchdogTimeout: QWord = WsmWatchdogTimeoutTicks;

  { Знімок кадру процесора. Його робить asm ДО вирівнювання стека: після
    and rsp,-16 вказівник уже не той, і RIP з RSP звідти не дістати. }
  WsmFaultRip: QWord = 0;
  WsmFaultRsp: QWord = 0;
  WsmFaultCr2: QWord = 0;
  WsmFatalCrashRecord: TWsmCrashRecord;

procedure WsmWatchdogPortWrite(Context: Pointer; Port: Word; Value: Byte); cdecl;
begin
  asm
    mov dx, Port
    mov al, Value
    out dx, al
  end;
end;

procedure WsmKernelWatchdogArm(TimeoutTicks: QWord); cdecl;
begin
  WsmWatchdogTimeout := TimeoutTicks;
  WsmWatchdogDeadlineTick := WsmWatchdogNextDeadline(WsmIrqTicks, WsmWatchdogTimeout);
end;

procedure WsmKernelWatchdogKick; cdecl;
begin
  if WsmWatchdogDeadlineTick <> WsmWatchdogDeadlineDisarmed then
    WsmWatchdogDeadlineTick := WsmWatchdogNextDeadline(WsmIrqTicks, WsmWatchdogTimeout);
end;

procedure WsmKernelWatchdogDisarm; cdecl;
begin
  WsmWatchdogDeadlineTick := WsmWatchdogDeadlineDisarmed;
end;

function WsmKernelWatchdogArmed: Boolean; cdecl;
begin
  WsmKernelWatchdogArmed := WsmWatchdogDeadlineTick <> WsmWatchdogDeadlineDisarmed;
end;

{ Сюди стрибає обробник IRQ0, коли цикл ядра замовк. Не повертається:
  або машина пішла на перезапуск, або ядро зупиняється з доказом у serial. }
procedure WsmWatchdogExpirePath; cdecl;
begin
  Say('WSM-WATCHDOG expired ticks=');
  SayDec(WsmIrqTicks);
  Say(' deadline=');
  SayDec(WsmWatchdogDeadlineTick);
  Say(#10);
  { Маркер друкуємо ДО пульсу: reset спрацьовує одразу, і рядок після нього
    вже нікуди не потрапляє. }
  Say('WSM-WATCHDOG reset status=requested'#10);
  if not WsmWatchdogResetMachine then
    Say('WSM-WATCHDOG reset status=unavailable'#10);
  while True do
  begin
    asm cli end;
    asm hlt end;
  end;
end;

procedure WsmExceptionReport(Vector: LongWord; ErrorCode: QWord); cdecl;
begin
  { Записуємо фіксований знімок до serial-виводу: fatal path не повертається. }
  WsmCrashRecordCapture(WsmFatalCrashRecord, Vector, ErrorCode,
    WsmFaultRip, WsmFaultRsp, WsmFaultCr2, WsmIrqTicks);

  Say('WSM-EXCEPTION vector=0x');
  SayHex(Vector, 8);
  Say(' error=0x');
  SayHex(LongWord(ErrorCode), 8);
  Say(#10);
  { Окремими рядками, а не в тому самому: kernel/run-qemu.sh шукає перший
    рядок дослівно (wait_marker), і він мусить лишитися незмінним. }
  Say('WSM-EXCEPTION rip=0x');
  SayHex64(WsmFaultRip, 16);
  Say(#10);
  Say('WSM-EXCEPTION rsp=0x');
  SayHex64(WsmFaultRsp, 16);
  Say(#10);
  { CR2 - адреса, до якої не було доступу. Для #PF (вектор 14) це головне
    число; для інших векторів воно лишає слід останньої такої відмови. }
  Say('WSM-EXCEPTION cr2=0x');
  SayHex64(WsmFaultCr2, 16);
  Say(#10);

  { Єдиний рядок-знімок для журналу; попередні WSM-EXCEPTION маркери не змінюємо. }
  Say('WSM-CRASH version=1 vector=0x');
  SayHex(WsmFatalCrashRecord.Vector, 8);
  Say(' error=0x');
  SayHex64(WsmFatalCrashRecord.ErrorCode, 16);
  Say(' rip=0x');
  SayHex64(WsmFatalCrashRecord.Rip, 16);
  Say(' rsp=0x');
  SayHex64(WsmFatalCrashRecord.Rsp, 16);
  Say(' cr2=0x');
  SayHex64(WsmFatalCrashRecord.Cr2, 16);
  Say(' ticks=');
  SayDec(WsmFatalCrashRecord.Ticks);
  Say(' crc32=0x');
  SayHex(WsmFatalCrashRecord.Checksum, 8);
  if WsmCrashRecordValid(WsmFatalCrashRecord) then
    Say(' valid=yes'#10)
  else
    Say(' valid=no'#10);

  { Показати аварію на екрані, а не лише в serial: до цього кадр стола
    застигав, і з екрана годі було сказати, що машина впала. Малюємо після
    запису, щоб знімок екрана й serial-запис описували одну подію. }
  if WsmCrashScreenPaint(Vector) = WsmCrashScreenPainted then
    Say('WSM-CRASH SCREEN status=ok'#10)
  else
    Say('WSM-CRASH SCREEN status=unavailable'#10);
end;

procedure WsmExceptionFatal; assembler; nostackframe; public name 'wsm_exception_fatal';
asm
  cli
  // Кадр після входу в обробник: [rsp]=RIP, +8=CS, +16=RFLAGS, +24=RSP, +32=SS.
  // Ядро працює лише в ring 0, тож кадр завжди п'ятислівний; для векторів із
  // кодом помилки заглушка вже зробила add rsp,8, тому [rsp] і тут це RIP.
  mov rax, qword ptr [rsp]
  mov qword ptr [rip + WsmFaultRip], rax
  mov rax, qword ptr [rsp + 24]
  mov qword ptr [rip + WsmFaultRsp], rax
  mov rax, cr2
  mov qword ptr [rip + WsmFaultCr2], rax
  // CPU may interrupt at arbitrary stack depth. Fatal path never returns.
  and rsp, -16
  call WsmExceptionReport
@halt:
  cli
  hlt
  jmp @halt
end;

procedure WsmException0; assembler; nostackframe; public name 'wsm_exception_0';
asm
  cli
  mov edi, 0
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException1; assembler; nostackframe; public name 'wsm_exception_1';
asm
  cli
  mov edi, 1
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException2; assembler; nostackframe; public name 'wsm_exception_2';
asm
  cli
  mov edi, 2
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException3; assembler; nostackframe; public name 'wsm_exception_3';
asm
  cli
  mov edi, 3
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException4; assembler; nostackframe; public name 'wsm_exception_4';
asm
  cli
  mov edi, 4
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException5; assembler; nostackframe; public name 'wsm_exception_5';
asm
  cli
  mov edi, 5
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException6; assembler; nostackframe; public name 'wsm_exception_6';
asm
  cli
  mov edi, 6
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException7; assembler; nostackframe; public name 'wsm_exception_7';
asm
  cli
  mov edi, 7
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException8; assembler; nostackframe; public name 'wsm_exception_8';
asm
  cli
  mov edi, 8
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException9; assembler; nostackframe; public name 'wsm_exception_9';
asm
  cli
  mov edi, 9
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException10; assembler; nostackframe; public name 'wsm_exception_10';
asm
  cli
  mov edi, 10
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException11; assembler; nostackframe; public name 'wsm_exception_11';
asm
  cli
  mov edi, 11
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException12; assembler; nostackframe; public name 'wsm_exception_12';
asm
  cli
  mov edi, 12
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException13; assembler; nostackframe; public name 'wsm_exception_13';
asm
  cli
  mov edi, 13
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException14; assembler; nostackframe; public name 'wsm_exception_14';
asm
  cli
  mov edi, 14
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException15; assembler; nostackframe; public name 'wsm_exception_15';
asm
  cli
  mov edi, 15
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException16; assembler; nostackframe; public name 'wsm_exception_16';
asm
  cli
  mov edi, 16
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException17; assembler; nostackframe; public name 'wsm_exception_17';
asm
  cli
  mov edi, 17
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException18; assembler; nostackframe; public name 'wsm_exception_18';
asm
  cli
  mov edi, 18
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException19; assembler; nostackframe; public name 'wsm_exception_19';
asm
  cli
  mov edi, 19
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException20; assembler; nostackframe; public name 'wsm_exception_20';
asm
  cli
  mov edi, 20
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException21; assembler; nostackframe; public name 'wsm_exception_21';
asm
  cli
  mov edi, 21
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException22; assembler; nostackframe; public name 'wsm_exception_22';
asm
  cli
  mov edi, 22
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException23; assembler; nostackframe; public name 'wsm_exception_23';
asm
  cli
  mov edi, 23
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException24; assembler; nostackframe; public name 'wsm_exception_24';
asm
  cli
  mov edi, 24
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException25; assembler; nostackframe; public name 'wsm_exception_25';
asm
  cli
  mov edi, 25
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException26; assembler; nostackframe; public name 'wsm_exception_26';
asm
  cli
  mov edi, 26
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException27; assembler; nostackframe; public name 'wsm_exception_27';
asm
  cli
  mov edi, 27
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException28; assembler; nostackframe; public name 'wsm_exception_28';
asm
  cli
  mov edi, 28
  xor esi, esi
  jmp WsmExceptionFatal
end;

procedure WsmException29; assembler; nostackframe; public name 'wsm_exception_29';
asm
  cli
  mov edi, 29
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException30; assembler; nostackframe; public name 'wsm_exception_30';
asm
  cli
  mov edi, 30
  mov rsi, qword ptr [rsp]
  add rsp, 8
  jmp WsmExceptionFatal
end;

procedure WsmException31; assembler; nostackframe; public name 'wsm_exception_31';
asm
  cli
  mov edi, 31
  xor esi, esi
  jmp WsmExceptionFatal
end;


procedure WsmIrq0Handler; assembler; nostackframe; public name 'wsm_irq0_handler';
asm
  push rax
  push rdx
  inc qword ptr [rip + WsmIrqTicks]
  mov dx, 20h
  mov al, 20h
  out dx, al
  pop rdx
  pop rax
  { Сторожовий таймер перевіряємо тут, у самому пульсі: якщо цикл ядра
    замовк, іншого місця, яке це помітить, немає. rax і rdx зберігаємо
    навколо перевірки: перервана програма про обробник нічого не знає, і
    зіпсований rax коштує їй #PF на першому ж вказівнику. }
  push rax
  push rdx
  mov rax, qword ptr [rip + WsmWatchdogDeadlineTick]
  test rax, rax
  jz @irq0_done
  mov rdx, qword ptr [rip + WsmIrqTicks]
  cmp rdx, rax
  jb @irq0_done
  { Прострочено: назад дороги немає, тож регістри вже не рятуємо. }
  and rsp, -16
  sub rsp, 8
  jmp WsmWatchdogExpirePath
@irq0_done:
  pop rdx
  pop rax
  iretq
end;

procedure WsmIrq1Handler; assembler; nostackframe; public name 'wsm_irq1_handler';
asm
  push rax
  push rbx
  push rcx
  push rdx
  mov dx, 64h
  in al, dx
  test al, 01h
  jz @irq1_eoi
  mov cl, al
  mov dx, 60h
  in al, dx
  test cl, 0C0h
  jnz @irq1_eoi
  movzx eax, al
  test cl, 20h
  jz @irq1_enqueue
  or eax, 100h
@irq1_enqueue:
  mov ecx, dword ptr [rip + WsmIrqRawHead]
  mov edx, dword ptr [rip + WsmIrqRawTail]
  mov ebx, ecx
  sub ebx, edx
  cmp ebx, 256
  jae @irq1_overflow
  mov ebx, ecx
  and ebx, 255
  lea rdx, [rip + WsmIrqRawItems]
  mov dword ptr [rdx + rbx*4], eax
  inc ecx
  mov dword ptr [rip + WsmIrqRawHead], ecx
  jmp @irq1_eoi
@irq1_overflow:
  inc qword ptr [rip + WsmIrqRawDropped]
@irq1_eoi:
  mov dx, 20h
  mov al, 20h
  out dx, al
  pop rdx
  pop rcx
  pop rbx
  pop rax
  iretq
end;

procedure WsmIrq12Handler; assembler; nostackframe; public name 'wsm_irq12_handler';
asm
  push rax
  push rbx
  push rcx
  push rdx
  mov dx, 64h
  in al, dx
  test al, 01h
  jz @irq12_eoi
  mov cl, al
  mov dx, 60h
  in al, dx
  test cl, 0C0h
  jnz @irq12_eoi
  movzx eax, al
  test cl, 20h
  jz @irq12_enqueue
  or eax, 100h
@irq12_enqueue:
  mov ecx, dword ptr [rip + WsmIrqRawHead]
  mov edx, dword ptr [rip + WsmIrqRawTail]
  mov ebx, ecx
  sub ebx, edx
  cmp ebx, 256
  jae @irq12_overflow
  mov ebx, ecx
  and ebx, 255
  lea rdx, [rip + WsmIrqRawItems]
  mov dword ptr [rdx + rbx*4], eax
  inc ecx
  mov dword ptr [rip + WsmIrqRawHead], ecx
  jmp @irq12_eoi
@irq12_overflow:
  inc qword ptr [rip + WsmIrqRawDropped]
@irq12_eoi:
  mov dx, 0A0h
  mov al, 20h
  out dx, al
  mov dx, 20h
  out dx, al
  pop rdx
  pop rcx
  pop rbx
  pop rax
  iretq
end;

procedure WsmKernelIrqInit; cdecl; public name 'wsm_irq_init';
var
  I: LongInt;
  Selector: Word;
begin
  { Перезапуск зі сторожового таймера йде тим самим шляхом, що й у
    wsm.power: пульс 0xFE у порт 0x64. Тут він прив'язаний до asm-запису
    порту, щоб wsm.watchdog лишався без залежності від заліза. }
  WsmWatchdogBindReset(@WsmWatchdogPortWrite, nil);
  asm
    cli
    cld
  end;
  for I := 0 to 255 do
  begin
    WsmIrqIdt[I].OffsetLow := 0;
    WsmIrqIdt[I].Selector := 0;
    WsmIrqIdt[I].Ist := 0;
    WsmIrqIdt[I].Attributes := 0;
    WsmIrqIdt[I].OffsetMiddle := 0;
    WsmIrqIdt[I].OffsetHigh := 0;
    WsmIrqIdt[I].Reserved := 0;
  end;

  Selector := CurrentCodeSelector;
  InstallGate(0, @WsmException0, Selector);
  InstallGate(1, @WsmException1, Selector);
  InstallGate(2, @WsmException2, Selector);
  InstallGate(3, @WsmException3, Selector);
  InstallGate(4, @WsmException4, Selector);
  InstallGate(5, @WsmException5, Selector);
  InstallGate(6, @WsmException6, Selector);
  InstallGate(7, @WsmException7, Selector);
  InstallGate(8, @WsmException8, Selector);
  InstallGate(9, @WsmException9, Selector);
  InstallGate(10, @WsmException10, Selector);
  InstallGate(11, @WsmException11, Selector);
  InstallGate(12, @WsmException12, Selector);
  InstallGate(13, @WsmException13, Selector);
  InstallGate(14, @WsmException14, Selector);
  InstallGate(15, @WsmException15, Selector);
  InstallGate(16, @WsmException16, Selector);
  InstallGate(17, @WsmException17, Selector);
  InstallGate(18, @WsmException18, Selector);
  InstallGate(19, @WsmException19, Selector);
  InstallGate(20, @WsmException20, Selector);
  InstallGate(21, @WsmException21, Selector);
  InstallGate(22, @WsmException22, Selector);
  InstallGate(23, @WsmException23, Selector);
  InstallGate(24, @WsmException24, Selector);
  InstallGate(25, @WsmException25, Selector);
  InstallGate(26, @WsmException26, Selector);
  InstallGate(27, @WsmException27, Selector);
  InstallGate(28, @WsmException28, Selector);
  InstallGate(29, @WsmException29, Selector);
  InstallGate(30, @WsmException30, Selector);
  InstallGate(31, @WsmException31, Selector);
  InstallGate(32, @WsmIrq0Handler, Selector);
  InstallGate(33, @WsmIrq1Handler, Selector);
  InstallGate(44, @WsmIrq12Handler, Selector);

  WsmIrqIdtr.Limit := SizeOf(WsmIrqIdt) - 1;
  WsmIrqIdtr.Base := QWord(PtrUInt(@WsmIrqIdt[0]));
  WsmLoadIdt;

  { Remap 8259 PIC: master 20h..27h, slave 28h..2Fh. }
  PortOut($20, $11);
  PortOut($A0, $11);
  PortOut($21, $20);
  PortOut($A1, $28);
  PortOut($21, $04);
  PortOut($A1, $02);
  PortOut($21, $01);
  PortOut($A1, $01);

  { Initially only PIT IRQ0 is unmasked. PS/2 stays masked until ACK. }
  PortOut($21, $FE);
  PortOut($A1, $FF);

  { PIT channel 0, mode 3, divisor 1193 ~= 1000 Hz. }
  PortOut($43, $36);
  PortOut($40, $A9);
  PortOut($40, $04);

  WsmIrqTicks := 0;
  WsmIrqRawDropped := 0;
  WsmIrqRawHead := 0;
  WsmIrqRawTail := 0;
end;

procedure WsmKernelIrqEnablePs2; cdecl; public name 'wsm_irq_enable_ps2';
begin
  asm cli end;
  PortOut($21, $F8);
  PortOut($A1, $EF);
end;

function WsmKernelIrqTimerSelfTest: LongInt; cdecl; public name 'wsm_irq_timer_selftest';
var
  Spins: LongInt;
  TicksObserved: QWord;
begin
  WsmKernelIrqTimerSelfTest := 0;
  asm cli end;
  WsmIrqTicks := 0;
  asm sti end;

  Spins := 100000000;
  while (Spins > 0) and (WsmIrqTicks < 8) do
  begin
    asm pause end;
    Dec(Spins);
  end;
  asm cli end;
  if WsmIrqTicks < 8 then Exit;

  { Mask IRQ0 while it is the only unmasked master IRQ. }
  PortOut($21, PortIn($21) or $01);
  WsmIrqTicks := 0;
  asm sti end;
  Spins := 100000000;
  while Spins > 0 do
  begin
    if WsmIrqTicks <> 0 then Break;
    asm pause end;
    Dec(Spins);
  end;
  asm cli end;
  TicksObserved := WsmIrqTicks;
  PortOut($21, PortIn($21) and $FE);
  if TicksObserved <> 0 then Exit;
  WsmKernelIrqTimerSelfTest := 1;
end;

function WaitInputEmpty: Boolean;
var
  Spins: LongInt;
begin
  for Spins := 1 to 100000 do
    if (PortIn($64) and $02) = 0 then begin WaitInputEmpty := True; Exit; end;
  WaitInputEmpty := False;
end;

function WaitOutputFull: Boolean;
var
  Spins: LongInt;
begin
  for Spins := 1 to 100000 do
    if (PortIn($64) and $01) <> 0 then begin WaitOutputFull := True; Exit; end;
  WaitOutputFull := False;
end;

function DrainOutput: Boolean;
var
  Count: LongInt;
begin
  Count := 64;
  while Count > 0 do
  begin
    if (PortIn($64) and $01) = 0 then begin DrainOutput := True; Exit; end;
    PortIn($60);
    Dec(Count);
  end;
  DrainOutput := (PortIn($64) and $01) = 0;
end;

function SendKeyboard(Command: Byte): Boolean;
var
  Attempt: LongInt;
  Response: Byte;
begin
  for Attempt := 1 to 3 do
  begin
    if not WaitInputEmpty then begin SendKeyboard := False; Exit; end;
    PortOut($60, Command);
    if not WaitOutputFull then begin SendKeyboard := False; Exit; end;
    Response := PortIn($60);
    if Response = $FA then begin SendKeyboard := True; Exit; end;
    if Response <> $FE then begin SendKeyboard := False; Exit; end;
  end;
  SendKeyboard := False;
end;

function SendMouse(Command: Byte): Boolean;
var
  Attempt: LongInt;
  Response: Byte;
begin
  for Attempt := 1 to 3 do
  begin
    if not WaitInputEmpty then begin SendMouse := False; Exit; end;
    PortOut($64, $D4);
    if not WaitInputEmpty then begin SendMouse := False; Exit; end;
    PortOut($60, Command);
    if not WaitOutputFull then begin SendMouse := False; Exit; end;
    Response := PortIn($60);
    if Response = $FA then begin SendMouse := True; Exit; end;
    if Response <> $FE then begin SendMouse := False; Exit; end;
  end;
  SendMouse := False;
end;

function WsmKernelPs2Init: LongInt; cdecl; public name 'wsm_ps2_init';
var
  Config: Byte;
begin
  WsmKernelPs2Init := 0;
  asm cli end;
  if not DrainOutput then Exit;
  if not WaitInputEmpty then Exit;
  PortOut($64, $AE);
  if not WaitInputEmpty then Exit;
  PortOut($64, $A8);

  if not WaitInputEmpty then Exit;
  PortOut($64, $20);
  if not WaitOutputFull then Exit;
  Config := PortIn($60);
  Config := (Config and $CF) or $43; { clocks on, IRQ1, IRQ12, Set-1 translation }

  if not WaitInputEmpty then Exit;
  PortOut($64, $60);
  if not WaitInputEmpty then Exit;
  PortOut($60, Config);

  if not SendKeyboard($F4) then Exit;
  if not SendMouse($F6) then Exit;
  if not SendMouse($F4) then Exit;
  WsmKernelPs2Init := 1;
end;

function WsmKernelIrqPopRaw(var Raw: LongInt): LongInt; cdecl; assembler; nostackframe; public name 'wsm_irq_pop_raw';
asm
  push rbx
  pushfq
  cli
  mov eax, dword ptr [rip + WsmIrqRawHead]
  mov ecx, dword ptr [rip + WsmIrqRawTail]
  cmp eax, ecx
  je @raw_empty
  mov edx, ecx
  and edx, 255
  lea rbx, [rip + WsmIrqRawItems]
  mov eax, dword ptr [rbx + rdx*4]
  mov dword ptr [rdi], eax
  inc ecx
  mov dword ptr [rip + WsmIrqRawTail], ecx
  mov eax, 1
  popfq
  pop rbx
  ret
@raw_empty:
  xor eax, eax
  popfq
  pop rbx
  ret
end;

function WsmKernelIrqTicksRead: QWord; cdecl; assembler; nostackframe; public name 'wsm_irq_ticks_read';
asm
  mov rax, qword ptr [rip + WsmIrqTicks]
  ret
end;

function WsmKernelIrqRawDroppedRead: QWord; cdecl; assembler; nostackframe; public name 'wsm_irq_raw_dropped_read';
asm
  mov rax, qword ptr [rip + WsmIrqRawDropped]
  ret
end;

end.
