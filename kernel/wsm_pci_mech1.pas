{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  PCI configuration mechanism #1 bridge for the K5 kernel.

  This unit owns the CF8/CFC transaction protocol, not the privileged x86
  IN/OUT implementation. Platform callbacks must provide port I/O and an
  IRQ-safe, SMP-wide critical section. The complete address/data pair is
  serialized so another CPU or interrupt cannot replace the CF8 latch.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_pci_mech1;

interface

uses wsm_virtio_pci;

const
  WSM_PCI_CONFIG_ADDRESS_PORT=$0CF8;
  WSM_PCI_CONFIG_DATA_PORT=$0CFC;
  WSM_PCI_CONFIG_ENABLE=$80000000;

type
  TPCIMech1PortRead32=function(Context:Pointer; Port:Word;
    var Value:LongWord):Boolean; cdecl;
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
    pmeDataWriteFailed);

function WsmPciMechanism1Address(const Bdf:TPCIBdf; Offset:Word;
  var Address:LongWord; var Error:TPciMechanism1Error):Boolean;

{ These two functions match wsm_virtio_pci.TPCIPortRead32 and can be passed
  directly to WsmVirtioPciDiscover. Context points to TPciMechanism1Context. }
function WsmPciMechanism1Read32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; var Value:LongWord):Boolean; cdecl;
function WsmPciMechanism1Write32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord):Boolean; cdecl;

{ Extended forms expose the exact failure stage to platform bring-up code. }
function WsmPciMechanism1Read32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; var Value:LongWord;
  var Error:TPciMechanism1Error):Boolean;
function WsmPciMechanism1Write32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord;
  var Error:TPciMechanism1Error):Boolean;

implementation

function WsmPciMechanism1Address(const Bdf:TPCIBdf; Offset:Word;
  var Address:LongWord; var Error:TPciMechanism1Error):Boolean;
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
  WsmPciMechanism1Address:=True;
end;

function Prepare(Context:Pointer; NeedRead,NeedWrite:Boolean;
  var C:PPciMechanism1Context; var Error:TPciMechanism1Error):Boolean;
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
  Prepare:=True;
end;

function WsmPciMechanism1Read32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; var Value:LongWord;
  var Error:TPciMechanism1Error):Boolean;
var C:PPciMechanism1Context; Address:LongWord;
begin
  Value:=0;
  WsmPciMechanism1Read32Ex:=False;
  if not Prepare(Context,True,True,C,Error) then Exit;
  if not WsmPciMechanism1Address(Bdf,Offset,Address,Error) then Exit;
  if not C^.EnterCritical(C^.CriticalContext) then
  begin Error:=pmeLockFailed; Exit; end;
  if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_ADDRESS_PORT,
    Address) then
    Error:=pmeAddressWriteFailed
  else if not C^.ReadPort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,Value) then
  begin
    Error:=pmeDataReadFailed;
    Value:=0;
  end
  else
  begin
    Error:=pmeNone;
    WsmPciMechanism1Read32Ex:=True;
  end;
  C^.LeaveCritical(C^.CriticalContext);
end;

function WsmPciMechanism1Write32Ex(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord;
  var Error:TPciMechanism1Error):Boolean;
var C:PPciMechanism1Context; Address:LongWord;
begin
  WsmPciMechanism1Write32Ex:=False;
  if not Prepare(Context,False,True,C,Error) then Exit;
  if not WsmPciMechanism1Address(Bdf,Offset,Address,Error) then Exit;
  if not C^.EnterCritical(C^.CriticalContext) then
  begin Error:=pmeLockFailed; Exit; end;
  if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_ADDRESS_PORT,
    Address) then
    Error:=pmeAddressWriteFailed
  else if not C^.WritePort32(C^.IoContext,WSM_PCI_CONFIG_DATA_PORT,
    Value) then
    Error:=pmeDataWriteFailed
  else
  begin
    Error:=pmeNone;
    WsmPciMechanism1Write32Ex:=True;
  end;
  C^.LeaveCritical(C^.CriticalContext);
end;

function WsmPciMechanism1Read32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; var Value:LongWord):Boolean; cdecl;
var Error:TPciMechanism1Error;
begin
  WsmPciMechanism1Read32:=WsmPciMechanism1Read32Ex(Context,Bdf,Offset,Value,Error);
end;

function WsmPciMechanism1Write32(Context:Pointer; const Bdf:TPCIBdf;
  Offset:Word; Value:LongWord):Boolean; cdecl;
var Error:TPciMechanism1Error;
begin
  WsmPciMechanism1Write32:=WsmPciMechanism1Write32Ex(Context,Bdf,Offset,Value,Error);
end;

end.
