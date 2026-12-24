{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Гіпервізор «Вишні», етап 1: увійти у VMX root і запустити порожнього гостя.

  Гість живе в тому самому адресному просторі, що й ядро (EPT ще нема). Він
  двічі виконує CPUID і зупиняється на HLT; кожна з цих дій є виходом у ядро.
  Другий CPUID повертає те, що ядро віддало на перший: так доведено, що регістри
  проходять в обидва боки й що VMRESUME працює.

  Дійсно виконується лише під гіпервізором (QEMU з вкладеною віртуалізацією). На
  фізичній машині ядро тільки повідомляє, чи є VT-x: вхід у VMX там ще не
  перевірений, а зависання забрало б у власника всю систему.

  Маркери в serial:
    WSM-VMX support=none|yes reason=physical|hypervisor
    WSM-VMX FAIL step=... [err=N]
    WSM-VMX EXIT reason=N
    WSM-VMX GUEST=ok exits=3 }
unit wsm.vmx;
{$mode objfpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

procedure WsmKernelVmxProbe(BootInfo: Pointer);

implementation

uses
  wsm.cpu,
  wsm.bootinfo,
  wsm.serial;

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
  MsrFsBase = LongWord($C0000100);
  MsrGsBase = LongWord($C0000101);

  SelCode = $08;              { ті самі селектори, що в GDT завантажувача }
  SelData = $10;
  SelTss = $18;

  ExitCpuid = 10;
  ExitHlt = 12;

  HvLeaf = $40000000;
  HvSignature = $68737956;    { 'Vysh' }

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

  GuestRax, GuestRbx, GuestRcx, GuestRdx: QWord;
  PhysOffset: QWord;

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

procedure ReadGdtr(out P: TDescriptorPtr); assembler; nostackframe;
asm
  sgdt [rdi]
end;

procedure ReadIdtr(out P: TDescriptorPtr); assembler; nostackframe;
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

{ Вхід у гостя. 0: гість вийшов у ядро; 1: VMLAUNCH/VMRESUME не відбувся. }
function RunGuest(Resume: QWord): QWord; assembler; nostackframe;
asm
  push rbx
  push rbp
  push r12
  push r13
  push r14
  push r15
  mov r12, rdi
  mov rax, $6C14            // HOST_RSP
  db $0F, $79, $C4          // vmwrite rax, rsp
  mov rax, $6C16            // HOST_RIP
  lea rdx, [rip + @exited]
  db $0F, $79, $C2          // vmwrite rax, rdx
  mov rbx, qword ptr [rip + GuestRbx]
  mov rcx, qword ptr [rip + GuestRcx]
  mov rdx, qword ptr [rip + GuestRdx]
  mov rax, qword ptr [rip + GuestRax]
  test r12, r12             // mov прапорців не чіпає, тож test перед входом
  jnz @resume
  vmlaunch
  jmp @failed
@resume:
  vmresume
@failed:
  mov rax, 1
  jmp @out
@exited:
  mov qword ptr [rip + GuestRax], rax
  mov qword ptr [rip + GuestRbx], rbx
  mov qword ptr [rip + GuestRcx], rcx
  mov qword ptr [rip + GuestRdx], rdx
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
  hlt
@stay:
  jmp @stay
end;

{ Обхід чинних таблиць сторінок: VMXON і VMCS задаються фізичними адресами. }
function VirtToPhys(Virt: QWord): QWord;
var
  Entry: QWord;
  Level: LongInt;
  Shift: LongInt;
begin
  Entry := ReadCr3;
  for Level := 4 downto 1 do
  begin
    Shift := 12 + 9 * (Level - 1);
    Entry := PQWord(PtrUInt(PhysOffset + (Entry and QWord($000FFFFFFFFFF000)) +
      ((Virt shr Shift) and 511) * 8))^;
    if (Entry and 1) = 0 then
      Exit(0);
    if (Level > 1) and (Level < 4) and ((Entry and $80) <> 0) then
      Exit((Entry and QWord($000FFFFFFFFFF000) and not ((QWord(1) shl Shift) - 1)) or
        (Virt and ((QWord(1) shl Shift) - 1)));
  end;
  Result := (Entry and QWord($000FFFFFFFFFF000)) or (Virt and $FFF);
end;

function Page(Index: LongInt): PByte;
var
  I: LongInt;
begin
  Result := PByte((PtrUInt(@Raw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1));
  Inc(Result, Index * PageBytes);
  for I := 0 to PageBytes - 1 do
    Result[I] := 0;
end;

procedure Fail(Step: PAnsiChar);
begin
  Say('WSM-VMX FAIL step=');
  Say(Step);
  Say(#10);
end;

{ Обов'язкові біти беруться з MSR: молодша половина мусить бути 1, старша
  каже, що дозволено. }
function Controls(Msr: LongWord; Wanted: LongWord; out Value: LongWord): Boolean;
var
  Cap: QWord;
begin
  Cap := ReadMsr(Msr);
  Value := (Wanted or LongWord(Cap)) and LongWord(Cap shr 32);
  Result := (Value and Wanted) = Wanted;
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
  Pin, Proc, ExitCtl, EntryCtl: LongWord;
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
  if not (Controls(Base, 0, Pin) and
          Controls(Base + 1, 1 shl 7, Proc) and        { вихід на HLT }
          Controls(Base + 2, 1 shl 9, ExitCtl) and     { господар 64-бітний }
          Controls(Base + 3, 1 shl 9, EntryCtl)) then  { гість 64-бітний }
    Exit(False);

  ReadGdtr(Gdtr);
  ReadIdtr(Idtr);
  TssBase := QWord(PtrUInt(@Tss[0]));
  WritesFailed := 0;

  VmWrite($4000, Pin);
  VmWrite($4002, Proc);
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

  Result := WritesFailed = 0;
end;

procedure RunLoop;
var
  Exits: LongInt;
  Reason, Resume: QWord;
begin
  GuestRax := 0;
  GuestRbx := 0;
  GuestRcx := 0;
  GuestRdx := 0;
  Exits := 0;
  Resume := 0;
  while True do
  begin
    if RunGuest(Resume) <> 0 then
    begin
      Say('WSM-VMX FAIL step=entry err=');
      SayDec(VmRead($4400));
      Say(#10);
      Exit;
    end;
    Resume := 1;
    Reason := VmRead($4402);
    Say('WSM-VMX EXIT reason=');
    SayDec(Reason and $FFFF);
    Say(#10);
    { Старший біт: стан гостя відхилено ще на вході. }
    if (Reason and $80000000) <> 0 then
    begin
      Fail('guest-state');
      Exit;
    end;
    Inc(Exits);
    case Reason and $FFFF of
      ExitCpuid:
        begin
          if (Exits = 1) and (LongWord(GuestRax) = HvLeaf) then
          begin
            GuestRax := HvLeaf;
            GuestRbx := HvSignature;
          end
          else if (Exits <> 2) or (LongWord(GuestRax) <> HvSignature) then
          begin
            Fail('cpuid-registers');
            Exit;
          end;
          VmWrite($681E, VmRead($681E) + VmRead($440C));
        end;
      ExitHlt:
        begin
          if Exits = 3 then
            Say('WSM-VMX GUEST=ok exits=3'#10)
          else
            Fail('early-hlt');
          Exit;
        end;
    else
      Fail('unexpected-exit');
      Exit;
    end;
  end;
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
    Exit;
  end;
  Say('WSM-VMX support=yes reason=hypervisor'#10);
  if WsmBootInfoReadPhysicalMemoryOffset(BootInfo, PhysOffset, Diag) <> WSM_BOOTINFO_STATUS_OK then
  begin
    Fail('bootinfo');
    Exit;
  end;
  RunFirstGuest;
end;

end.
