{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Гіпервізор «Вишні»: увійти у VMX root, запустити пробного гостя й записати, що
  він робив.

  Гість живе в тому самому адресному просторі, що й ядро, але пам'ять бачить
  через EPT (wsm.ept): тотожно всю пам'ять і вікна пристроїв. Виходи в ядро дають CPUID, RDMSR,
  порти, HLT і запис у сторожову сторінку; кожен потрапляє в журнал
  (wsm.vmx_journal). Ядро спостерігає й пропускає дію як є. Для запису в
  сторожову сторінку це означає: дозволити запис, виконати рівно одну
  інструкцію (пастка трасування TF, #DB у ядро) і знову
  заборонити. MTF не взято: вкладений KVM його не дає. Винятком є власний лист CPUID, яким гість
  і гіпервізор переконуються, що регістри проходять в обидва боки.

  Зберігаються всі регістри загального призначення гостя. Гість доводить це сам:
  кладе в кожен свою позначку й двічі виходить, а ядро між виходами звіряє.

  Дійсно виконується лише під гіпервізором (QEMU з вкладеною віртуалізацією). На
  фізичній машині ядро тільки повідомляє, чи є VT-x: вхід у VMX там ще не
  перевірений, а зависання забрало б у власника всю систему.

  Маркери в serial:
    WSM-VMX support=none|yes reason=physical|hypervisor
    WSM-VMX FAIL step=... [err=N]
    WSM-VMX LOG n=N reason=назва rip=0x.. [подробиці]
    WSM-VMX REGS=ok
    WSM-VMX WATCH=ok
    WSM-VMX GUEST=ok exits=10 }
unit wsm.vmx;
{$mode fpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

procedure WsmKernelVmxProbe(BootInfo: Pointer);
{ Рядок для вікна ~Система~; False, коли проби не було. }
function WsmVmxLine(var Line: AnsiString): Boolean;

implementation

uses
  wsm.cpu,
  wsm.bootinfo,
  wsm.serial,
  wsm.ept,
  wsm.kernel_vtd,
  wsm.mmio_decode,
  wsm.pci,
  wsm.memmap,
  wsm.vmx_journal;

const
  PageBytes = 4096;

  MsrFeatureControl = $3A;
  MsrVmxBasic = $480;
  MsrVmxPin = $481;
  MsrVmxProc = $482;
  MsrVmxExit = $483;
  MsrVmxEntry = $484;
  MsrVmxCr0Fixed0 = $486;
  MsrVmxCr0Fixed1 = $487;
  MsrVmxCr4Fixed0 = $488;
  MsrVmxCr4Fixed1 = $489;
  MsrVmxTruePin = $48D;       { TRUE_PIN, PROC, EXIT, ENTRY ідуть поспіль }
  MsrVmxProc2 = $48B;
  MsrVmxEptCap = $48C;
  MsrFsBase = LongWord($C0000100);
  MsrGsBase = LongWord($C0000101);

  SelCode = $08;              { ті самі селектори, що в GDT завантажувача }
  SelData = $10;
  SelTss = $18;

  MsrEfer = LongWord($C0000080);

  HvLeaf = $40000000;
  HvSignature = $68737956;    { 'Vysh' }

  MonitorTrap = LongWord(1) shl 27;  { вихід після однієї команди; гість цього не бачить }
  FlagTrace = $100;                  { RFLAGS.TF: де MTF нема (вкладений KVM під Hyper-V) }
  DebugException = 1;
  PatternBase = LongWord($5A000000);   { позначка регістра: база + його номер }
  WatchFirst = LongWord($00001234);
  WatchSecond = LongWord($00005678);
  HighMark = QWord($5649534841525059);   { "VYSHARIV": слово над 4 ГіБ }
  FourGiB = QWord(1) shl 32;
  EduId = LongWord($11E81234);         { виробник і пристрій "edu" }
  EduWrite = LongWord($12345678);      { пристрій повертає це інвертованим }

type
  TDescriptorPtr = packed record
    Limit: Word;
    Base: QWord;
  end;

var
  { Кожній області потрібна ціла вирівняна сторінка; беремо із запасом. }
  Raw: array[0..5 * PageBytes - 1] of Byte;
  Gdt: array[0..4] of QWord;
  Tss: array[0..103] of Byte;
  GuestStack: array[0..4095] of Byte;

  { Регістри гостя за номерами процесора: rax, rcx, rdx, rbx, (rsp), rbp, rsi,
    rdi, r8..r15. Місце rsp порожнє: він у VMCS. }
  GuestRegs: array[0..15] of QWord;
  Resuming: Byte;
  WatchedAddress: QWord;          { віртуальна адреса сторожової сторінки }
  WatchRaw: array[0..2 * PageBytes - 1] of Byte;
  EptRaw: array[0..(WsmEptPages + 1) * PageBytes - 1] of Byte;
  Ept: TWsmEpt;
  PhysOffset: QWord;
  MapRegions: PByte;              { карта пам'яті з BootInfo, для EPT }
  MapCount: QWord;
  { Пам'ять над 4 ГіБ, яку читає пробний гість: 0, коли її нема. }
  HighPointer, HighSeen, HighSaved: QWord;
  { Пробний пристрій QEMU "edu": фізичне й віртуальне вікно його регістрів. }
  EduPhys, EduPointer, EduSeen: QWord;
  { Доступ, який чекає кроку команди, щоб потрапити в журнал. }
  ProcControls: LongWord;
  HaveMtf: Boolean;
  Pending: Boolean;
  PendingExit: TWsmVmExit;
  PendingInsn: TWsmMmio;
  Journal: TWsmVmJournal;

function ReadMsr(Index: LongWord): QWord; assembler; nostackframe;
asm
  mov ecx, edi
  rdmsr
  shl rdx, 32
  or rax, rdx
end;

procedure WriteMsr(Index: LongWord; Value: QWord); assembler; nostackframe;
asm
  mov ecx, edi
  mov rax, rsi
  mov rdx, rsi
  shr rdx, 32
  wrmsr
end;

function ReadCr0: QWord; assembler; nostackframe;
asm
  mov rax, cr0
end;

function ReadCr3: QWord; assembler; nostackframe;
asm
  mov rax, cr3
end;

function ReadCr4: QWord; assembler; nostackframe;
asm
  mov rax, cr4
end;

procedure WriteCr0(Value: QWord); assembler; nostackframe;
asm
  mov cr0, rdi
end;

procedure WriteCr4(Value: QWord); assembler; nostackframe;
asm
  mov cr4, rdi
end;

function ReadFlags: QWord; assembler; nostackframe;
asm
  pushfq
  pop rax
  cli
end;

procedure WriteFlags(Value: QWord); assembler; nostackframe;
asm
  push rdi
  popfq
end;

procedure ReadGdtr(var P: TDescriptorPtr); assembler; nostackframe;
asm
  sgdt [rdi]
end;

procedure ReadIdtr(var P: TDescriptorPtr); assembler; nostackframe;
asm
  sidt [rdi]
end;

procedure LoadGdtAndTss(var P: TDescriptorPtr); assembler; nostackframe;
asm
  lgdt [rdi]
  mov ax, SelTss
  ltr ax
end;

{ VMX-інструкції звітують прапорцями: CF або ZF означають відмову. }
function VmxOn(var Region: QWord): Boolean; assembler; nostackframe;
asm
  vmxon qword ptr [rdi]
  seta al
end;

function VmClear(var Region: QWord): Boolean; assembler; nostackframe;
asm
  vmclear qword ptr [rdi]
  seta al
end;

function VmPtrLoad(var Region: QWord): Boolean; assembler; nostackframe;
asm
  vmptrld qword ptr [rdi]
  seta al
end;

procedure VmxOff; assembler; nostackframe;
asm
  vmxoff
end;

{ VMREAD і VMWRITE задані байтами: таблиця асемблера FPC знає їх лише з
  32-бітними регістрами, а GNU as такі в 64-бітному режимі відкидає.
  0F 79 /r: VMWRITE поле(reg), значення(r/m). 0F 78 /r: VMREAD куди(r/m), поле(reg). }
function VmWriteRaw(Field, Value: QWord): Boolean; assembler; nostackframe;
asm
  db $0F, $79, $FE          // vmwrite rdi, rsi
  seta al
end;

function VmRead(Field: QWord): QWord; assembler; nostackframe;
asm
  db $0F, $78, $F8          // vmread rax, rdi
end;

var
  WritesFailed: LongInt;

procedure VmWrite(Field, Value: QWord);
begin
  if not VmWriteRaw(Field, Value) then
    Inc(WritesFailed);
end;

{ VMX вимагає скинути закешовані переклади після зміни таблиць EPT. }
procedure InvEptSingle(var Descriptor); assembler; nostackframe;
asm
  mov rsi, rdi
  mov rdi, 1                                // один контекст
  db $66, $0F, $38, $80, $3E                // invept rdi, [rsi]
end;

{ Вхід у гостя. 0: гість вийшов у ядро; 1: VMLAUNCH/VMRESUME не відбувся.
  Перед входом усі регістри беруться з GuestRegs, після виходу всі туди ж. }
function RunGuest: QWord; assembler; nostackframe;
asm
  push rbx
  push rbp
  push r12
  push r13
  push r14
  push r15
  db $B8, $14, $6C, $00, $00 // mov eax, HOST_RSP ($6C14)
  db $0F, $79, $C4          // vmwrite rax, rsp
  lea rdx, [rip + @exited]
  db $B8, $16, $6C, $00, $00 // mov eax, HOST_RIP ($6C16)
  db $0F, $79, $C2          // vmwrite rax, rdx
  lea rax, [rip + GuestRegs]
  mov rcx, qword ptr [rax + 8]
  mov rdx, qword ptr [rax + 16]
  mov rbx, qword ptr [rax + 24]
  mov rbp, qword ptr [rax + 40]
  mov rsi, qword ptr [rax + 48]
  mov rdi, qword ptr [rax + 56]
  mov r8, qword ptr [rax + 64]
  mov r9, qword ptr [rax + 72]
  mov r10, qword ptr [rax + 80]
  mov r11, qword ptr [rax + 88]
  mov r12, qword ptr [rax + 96]
  mov r13, qword ptr [rax + 104]
  mov r14, qword ptr [rax + 112]
  mov r15, qword ptr [rax + 120]
  cmp byte ptr [rip + Resuming], 0          // прапорці ставимо, поки rax ще вказівник
  mov rax, qword ptr [rax]                  // mov прапорців не чіпає
  jnz @resume
  vmlaunch
  jmp @failed
@resume:
  vmresume
@failed:
  mov rax, 1
  jmp @out
@exited:
  push rax
  lea rax, [rip + GuestRegs]
  mov qword ptr [rax + 8], rcx
  mov qword ptr [rax + 16], rdx
  mov qword ptr [rax + 24], rbx
  mov qword ptr [rax + 40], rbp
  mov qword ptr [rax + 48], rsi
  mov qword ptr [rax + 56], rdi
  mov qword ptr [rax + 64], r8
  mov qword ptr [rax + 72], r9
  mov qword ptr [rax + 80], r10
  mov qword ptr [rax + 88], r11
  mov qword ptr [rax + 96], r12
  mov qword ptr [rax + 104], r13
  mov qword ptr [rax + 112], r14
  mov qword ptr [rax + 120], r15
  pop rcx
  mov qword ptr [rax], rcx
  xor rax, rax
@out:
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbp
  pop rbx
end;

procedure GuestCode; assembler; nostackframe;
asm
  mov eax, HvLeaf
  xor ecx, ecx
  cpuid
  mov eax, ebx
  cpuid
  mov ecx, $C0000080
  rdmsr
  out $80, al
  in al, $80
  // два записи в сторожову сторінку
  mov rax, qword ptr [rip + WatchedAddress]
  mov dword ptr [rax], WatchFirst
  mov dword ptr [rax + 4], WatchSecond
  // команда, яку гіпервізор не виконує сам: перевіряє шлях кроку
  add dword ptr [rax + 8], 1
  // слово з пам'яті над 4 ГіБ: EPT мусить його накрити, інакше вихід і відмова
  mov rax, qword ptr [rip + HighPointer]
  test rax, rax
  jz @nohigh
  mov rax, qword ptr [rax]
  mov qword ptr [rip + HighSeen], rax
@nohigh:
  // регістри пристрою: прочитати назву, записати число, прочитати відповідь
  mov rax, qword ptr [rip + EduPointer]
  test rax, rax
  jz @nodevice
  mov ecx, dword ptr [rax]
  mov dword ptr [rax + 4], EduWrite
  mov edx, dword ptr [rax + 4]
  mov dword ptr [rip + EduSeen], edx
@nodevice:
  // позначка в кожному регістрі, потім два виходи без зміни регістрів
  mov rax, $5A000000
  mov rcx, $5A000001
  mov rdx, $5A000002
  mov rbx, $5A000003
  mov rbp, $5A000005
  mov rsi, $5A000006
  mov rdi, $5A000007
  mov r8, $5A000008
  mov r9, $5A000009
  mov r10, $5A00000A
  mov r11, $5A00000B
  mov r12, $5A00000C
  mov r13, $5A00000D
  mov r14, $5A00000E
  mov r15, $5A00000F
  out $80, al
  out $80, al
  hlt
@stay:
  jmp @stay
end;

{ Обхід чинних таблиць сторінок: VMXON і VMCS задаються фізичними адресами. }
function Walk(Root, Virt: QWord): QWord;
var
  Entry: QWord;
  Level: LongInt;
  Shift: LongInt;
begin
  Entry := Root;
  for Level := 4 downto 1 do
  begin
    Shift := 12 + 9 * (Level - 1);
    Entry := PQWord(PtrUInt(PhysOffset + (Entry and QWord($000FFFFFFFFFF000)) +
      ((Virt shr Shift) and 511) * 8))^;
    if (Entry and 1) = 0 then
    begin Walk := 0; Exit; end;
    if (Level > 1) and (Level < 4) and ((Entry and $80) <> 0) then
    begin
      Walk := (Entry and QWord($000FFFFFFFFFF000) and not ((QWord(1) shl Shift) - 1)) or
        (Virt and ((QWord(1) shl Shift) - 1));
      Exit;
    end;
  end;
  Walk := (Entry and QWord($000FFFFFFFFFF000)) or (Virt and $FFF);
end;

function VirtToPhys(Virt: QWord): QWord;
begin
  VirtToPhys := Walk(ReadCr3, Virt);
end;

{ Порт і ширина з кваліфікації виходу: пропускаємо доступ гостя як є. }
function PortIn(Port: Word; Size: Byte; Old: QWord): QWord;
var
  V: LongWord;
begin
  case Size of
    1:
      begin
        asm
          mov dx, Port
          in al, dx
          movzx eax, al
          mov V, eax
        end;
        PortIn := (Old and not QWord($FF)) or V;
      end;
    2:
      begin
        asm
          mov dx, Port
          in ax, dx
          movzx eax, ax
          mov V, eax
        end;
        PortIn := (Old and not QWord($FFFF)) or V;
      end;
  else
    asm
      mov dx, Port
      in eax, dx
      mov V, eax
    end;
    PortIn := V;                { 32-бітний запис обнуляє старшу половину }
  end;
end;

procedure PortOut(Port: Word; Size: Byte; Value: LongWord);
begin
  case Size of
    1:
      asm
        mov eax, Value
        mov dx, Port
        out dx, al
      end;
    2:
      asm
        mov eax, Value
        mov dx, Port
        out dx, ax
      end;
  else
    asm
      mov eax, Value
      mov dx, Port
      out dx, eax
    end;
  end;
end;

function Page(Index: LongInt): PByte;
var
  I: LongInt;
begin
  Page := PByte((PtrUInt(@Raw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1));
  Inc(Page, Index * PageBytes);
  for I := 0 to PageBytes - 1 do
    Page[I] := 0;
end;

var
  Attempted: Boolean = False;
  GuestOk: Boolean = False;
  FailStep: PAnsiChar = nil;    { перший крок відмови }

procedure Fail(Step: PAnsiChar);
begin
  if FailStep = nil then
    FailStep := Step;
  Say('WSM-VMX FAIL step=');
  Say(Step);
  Say(#10);
end;

{ Обов'язкові біти беруться з MSR: молодша половина мусить бути 1, старша
  каже, що дозволено. }
function Controls(Msr: LongWord; Wanted: LongWord; var Value: LongWord): Boolean;
var
  Cap: QWord;
begin
  Cap := ReadMsr(Msr);
  Value := (Wanted or LongWord(Cap)) and LongWord(Cap shr 32);
  Controls := (Value and Wanted) = Wanted;
end;

{ Свій GDT із TSS: у GDT завантажувача TSS нема, а VMX вимагає ненульовий TR. }
procedure InstallTss;
var
  Base: QWord;
  P: TDescriptorPtr;
  I: LongInt;
begin
  for I := 0 to High(Tss) do
    Tss[I] := 0;
  Base := QWord(PtrUInt(@Tss[0]));
  Gdt[0] := 0;
  Gdt[1] := QWord($00AF9A000000FFFF);
  Gdt[2] := QWord($00CF92000000FFFF);
  Gdt[3] := QWord(High(Tss)) or ((Base and $FFFFFF) shl 16) or
    (QWord($89) shl 40) or (((Base shr 24) and $FF) shl 56);
  Gdt[4] := Base shr 32;
  P.Limit := SizeOf(Gdt) - 1;
  P.Base := QWord(PtrUInt(@Gdt[0]));
  LoadGdtAndTss(P);
end;

function SetupVmcs: Boolean;
var
  Pin, Proc, Proc2, ExitCtl, EntryCtl: LongWord;
  Base: LongWord;
  Gdtr, Idtr: TDescriptorPtr;
  I: LongInt;
  TssBase: QWord;
begin
  { Нові («TRUE») MSR керування, якщо процесор їх має. }
  if (ReadMsr(MsrVmxBasic) and (QWord(1) shl 55)) <> 0 then
    Base := MsrVmxTruePin
  else
    Base := MsrVmxPin;
  HaveMtf := (LongWord(ReadMsr(Base + 1) shr 32) and MonitorTrap) <> 0;
  if not (Controls(Base, 1 shl 6, Pin) and   { сторож: таймер витіснення }
          { вихід на HLT і на кожен порт; без карти MSR кожен RDMSR/WRMSR теж виходить;
            старший біт вмикає вторинні керування (EPT) }
          Controls(Base + 1, (1 shl 7) or (1 shl 24) or LongWord($80000000), Proc) and
          Controls(MsrVmxProc2, 1 shl 1, Proc2) and
          Controls(Base + 2, 1 shl 9, ExitCtl) and     { господар 64-бітний }
          Controls(Base + 3, 1 shl 9, EntryCtl)) then  { гість 64-бітний }
    SetupVmcs := False; Exit;

  ReadGdtr(Gdtr);
  ReadIdtr(Idtr);
  TssBase := QWord(PtrUInt(@Tss[0]));
  WritesFailed := 0;

  VmWrite($4000, Pin);
  { Близько секунди на один вхід: гість, що зависне, повернеться виходом. }
  VmWrite($482E, 100000000);
  ProcControls := Proc;
  VmWrite($4002, Proc);
  VmWrite($401E, Proc2);
  VmWrite($201A, WsmEptPointer(Ept));
  VmWrite($400C, ExitCtl);
  VmWrite($4012, EntryCtl);
  VmWrite($4004, 0);                        { exception bitmap }
  VmWrite($4006, 0);
  VmWrite($4008, 0);
  VmWrite($400A, 0);                        { CR3-target count }
  VmWrite($400E, 0);
  VmWrite($4010, 0);
  VmWrite($4014, 0);
  VmWrite($4016, 0);                        { нічого не впорскуємо }
  VmWrite($6000, 0);                        { маски CR0/CR4 }
  VmWrite($6002, 0);
  VmWrite($6004, ReadCr0);
  VmWrite($6006, ReadCr4);

  { Господар: чинний стан ядра. }
  VmWrite($6C00, ReadCr0);
  VmWrite($6C02, ReadCr3);
  VmWrite($6C04, ReadCr4);
  VmWrite($0C00, SelData);
  VmWrite($0C02, SelCode);
  VmWrite($0C04, SelData);
  VmWrite($0C06, SelData);
  VmWrite($0C08, SelData);
  VmWrite($0C0A, SelData);
  VmWrite($0C0C, SelTss);
  VmWrite($6C06, ReadMsr(MsrFsBase));
  VmWrite($6C08, ReadMsr(MsrGsBase));
  VmWrite($6C0A, TssBase);
  VmWrite($6C0C, Gdtr.Base);
  VmWrite($6C0E, Idtr.Base);
  VmWrite($4C00, 0);                        { SYSENTER }
  VmWrite($6C10, 0);
  VmWrite($6C12, 0);

  { Гість: сегменти ES, CS, SS, DS, FS, GS. }
  for I := 0 to 5 do
  begin
    if I = 1 then
    begin
      VmWrite($0800 + 2 * I, SelCode);
      VmWrite($4814 + 2 * I, $A09B);
    end
    else
    begin
      VmWrite($0800 + 2 * I, SelData);
      VmWrite($4814 + 2 * I, $C093);
    end;
    VmWrite($4800 + 2 * I, LongWord($FFFFFFFF));
    VmWrite($6806 + 2 * I, 0);
  end;
  VmWrite($680E, ReadMsr(MsrFsBase));
  VmWrite($6810, ReadMsr(MsrGsBase));
  VmWrite($080C, 0);                        { LDTR непридатний }
  VmWrite($480C, 0);
  VmWrite($4820, $10000);
  VmWrite($6812, 0);
  VmWrite($080E, SelTss);
  VmWrite($480E, High(Tss));
  VmWrite($4822, $8B);                      { TSS, busy }
  VmWrite($6814, TssBase);
  VmWrite($4810, Gdtr.Limit);
  VmWrite($6816, Gdtr.Base);
  VmWrite($4812, Idtr.Limit);
  VmWrite($6818, Idtr.Base);
  VmWrite($6800, ReadCr0);
  VmWrite($6802, ReadCr3);
  VmWrite($6804, ReadCr4);
  VmWrite($681A, $400);                     { DR7 }
  VmWrite($681C, (QWord(PtrUInt(@GuestStack[0])) + SizeOf(GuestStack)) and not QWord(15));
  VmWrite($681E, QWord(PtrUInt(@GuestCode)));
  VmWrite($6820, 2);                        { RFLAGS: переривання вимкнені }
  VmWrite($6822, 0);
  VmWrite($6824, 0);
  VmWrite($6826, 0);
  VmWrite($4824, 0);                        { interruptibility }
  VmWrite($4826, 0);                        { activity: active }
  VmWrite($482A, 0);
  VmWrite($2802, 0);                        { DEBUGCTL }
  VmWrite($2800, QWord($FFFFFFFFFFFFFFFF)); { VMCS link }

  SetupVmcs := WritesFailed = 0;
end;

{ Журнал друкується після гостя: спостереження не чекає на послідовний порт. }
procedure PrintJournal;
var
  E: TWsmVmExit;
  Seq, I: LongWord;
  Io: TWsmIoAccess;
begin
  I := 0;
  while WsmJournalGet(Journal, I, E, Seq) do
  begin
    Say('WSM-VMX LOG n=');
    SayDec(Seq);
    Say(' reason=');
    Say(WsmExitName(E.Reason));
    Say(' rip=0x');
    SayHex64(E.Rip, 16);
    case E.Reason and $FFFF of
      WsmExitCpuid:
        begin
          Say(' leaf=0x');
          SayHex(LongWord(E.Rax), 8);
        end;
      WsmExitRdmsr, WsmExitWrmsr:
        begin
          Say(' msr=0x');
          SayHex(LongWord(E.Rcx), 8);
        end;
      WsmExitIo:
        begin
          Io := WsmIoDecode(E.Qualification);
          if Io.IsIn then
            Say(' in')
          else
            Say(' out');
          Say(' port=0x');
          SayHex(Io.Port, 4);
          Say(' size=');
          SayDec(Io.Size);
        end;
      WsmExitEptViolation:
        begin
          if (E.Qualification and WsmEptWrite) <> 0 then
            Say(' write')
          else if (E.Qualification and WsmEptExecute) <> 0 then
            Say(' exec')
          else
            Say(' read');
          Say(' gpa=0x');
          SayHex64(E.GuestPhys, 16);
          if E.Width = 0 then
            Say(' value=?')
          else
          begin
            Say(' size=');
            SayDec(E.Width);
            Say(' value=0x');
            SayHex64(E.Value, 2 * E.Width);
          end;
        end;
    end;
    Say(#10);
    Inc(I);
  end;
end;

procedure FlushEpt;
var
  Descriptor: array[0..1] of QWord;
begin
  Descriptor[0] := WsmEptPointer(Ept);
  Descriptor[1] := 0;
  InvEptSingle(Descriptor);
end;

{ Пропускає одну команду з відкритими правами: для команд, яких ми не
  виконуємо самі. Monitor Trap Flag прапорців гостя не чіпає; де його нема,
  лишається пастка TF. }
procedure Trace(On_: Boolean);
begin
  if HaveMtf then
  begin
    if On_ then
      VmWrite($4002, ProcControls or MonitorTrap)
    else
      VmWrite($4002, ProcControls);
  end
  else if On_ then
  begin
    VmWrite($6820, VmRead($6820) or FlagTrace);
    VmWrite($4004, 1 shl DebugException);
  end
  else
  begin
    VmWrite($6820, VmRead($6820) and not QWord(FlagTrace));
    VmWrite($4004, 0);
  end;
end;

function GuestRegister(Index: LongInt): QWord;
begin
  if Index = 4 then
    GuestRegister := VmRead($681C)               { rsp гостя лежить у VMCS }
  else
    GuestRegister := GuestRegs[Index and 15];
end;

{ Байти команди гостя за його власними таблицями; EPT тотожний, тож фізична
  адреса гостя є й нашою. }
procedure DecodeGuest(var M: TWsmMmio);
var
  Code: array[0..WsmInsnMax - 1] of Byte;
  I: LongInt;
  Rip, Phys: QWord;
begin
  Rip := VmRead($681E);
  I := 0;
  while I < WsmInsnMax do
  begin
    Phys := Walk(VmRead($6802), Rip + I);
    if Phys = 0 then
      Break;
    Code[I] := PByte(PtrUInt(PhysOffset + Phys))^;
    Inc(I);
  end;
  M := WsmMmioDecode(@Code[0], I);
end;

{ Відкладений доступ у журнал. Значення читання беремо з регістра гостя після
  команди: регістр пристрою вдруге читати не можна, це змінило б його стан. }
procedure FlushPending;
begin
  if not Pending then
    Exit;
  Pending := False;
  if PendingInsn.Ok and not PendingInsn.IsWrite then
  begin
    PendingExit.Width := PendingInsn.Width;
    PendingExit.Value := WsmMmioValue(PendingInsn, GuestRegister(PendingInsn.Reg));
  end;
  WsmJournalAdd(Journal, PendingExit);
end;

procedure SetGuestRegister(Index: LongInt; Value: QWord);
begin
  if Index = 4 then
    VmWrite($681C, Value)
  else
    GuestRegs[Index and 15] := Value;
end;

{ Звичайний mov виконуємо самі: той самий доступ тієї ж ширини, рівно один раз,
  і одразу маємо значення. Прав не відкриваємо, тож жоден сусідній доступ не
  проскочить повз журнал. }
procedure Emulate(var X: TWsmVmExit; const M: TWsmMmio);
var
  Place: PtrUInt;
  V: QWord;
begin
  Place := PtrUInt(PhysOffset + X.GuestPhys);
  if M.IsWrite then
  begin
    if M.Reg < 0 then
      V := WsmMmioValue(M, 0)
    else
      V := WsmMmioValue(M, GuestRegister(M.Reg));
    case M.Width of
      1: PByte(Place)^ := V;
      2: PWord(Place)^ := V;
      4: PLongWord(Place)^ := V;
    else
      PQWord(Place)^ := V;
    end;
  end
  else
  begin
    case M.Width of
      1: V := PByte(Place)^;
      2: V := PWord(Place)^;
      4: V := PLongWord(Place)^;
    else
      V := PQWord(Place)^;
    end;
    SetGuestRegister(M.Reg, WsmMmioMerge(M, GuestRegister(M.Reg), V));
  end;
  X.Width := M.Width;
  X.Value := V;
  VmWrite($681E, VmRead($681E) + M.Length);
  VmWrite($4824, VmRead($4824) and not QWord(3));   { тінь STI чи MOV SS скінчилась }
end;

{ Доступ до сторожової сторінки: mov виконуємо самі, решту пускаємо кроком. }
procedure Watch(const E: TWsmVmExit);
var
  IsWrite: Boolean;
begin
  FlushPending;                          { друга сторінка тієї самої команди }
  DecodeGuest(PendingInsn);
  IsWrite := (E.Qualification and WsmEptWrite) <> 0;
  if PendingInsn.Ok and (PendingInsn.IsWrite = IsWrite) and
     ((E.GuestPhys and $FFF) + PendingInsn.Width <= PageBytes) then
  begin
    PendingExit := E;
    Emulate(PendingExit, PendingInsn);
    WsmJournalAdd(Journal, PendingExit);
    Exit;
  end;
  Pending := True;
  PendingExit := E;
  if PendingInsn.IsWrite <> IsWrite then
    PendingInsn.Ok := False;             { читання й запис разом: не вгадуємо }
  if PendingInsn.Ok and IsWrite then
  begin
    PendingExit.Width := PendingInsn.Width;
    if PendingInsn.Reg < 0 then
      PendingExit.Value := WsmMmioValue(PendingInsn, 0)
    else
      PendingExit.Value := WsmMmioValue(PendingInsn, GuestRegister(PendingInsn.Reg));
  end;
  WsmEptAllow(Ept, E.GuestPhys, True);
  FlushEpt;
  Trace(True);
end;

{ Чи всі регістри несуть позначки, які поклав гість. }
function PatternsIntact: Boolean;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    if (I <> 4) and (GuestRegs[I] <> PatternBase + LongWord(I)) then
      begin PatternsIntact := False; Exit; end;
  PatternsIntact := True;
end;

{ Обробляє один вихід. False: гостя далі не пускаємо. }
function HandleExit(const E: TWsmVmExit): Boolean;
var
  Regs: TWsmCpuidRegs;
  Io: TWsmIoAccess;
  Value: QWord;
begin
  HandleExit := False;
  case E.Reason and $FFFF of
    WsmExitPreemption:
      begin
        Fail('timeout');
        Exit;
      end;
    WsmExitEptViolation:
      begin
        if not WsmEptWatched(Ept, E.GuestPhys) then
        begin
          Fail('ept');
          Exit;
        end;
        { команда ще не виконана, тож RIP не зсуваємо }
        Watch(E);
        HandleExit := True; Exit;
      end;
    WsmExitCpuid:
      begin
        if LongWord(GuestRegs[0]) = HvLeaf then
        begin
          GuestRegs[0] := HvLeaf;
          GuestRegs[3] := HvSignature;
        end
        else if LongWord(GuestRegs[0]) <> HvSignature then
        begin
          WsmCpuid(LongWord(GuestRegs[0]), LongWord(GuestRegs[1]), Regs);
          GuestRegs[0] := Regs.Eax;
          GuestRegs[3] := Regs.Ebx;
          GuestRegs[1] := Regs.Ecx;
          GuestRegs[2] := Regs.Edx;
        end;
      end;
    WsmExitRdmsr:
      begin
        { Лише те, що точно існує: чужий MSR спричинив би #GP уже в ядрі. }
        if LongWord(GuestRegs[1]) <> MsrEfer then
        begin
          Fail('msr');
          Exit;
        end;
        Value := ReadMsr(MsrEfer);
        GuestRegs[0] := LongWord(Value);
        GuestRegs[2] := Value shr 32;
      end;
    WsmExitIo:
      begin
        Io := WsmIoDecode(E.Qualification);
        if Io.IsString or (Io.Port <> $80) then
        begin
          Fail('port');
          Exit;
        end;
        if Io.IsIn then
          GuestRegs[0] := PortIn(Io.Port, Io.Size, GuestRegs[0])
        else
          PortOut(Io.Port, Io.Size, LongWord(GuestRegs[0]));
      end;
  else
    Fail('unexpected-exit');
    Exit;
  end;
  VmWrite($681E, VmRead($681E) + VmRead($440C));   { далі, за виконаною інструкцією }
  HandleExit := True;
end;

{ Чи всі три доступи до пристрою в журналі, з адресами, шириною й значеннями. }
function DeviceLogged: Boolean;
var
  X: TWsmVmExit;
  I, Seq, Found: LongWord;
begin
  I := 0;
  Found := 0;
  while WsmJournalGet(Journal, I, X, Seq) do
  begin
    Inc(I);
    if ((X.Reason and $FFFF) <> WsmExitEptViolation) or (X.Width <> 4) or
       ((X.GuestPhys and not QWord($FFF)) <> EduPhys) then
      Continue;
    case Found of
      0: if (X.GuestPhys <> EduPhys) or ((X.Value and $FF) <> $ED) then begin DeviceLogged := False; Exit; end;
      1: if (X.GuestPhys <> EduPhys + 4) or (X.Value <> EduWrite) then begin DeviceLogged := False; Exit; end;
      2: if (X.GuestPhys <> EduPhys + 4) or (X.Value <> LongWord(not EduWrite)) then begin DeviceLogged := False; Exit; end;
    end;
    Inc(Found);
  end;
  DeviceLogged := Found = 3;
end;

procedure RunLoop;
var
  E: TWsmVmExit;
  I, Steps, PatternExits: LongInt;
  Watched: PLongWord;
begin
  for I := 0 to 15 do
    GuestRegs[I] := 0;
  WsmJournalReset(Journal);
  Resuming := 0;
  Pending := False;
  EduSeen := 0;
  Steps := 0;
  PatternExits := 0;
  Watched := PLongWord(PtrUInt(WatchedAddress));
  { Межа боронить від гостя, що крутиться на виходах. }
  while Steps < 1000 do
  begin
    Inc(Steps);
    if RunGuest <> 0 then
    begin
      Say('WSM-VMX FAIL step=entry err=');
      SayDec(VmRead($4400));
      Say(#10);
      Break;
    end;
    Resuming := 1;
    E.Reason := VmRead($4402);
    E.Rip := VmRead($681E);
    E.Qualification := VmRead($6400);
    E.GuestPhys := 0;
    E.Width := 0;
    E.Value := 0;
    if (E.Reason and $FFFF) = WsmExitEptViolation then
      E.GuestPhys := VmRead($2400);
    E.Rax := GuestRegs[0];
    E.Rcx := GuestRegs[1];
    E.Rdx := GuestRegs[2];
    { Вихід після кроку це наша власна кухня, а не дія гостя: у журнал не йде. }
    if ((E.Reason and $FFFF) = WsmExitMonitorTrap) or
       (((E.Reason and $FFFF) = WsmExitException) and ((VmRead($4404) and $FF) = DebugException)) then
    begin
      FlushPending;
      WsmEptProtectAll(Ept);
      FlushEpt;
      Trace(False);
      Continue;
    end;
    { доступ до сторожової ляже в журнал після кроку, разом зі значенням }
    if (E.Reason and $FFFF) <> WsmExitEptViolation then
      WsmJournalAdd(Journal, E);
    { Старший біт: стан гостя відхилено ще на вході. }
    if (E.Reason and $80000000) <> 0 then
    begin
      Fail('guest-state');
      Break;
    end;
    if ((E.Reason and $FFFF) = WsmExitIo) and (LongWord(GuestRegs[3]) = PatternBase + 3) then
    begin
      if not PatternsIntact then
      begin
        Fail('registers');
        Break;
      end;
      Inc(PatternExits);
    end;
    if (E.Reason and $FFFF) = WsmExitHlt then
    begin
      PrintJournal;
      { Два виходи з позначками: другий доводить, що їх і відновили, і зберегли. }
      if PatternExits = 2 then
        Say('WSM-VMX REGS=ok'#10)
      else
        Fail('registers');
      { Обидва записи дійшли, а право запису знову забране. }
      if (Watched[0] = WatchFirst) and (Watched[1] = WatchSecond) and (Watched[2] = 1) and
         ((WsmEptEntry(Ept, VirtToPhys(WatchedAddress)) and WsmEptWrite) = 0) then
        Say('WSM-VMX WATCH=ok'#10)
      else
        Fail('watch');
      if HighPointer = 0 then
        Say('WSM-VMX HIGH=none'#10)
      else if HighSeen = HighMark then
        Say('WSM-VMX HIGH=ok'#10)
      else
      begin
        Fail('high');
        Exit;
      end;
      if EduPointer <> 0 then
      begin
        if (LongWord(EduSeen) = LongWord(not EduWrite)) and DeviceLogged then
          Say('WSM-VMX DEVICE=ok reads=2 writes=1'#10)
        else
        begin
          Fail('device');
          Exit;
        end;
      end;
      Steps := 11;
      if EduPointer <> 0 then
        Steps := 14;
      if (Journal.Total = LongWord(Steps)) and (LongWord(Journal.Items[1].Rax) = HvSignature) then
        begin
          GuestOk := True;
          Say('WSM-VMX GUEST=ok exits=');
          SayDec(Steps);
          Say(#10);
        end
      else
        Fail('journal');
      Exit;
    end;
    if not HandleExit(E) then
      Break;
  end;
  PrintJournal;
end;

{ Перша вільна сторінка пам'яті над 4 ГіБ: фізична адреса або 0. }
function FreeHighPage: QWord;
var
  I, Start, Stop: QWord;
  R: PByte;
begin
  FreeHighPage := 0;
  I := 0;
  while I < MapCount do
  begin
    R := MapRegions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES;
    Inc(I);
    if PLongWord(R + 16)^ <> 0 then
      Continue;
    Start := PQWord(R)^;
    Stop := PQWord(R + 8)^;
    if Start < FourGiB then
      Start := FourGiB;
    if Start + PageBytes <= Stop then
      begin FreeHighPage := Start; Exit; end;
  end;
end;

{ Таблиці EPT і сторожова сторінка: фізичні адреси з чинних таблиць ядра. }
function SetupEpt: Boolean;
var
  Base: PByte;
  I: LongInt;
  Cap: QWord;
begin
  { чотири рівні, WB, сторінки 2 МіБ і 1 ГіБ, INVEPT одного контексту }
  Cap := ReadMsr(MsrVmxEptCap);
  if (Cap and ((1 shl 6) or (1 shl 14) or (1 shl 16) or (1 shl 17) or (1 shl 20) or (1 shl 25))) <>
     ((1 shl 6) or (1 shl 14) or (1 shl 16) or (1 shl 17) or (1 shl 20) or (1 shl 25)) then
    begin SetupEpt := False; Exit; end;
  Base := PByte((PtrUInt(@EptRaw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1));
  for I := 0 to WsmEptPages - 1 do
  begin
    Ept.Table[I] := PWsmEptTable(Base + I * PageBytes);
    Ept.Phys[I] := VirtToPhys(QWord(PtrUInt(Ept.Table[I])));
    if Ept.Phys[I] = 0 then
      begin SetupEpt := False; Exit; end;
  end;
  if not WsmEptBuild(Ept, MapRegions, MapCount) then
    begin SetupEpt := False; Exit; end;
  WatchedAddress := QWord((PtrUInt(@WatchRaw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1));
  PQWord(PtrUInt(WatchedAddress))^ := 0;
  PLongWord(PtrUInt(WatchedAddress) + 8)^ := 0;
  if not WsmEptWatch(Ept, VirtToPhys(WatchedAddress), False) then
    begin SetupEpt := False; Exit; end;
  SetupEpt := (EduPhys = 0) or WsmEptWatch(Ept, EduPhys, True);
end;

procedure RunFirstGuest;
var
  Feature, OldCr0, OldCr4, Flags: QWord;
  Revision: LongWord;
  VmxonPage, VmcsPage: PByte;
  VmxonPhys, VmcsPhys: QWord;
begin
  Feature := ReadMsr(MsrFeatureControl);
  if (Feature and 1) = 0 then
    WriteMsr(MsrFeatureControl, Feature or 5)     { lock і VMXON поза SMX }
  else if (Feature and 4) = 0 then
  begin
    Fail('disabled-by-firmware');
    Exit;
  end;

  VmxonPage := Page(0);
  VmcsPage := Page(1);
  VmxonPhys := VirtToPhys(QWord(PtrUInt(VmxonPage)));
  VmcsPhys := VirtToPhys(QWord(PtrUInt(VmcsPage)));
  if (VmxonPhys = 0) or (VmcsPhys = 0) then
  begin
    Fail('address');
    Exit;
  end;
  Revision := LongWord(ReadMsr(MsrVmxBasic)) and $7FFFFFFF;
  PLongWord(VmxonPage)^ := Revision;
  PLongWord(VmcsPage)^ := Revision;

  HighSeen := 0;
  HighPointer := FreeHighPage;
  if HighPointer <> 0 then
  begin
    Inc(HighPointer, PhysOffset);
    HighSaved := PQWord(PtrUInt(HighPointer))^;
    PQWord(PtrUInt(HighPointer))^ := HighMark;
  end;

  EduPointer := 0;
  if EduPhys <> 0 then
    EduPointer := PhysOffset + EduPhys;

  Flags := ReadFlags;                     { далі з вимкненими перериваннями }
  OldCr0 := ReadCr0;
  OldCr4 := ReadCr4;
  WriteCr0((OldCr0 or ReadMsr(MsrVmxCr0Fixed0)) and ReadMsr(MsrVmxCr0Fixed1));
  WriteCr4((OldCr4 or (QWord(1) shl 13) or ReadMsr(MsrVmxCr4Fixed0)) and
    ReadMsr(MsrVmxCr4Fixed1));
  InstallTss;

  if not VmxOn(VmxonPhys) then
    Fail('vmxon')
  else
  begin
    Say('WSM-VMX VMXON=ok'#10);
    if not (VmClear(VmcsPhys) and VmPtrLoad(VmcsPhys)) then
      Fail('vmcs')
    else if not SetupEpt then
      Fail('ept-setup')
    else if not SetupVmcs then
      Fail('vmwrite')
    else
      RunLoop;
    VmClear(VmcsPhys);
    VmxOff;
  end;

  WriteCr4(OldCr4);
  WriteCr0(OldCr0);
  WriteFlags(Flags);
  if HighPointer <> 0 then
    PQWord(PtrUInt(HighPointer))^ := HighSaved;
end;

{ Вікно регістрів пристрою "edu" на шині 0; 0, коли його нема. }
function FindEdu: QWord;
var
  D: LongWord;
begin
  for D := 0 to 31 do
    if WsmPciPortRead32(0, D, 0, 0) = EduId then
      begin FindEdu := WsmPciPortRead32(0, D, 0, $10) and LongWord($FFFFFFF0); Exit; end;
  FindEdu := 0;
end;

{ VT-d після гостя: пристроям закриваємо сторінки, де лежать VMXON, VMCS і EPT. }
procedure RunVtd(BootInfo: Pointer);
var
  Ranges: array[0..1] of TWsmVtdRange;
begin
  Ranges[0].Base := PtrUInt(@Raw[0]);
  Ranges[0].Size := SizeOf(Raw);
  Ranges[1].Base := PtrUInt(@EptRaw[0]);
  Ranges[1].Size := SizeOf(EptRaw);
  WsmKernelVtdRun(BootInfo, PhysOffset, WsmEptRamEnd(MapRegions, MapCount), @VirtToPhys, Ranges);
end;

procedure WsmKernelVmxProbe(BootInfo: Pointer);
var
  L1: TWsmCpuidRegs;
  Diag: QWord;
begin
  WsmCpuid(1, 0, L1);
  if (L1.Ecx and (1 shl 5)) = 0 then
  begin
    Say('WSM-VMX support=none'#10);
    Exit;
  end;
  if (L1.Ecx and (LongWord(1) shl 31)) = 0 then
  begin
    Say('WSM-VMX support=yes reason=physical'#10);
    { на залізі лише після окремого натиску V у пробному завантажувачі }
    if PByte(BootInfo)[$81] <> $56 then
      Exit;
    Say('WSM-VMX trial=key'#10);
  end
  else
  begin
    Say('WSM-VMX support=yes reason=hypervisor'#10);
    EduPhys := FindEdu;                  { пробний пристрій є лише в QEMU }
  end;
  Attempted := True;
  if not WsmMemMapRegionsFromBootInfo(PByte(BootInfo), MapRegions, MapCount) then
  begin
    Fail('memmap');
    Exit;
  end;
  if WsmBootInfoReadPhysicalMemoryOffset(BootInfo, PhysOffset, Diag) <> WSM_BOOTINFO_STATUS_OK then
  begin
    Fail('bootinfo');
    Exit;
  end;
  RunFirstGuest;
  RunVtd(BootInfo);
end;

function WsmVmxLine(var Line: AnsiString): Boolean;
var
  Step: AnsiString;
begin
  Line := '';
  WsmVmxLine := Attempted;
  if not WsmVmxLine then
    Exit;
  if GuestOk then
    Line := 'VMX: гість ok, повернення ok'
  else
  begin
    Step := '?';
    if FailStep <> nil then
      Step := AnsiString(FailStep);
    Line := 'VMX: відмова, крок ' + Step;
  end;
  if WsmVtdState <> '' then
    Line := Line + '; ' + WsmVtdState;
end;

end.
