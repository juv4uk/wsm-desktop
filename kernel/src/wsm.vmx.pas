{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Гіпервізор «Вишні», етап 1: увійти у VMX root і запустити порожнього гостя.

  Гість живе в тому самому адресному просторі, що й ядро (EPT ще нема). Він
  виконує CPUID, RDMSR, OUT, IN і HLT; кожна з цих дій є виходом у ядро й
  записом у журналі (wsm.vmx_journal). Ядро спостерігає й пропускає дію як є:
  читає той самий MSR, той самий порт. Винятком є власний лист CPUID, яким гість
  і гіпервізор переконуються, що регістри проходять в обидва боки.

  Дійсно виконується лише під гіпервізором (QEMU з вкладеною віртуалізацією). На
  фізичній машині ядро тільки повідомляє, чи є VT-x: вхід у VMX там ще не
  перевірений, а зависання забрало б у власника всю систему.

  Маркери в serial:
    WSM-VMX support=none|yes reason=physical|hypervisor
    WSM-VMX FAIL step=... [err=N]
    WSM-VMX LOG n=N reason=назва rip=0x.. [подробиці]
    WSM-VMX GUEST=ok exits=6 }
unit wsm.vmx;
{$mode objfpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

procedure WsmKernelVmxProbe(BootInfo: Pointer);

implementation

uses
  wsm.cpu,
  wsm.bootinfo,
  wsm.serial,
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
  MsrFsBase = LongWord($C0000100);
  MsrGsBase = LongWord($C0000101);

  SelCode = $08;              { ті самі селектори, що в GDT завантажувача }
  SelData = $10;
  SelTss = $18;

  MsrEfer = LongWord($C0000080);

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
  mov ecx, $C0000080
  rdmsr
  out $80, al
  in al, $80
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
        Result := (Old and not QWord($FF)) or V;
      end;
    2:
      begin
        asm
          mov dx, Port
          in ax, dx
          movzx eax, ax
          mov V, eax
        end;
        Result := (Old and not QWord($FFFF)) or V;
      end;
  else
    asm
      mov dx, Port
      in eax, dx
      mov V, eax
    end;
    Result := V;                { 32-бітний запис обнуляє старшу половину }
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
          { вихід на HLT і на кожен порт; без карти MSR кожен RDMSR/WRMSR теж виходить }
          Controls(Base + 1, (1 shl 7) or (1 shl 24), Proc) and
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
    end;
    Say(#10);
    Inc(I);
  end;
end;

{ Обробляє один вихід. False: гостя далі не пускаємо. }
function HandleExit(const E: TWsmVmExit): Boolean;
var
  Regs: TWsmCpuidRegs;
  Io: TWsmIoAccess;
  Value: QWord;
begin
  Result := False;
  case E.Reason and $FFFF of
    WsmExitCpuid:
      begin
        if LongWord(GuestRax) = HvLeaf then
        begin
          GuestRax := HvLeaf;
          GuestRbx := HvSignature;
        end
        else if LongWord(GuestRax) <> HvSignature then
        begin
          WsmCpuid(LongWord(GuestRax), LongWord(GuestRcx), Regs);
          GuestRax := Regs.Eax;
          GuestRbx := Regs.Ebx;
          GuestRcx := Regs.Ecx;
          GuestRdx := Regs.Edx;
        end;
      end;
    WsmExitRdmsr:
      begin
        { Лише те, що точно існує: чужий MSR спричинив би #GP уже в ядрі. }
        if LongWord(GuestRcx) <> MsrEfer then
        begin
          Fail('msr');
          Exit;
        end;
        Value := ReadMsr(MsrEfer);
        GuestRax := LongWord(Value);
        GuestRdx := Value shr 32;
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
          GuestRax := PortIn(Io.Port, Io.Size, GuestRax)
        else
          PortOut(Io.Port, Io.Size, LongWord(GuestRax));
      end;
  else
    Fail('unexpected-exit');
    Exit;
  end;
  VmWrite($681E, VmRead($681E) + VmRead($440C));   { далі, за виконаною інструкцією }
  Result := True;
end;

procedure RunLoop;
var
  E: TWsmVmExit;
  Resume: QWord;
begin
  GuestRax := 0;
  GuestRbx := 0;
  GuestRcx := 0;
  GuestRdx := 0;
  WsmJournalReset(Journal);
  Resume := 0;
  { Межа боронить від гостя, що крутиться на виходах. }
  while Journal.Total < 1000 do
  begin
    if RunGuest(Resume) <> 0 then
    begin
      Say('WSM-VMX FAIL step=entry err=');
      SayDec(VmRead($4400));
      Say(#10);
      Break;
    end;
    Resume := 1;
    E.Reason := VmRead($4402);
    E.Rip := VmRead($681E);
    E.Qualification := VmRead($6400);
    E.Rax := GuestRax;
    E.Rcx := GuestRcx;
    E.Rdx := GuestRdx;
    WsmJournalAdd(Journal, E);
    { Старший біт: стан гостя відхилено ще на вході. }
    if (E.Reason and $80000000) <> 0 then
    begin
      Fail('guest-state');
      Break;
    end;
    if (E.Reason and $FFFF) = WsmExitHlt then
    begin
      PrintJournal;
      { Другий CPUID мусив отримати те, що ядро віддало на перший. }
      if (Journal.Total = 6) and (LongWord(Journal.Items[1].Rax) = HvSignature) then
        Say('WSM-VMX GUEST=ok exits=6'#10)
      else
        Fail('journal');
      Exit;
    end;
    if not HandleExit(E) then
      Break;
  end;
  PrintJournal;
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
