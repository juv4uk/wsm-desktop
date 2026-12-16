{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  PCI configuration mechanism #1 bridge for the K5 kernel.

  This unit owns the CF8/CFC transaction protocol, not the privileged x86
  IN/OUT implementation. Platform callbacks must provide port I/O and an
  IRQ-safe, SMP-wide critical section. The complete address/data pair is
  serialized so another CPU or interrupt cannot replace the CF8 latch.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_pci_mech1;

interface

uses wsm_virtio_pci;

const
  WSM_PCI_CONFIG_ADDRESS_PORT=$0CF8;
  WSM_PCI_CONFIG_DATA_PORT=$0CFC;
  WSM_PCI_CONFIG_ENABLE=$80000000;
  WSM_PCI_COMMAND_STATUS_OFFSET=$04;

type
  TPCIMech1PortRead32=function(Context:Pointer; Port:Word;
    out Value:LongWord):Boolean; cdecl;
  TPCIMech1PortWrite32=function(Context:Pointer; Port:Word;
    Value:LongWord):Boolean; cdecl;
  TPCIMech1EnterCritical=function(Context:Pointer):Boolean; cdecl;
  TPCIMech1LeaveCritical=procedure(Context:Pointer); cdecl;

  TPciMechanism1Context=record
    IoContext:Pointer;
    CriticalContext:Pointer;
    ReadPort32:TPCIMech1PortRead32;
    WritePort32:TPCIMech1PortWrite32;
    EnterCritical:TPCIMech1EnterCritical;
    LeaveCritical:TPCIMech1LeaveCritical;
  end;
  PPciMechanism1Context=^TPciMechanism1Context;

  TPciMechanism1Error=(pmeNone,pmeMissingContext,pmeMissingCallback,
    pmeBadDeviceNumber,pmeBadFunctionNumber,pmeBadOffset,
    pmeLockFailed,pmeAddressWriteFailed,pmeDataReadFailed,
    pmeDataWriteFailed,pmeCommandMaskConflict,pmeCommandReadbackFailed,
    pmeCommandReadbackMismatch);

function WsmPciMechanism1Address(const Bdf:TPCIBdf; Offset:Word;
  out Address:LongWord; out Error:TPciMechanism1Error):Boolean;

{ These two functions match wsm_virtio_pci.TPCIPortRead32 and can be passed
  directly to WsmVirtioPciDiscover. Context points to TPciMechanism1Context. }
function WsmPciMechanism1Read32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; out Value:LongWord):Boolean; cdecl;
function WsmPciMechanism1Write32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord):Boolean; cdecl;

{ Extended forms expose the exact failure stage to platform bring-up code. }
function WsmPciMechanism1Read32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; out Value:LongWord;
  out Error:TPciMechanism1Error):Boolean;
function WsmPciMechanism1Write32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord;
  out Error:TPciMechanism1Error):Boolean;

{ Atomic command-register RMW under one CF8/CFC critical section. The write
  sends zero in PCI Status[31:16], whose set bits are write-one-to-clear. }
function WsmPciMechanism1UpdateCommandEx(Context:Pointer;
  const Bdf:TPCIBdf; SetBits,ClearBits:Word;
  out ObservedCommand:Word;
  out Error:TPciMechanism1Error):Boolean;

implementation

function WsmPciMechanism1Address(const Bdf:TPCIBdf; Offset:Word;
  out Address:LongWord; out Error:TPciMechanism1Error):Boolean;
begin
  Address:=0;
  Error:=pmeNone;
  if Bdf.Device>31 then
  begin Error:=pmeBadDeviceNumber; Exit(False); end;
  if Bdf.Func>7 then
  begin Error:=pmeBadFunctionNumber; Exit(False); end;
  if (Offset>$FC) or ((Offset and 3)<>0) then
  begin Error:=pmeBadOffset; Exit(False); end;

  Address:=WSM_PCI_CONFIG_ENABLE or
    (LongWord(Bdf.Bus) shl 16) or
    (LongWord(Bdf.Device) shl 11) or
    (LongWord(Bdf.Func) shl 8) or LongWord(Offset);
  Result:=True;
end;

function Prepare(Context:Pointer; NeedRead,NeedWrite:Boolean;
  out C:PPciMechanism1Context; out Error:TPciMechanism1Error):Boolean;
begin
  C:=nil;
  Error:=pmeNone;
  if Context=nil then
  begin Error:=pmeMissingContext; Exit(False); end;
  C:=PPciMechanism1Context(Context);
  if not Assigned(C^.EnterCritical) or not Assigned(C^.LeaveCritical) or
    (NeedRead and not Assigned(C^.ReadPort32)) or
    (NeedWrite and not Assigned(C^.WritePort32)) then
  begin Error:=pmeMissingCallback; Exit(False); end;
  Result:=True;
end;

function WsmPciMechanism1UpdateCommandEx(Context:Pointer;
  const Bdf:TPCIBdf; SetBits,ClearBits:Word;
  out ObservedCommand:Word;
  out Error:TPciMechanism1Error):Boolean;
var
  C:PPciMechanism1Context;
  Address,CurrentDword,ReadbackDword:LongWord;
  CurrentCommand,TargetCommand:Word;
begin
  ObservedCommand:=0;
  Result:=False;
  Error:=pmeNone;
  if (SetBits and ClearBits)<>0 then
  begin Error:=pmeCommandMaskConflict; Exit; end;
  if not Prepare(Context,True,True,C,Error) then Exit;
  if not WsmPciMechanism1Address(Bdf,WSM_PCI_COMMAND_STATUS_OFFSET,
    Address,Error) then Exit;
  if not C^.EnterCritical(C^.CriticalContext) then
  begin Error:=pmeLockFailed; Exit; end;
  try
    if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_ADDRESS_PORT,
      Address) then
    begin Error:=pmeAddressWriteFailed; Exit; end;
    if not C^.ReadPort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,
      CurrentDword) then
    begin Error:=pmeDataReadFailed; Exit; end;

    CurrentCommand:=Word(CurrentDword and $FFFF);
    TargetCommand:=(CurrentCommand or SetBits) and not ClearBits;
    if TargetCommand=CurrentCommand then
    begin
      ObservedCommand:=CurrentCommand;
      Result:=True;
      Exit;
    end;

    { Do not echo PCI Status[31:16]: those bits are write-one-to-clear. }
    if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,
      LongWord(TargetCommand)) then
    begin Error:=pmeDataWriteFailed; Exit; end;
    if not C^.ReadPort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,
      ReadbackDword) then
    begin Error:=pmeCommandReadbackFailed; Exit; end;

    ObservedCommand:=Word(ReadbackDword and $FFFF);
    if ObservedCommand<>TargetCommand then
    begin Error:=pmeCommandReadbackMismatch; Exit; end;
    Error:=pmeNone;
    Result:=True;
  finally
    C^.LeaveCritical(C^.CriticalContext);
  end;
end;

function WsmPciMechanism1Read32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; out Value:LongWord;
  out Error:TPciMechanism1Error):Boolean;
var C:PPciMechanism1Context; Address:LongWord;
begin
  Value:=0;
  Result:=False;
  if not Prepare(Context,True,True,C,Error) then Exit;
  if not WsmPciMechanism1Address(Bdf,Offset,Address,Error) then Exit;
  if not C^.EnterCritical(C^.CriticalContext) then
  begin Error:=pmeLockFailed; Exit; end;
  try
    if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_ADDRESS_PORT,
      Address) then
    begin Error:=pmeAddressWriteFailed; Exit; end;
    if not C^.ReadPort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,Value) then
    begin Error:=pmeDataReadFailed; Value:=0; Exit; end;
    Error:=pmeNone;
    Result:=True;
  finally
    C^.LeaveCritical(C^.CriticalContext);
  end;
end;

function WsmPciMechanism1Write32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord;
  out Error:TPciMechanism1Error):Boolean;
var C:PPciMechanism1Context; Address:LongWord;
begin
  Result:=False;
  if not Prepare(Context,False,True,C,Error) then Exit;
  if not WsmPciMechanism1Address(Bdf,Offset,Address,Error) then Exit;
  if not C^.EnterCritical(C^.CriticalContext) then
  begin Error:=pmeLockFailed; Exit; end;
  try
    if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_ADDRESS_PORT,
      Address) then
    begin Error:=pmeAddressWriteFailed; Exit; end;
    if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,
      Value) then
    begin Error:=pmeDataWriteFailed; Exit; end;
    Error:=pmeNone;
    Result:=True;
  finally
    C^.LeaveCritical(C^.CriticalContext);
  end;
end;

function WsmPciMechanism1Read32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; out Value:LongWord):Boolean; cdecl;
var Error:TPciMechanism1Error;
begin
  Result:=WsmPciMechanism1Read32Ex(Context,Bdf,Offset,Value,Error);
end;

function WsmPciMechanism1Write32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord):Boolean; cdecl;
var Error:TPciMechanism1Error;
begin
  Result:=WsmPciMechanism1Write32Ex(Context,Bdf,Offset,Value,Error);
end;

end.
