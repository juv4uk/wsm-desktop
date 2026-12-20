{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  x86-64 platform bindings for PCI configuration mechanism #1.

  ABI: System V AMD64. The inline assembly routines execute privileged
  IN/OUT/CLI/STI instructions and are kernel-only. The unit can be linked by
  hosted tests, but those instructions must never be invoked outside CPL0.

  Each logical CPU owns one TPciX86CriticalState AND one independently bound
  TPciMechanism1Context whose CriticalContext points to that local state. Do
  not share a bound TPciMechanism1Context between CPUs. All per-CPU records
  point to the same zero-initialized aligned SharedLock word, preventing the
  CF8 address latch from being overwritten between CF8 and CFC.

  The critical section is deliberately non-reentrant. NMI handlers must not
  call PCI configuration helpers while this lock is held.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_pci_x86_64;

interface

uses wsm_virtio_pci, wsm_pci_mech1;

{$PACKRECORDS 8}
type
  TPciX86CriticalState = record
    SharedLock: PLongWord;
    SavedRflags: QWord;
  end;
  PPciX86CriticalState = ^TPciX86CriticalState;
{$PACKRECORDS DEFAULT}

function WsmPciMechanism1BindX86(var Context:TPciMechanism1Context;
  SharedLock:PLongWord; CpuState:PPciX86CriticalState):Boolean;
function WsmPciX86ReadCr3:QWord; cdecl;

implementation

{ Прив╕лейован╕ прим╕тиви вбудованим асемблером FPC (System V AMD64):
  rdi = Context, si = Port, edx/rdx = значення або адреса результату.
  Лише для CPL0: hosted-тести ╖х компонують, але н╕коли не викликають. }
{$asmmode att}

function WsmPciX86ReadPort32(Context:Pointer; Port:Word;
  out Value:LongWord):Boolean; cdecl; assembler; nostackframe;
asm
  testq %rdx, %rdx
  jz .Lfail
  movq %rdx, %rcx
  movw %si, %dx
  inl %dx, %eax
  movl %eax, (%rcx)
  movb $1, %al
  ret
.Lfail:
  xorl %eax, %eax
end;

function WsmPciX86WritePort32(Context:Pointer; Port:Word;
  Value:LongWord):Boolean; cdecl; assembler; nostackframe;
asm
  movl %edx, %eax
  movw %si, %dx
  outl %eax, %dx
  movb $1, %al
end;

function WsmPciX86EnterCritical(Context:Pointer):Boolean; cdecl; assembler; nostackframe;
asm
  testq %rdi, %rdi
  jz .Lfail
  movq 0(%rdi), %rsi
  testq %rsi, %rsi
  jz .Lfail
  pushfq
  cli
  popq %rax
  andq $0x200, %rax
  movq %rax, 8(%rdi)
.Lspin:
  movl $1, %eax
  lock
  xchgl %eax, (%rsi)
  testl %eax, %eax
  jz .Lacquired
  pause
  jmp .Lspin
.Lacquired:
  movb $1, %al
  ret
.Lfail:
  xorl %eax, %eax
end;

procedure WsmPciX86LeaveCritical(Context:Pointer); cdecl; assembler; nostackframe;
asm
  testq %rdi, %rdi
  jz .Ldone
  movq 0(%rdi), %rdx
  testq %rdx, %rdx
  jz .Ldone
  { x86 TSO: вир╕вняний запис зв╕льня╓ замок ╕з семантикою release. }
  movl $0, (%rdx)
  movq 8(%rdi), %rax
  testq $0x200, %rax
  jz .Ldone
  sti
.Ldone:
end;

function WsmPciX86ReadCr3:QWord; cdecl; assembler; nostackframe;
asm
  movq %cr3, %rax
end;

function WsmPciMechanism1BindX86(var Context:TPciMechanism1Context;
  SharedLock:PLongWord; CpuState:PPciX86CriticalState):Boolean;
begin
  Result:=False;
  if (SharedLock=nil) or (CpuState=nil) then Exit;
  if (PtrUInt(SharedLock) and 3)<>0 then Exit;
  if (PtrUInt(CpuState) and 7)<>0 then Exit;

  CpuState^.SharedLock:=SharedLock;
  CpuState^.SavedRflags:=0;

  Context.IoContext:=nil; { The x86 port primitives do not need an I/O context. }
  Context.CriticalContext:=CpuState;
  Context.ReadPort32:=@WsmPciX86ReadPort32;
  Context.WritePort32:=@WsmPciX86WritePort32;
  Context.EnterCritical:=@WsmPciX86EnterCritical;
  Context.LeaveCritical:=@WsmPciX86LeaveCritical;
  Result:=True;
end;

end.
