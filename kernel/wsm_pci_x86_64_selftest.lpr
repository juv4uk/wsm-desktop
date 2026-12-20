{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ x86-64 PCI I/O binding self-test; privileged routines are linked, never called. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_pci_x86_64_selftest;

uses wsm_pci_mech1, wsm_pci_x86_64;

function SameContext(const A,B:TPciMechanism1Context):Boolean;
var
  LeftBytes,RightBytes:PByte;
  I:LongInt;
begin
  LeftBytes:=@A;
  RightBytes:=@B;
  for I:=0 to SizeOf(TPciMechanism1Context)-1 do
  begin
    if LeftBytes^<>RightBytes^ then Exit(False);
    Inc(LeftBytes);
    Inc(RightBytes);
  end;
  Result:=True;
end;

var
  LockWord:LongWord;
  CpuState,CpuState2:TPciX86CriticalState;
  Context,Context2:TPciMechanism1Context;
  Checks,Failures:LongInt;

procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

procedure TestAbiLayout;
begin
  Check('critical context has the assembly ABI size',
    SizeOf(TPciX86CriticalState)=16);
  Check('shared lock starts at offset zero',
    PtrUInt(@CpuState.SharedLock)-PtrUInt(@CpuState)=0);
  Check('saved RFLAGS is at assembly ABI offset eight',
    PtrUInt(@CpuState.SavedRflags)-PtrUInt(@CpuState)=8);
end;

procedure TestBinding;
begin
  FillChar(Context,SizeOf(Context),0);
  FillChar(Context2,SizeOf(Context2),0);
  Check('binds first CPU x86 port I/O and critical context',
    WsmPciMechanism1BindX86(Context,@LockWord,@CpuState));
  Check('binds second CPU to the same shared PCI lock',
    WsmPciMechanism1BindX86(Context2,@LockWord,@CpuState2));
  Check('bind installs read/write and critical callbacks',
    Assigned(Context.ReadPort32) and Assigned(Context.WritePort32) and
    Assigned(Context.EnterCritical) and Assigned(Context.LeaveCritical));
  Check('each CPU retains a distinct critical context',
    (CpuState.SharedLock=@LockWord) and
    (CpuState2.SharedLock=@LockWord) and
    (CpuState.SavedRflags=0) and (CpuState2.SavedRflags=0) and
    (Context.CriticalContext=@CpuState) and
    (Context2.CriticalContext=@CpuState2) and
    (Context.CriticalContext<>Context2.CriticalContext));
  Check('x86 direct-I/O adapter has no hidden I/O context',
    (Context.IoContext=nil) and (Context2.IoContext=nil));
end;

procedure TestRejectsInvalidState;
var Before:TPciMechanism1Context;
begin
  FillChar(Context,SizeOf(Context),$A5);
  Before:=Context;
  Check('rejects nil shared lock',
    not WsmPciMechanism1BindX86(Context,nil,@CpuState));
  Check('rejected binding leaves the PCI context untouched',
    SameContext(Context,Before));
  Check('rejects nil per-CPU state',
    not WsmPciMechanism1BindX86(Context,@LockWord,nil));
  Check('rejects an unaligned shared lock pointer',
    not WsmPciMechanism1BindX86(Context,
      PLongWord(PtrUInt(@LockWord)+1),@CpuState));
  Check('rejects an unaligned per-CPU state pointer',
    not WsmPciMechanism1BindX86(Context,@LockWord,
      PPciX86CriticalState(PtrUInt(@CpuState)+1)));
end;

begin
  Checks:=0;
  Failures:=0;
  LockWord:=0;
  WriteLn('WSM K5 x86-64 PCI privileged binding self-test');
  TestAbiLayout;
  TestBinding;
  TestRejectsInvalidState;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_PCI_X86_64_SELFTEST_OK');
end.
