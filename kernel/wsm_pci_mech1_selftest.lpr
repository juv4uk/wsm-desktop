{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 PCI mechanism #1 address/transaction self-test over fake port I/O. }
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_pci_mech1_selftest;

uses wsm_virtio_pci, wsm_pci_mech1;

type
  TFakePorts=record
    LockHeld:Boolean;
    RejectLock,RejectAddressWrite,RejectDataRead,RejectDataWrite:Boolean;
    LockEnters,LockLeaves,PortWrites,PortReads:LongInt;
    Address:LongWord;
    ConfigValue,WrittenValue:LongWord;
    LastWritePort,LastReadPort:Word;
    SequenceError:Boolean;
  end;
  PFakePorts=^TFakePorts;

var
  Fake:TFakePorts;
  Io:TPciMechanism1Context;
  Bdf:TPCIBdf;
  Address,Value:LongWord;
  Error:TPciMechanism1Error;
  Checks,Failures:LongInt;

procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

function EnterCritical(Context:Pointer):Boolean; cdecl;
var F:PFakePorts;
begin
  EnterCritical:=False;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if F^.LockHeld then F^.SequenceError:=True;
  if F^.RejectLock then Exit;
  F^.LockHeld:=True;
  Inc(F^.LockEnters);
  EnterCritical:=True;
end;

procedure LeaveCritical(Context:Pointer); cdecl;
var F:PFakePorts;
begin
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if not F^.LockHeld then F^.SequenceError:=True;
  F^.LockHeld:=False;
  Inc(F^.LockLeaves);
end;

function FakePortWrite32(Context:Pointer; Port:Word;
  PortValue:LongWord):Boolean; cdecl;
var F:PFakePorts;
begin
  FakePortWrite32:=False;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if not F^.LockHeld then F^.SequenceError:=True;
  Inc(F^.PortWrites);
  F^.LastWritePort:=Port;
  if Port=WSM_PCI_CONFIG_ADDRESS_PORT then
  begin
    if F^.RejectAddressWrite then Exit;
    F^.Address:=PortValue;
    FakePortWrite32:=True;
  end
  else if Port=WSM_PCI_CONFIG_DATA_PORT then
  begin
    if F^.RejectDataWrite then Exit;
    F^.WrittenValue:=PortValue;
    FakePortWrite32:=True;
  end;
end;

function FakePortRead32(Context:Pointer; Port:Word;
  var PortValue:LongWord):Boolean; cdecl;
var F:PFakePorts;
begin
  FakePortRead32:=False;
  PortValue:=0;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if not F^.LockHeld then F^.SequenceError:=True;
  Inc(F^.PortReads);
  F^.LastReadPort:=Port;
  if (Port<>WSM_PCI_CONFIG_DATA_PORT) or F^.RejectDataRead then Exit;
  PortValue:=F^.ConfigValue;
  FakePortRead32:=True;
end;

procedure ResetFixture;
begin
  FillChar(Fake,SizeOf(Fake),0);
  FillChar(Io,SizeOf(Io),0);
  Io.IoContext:=@Fake;
  Io.CriticalContext:=@Fake;
  Io.ReadPort32:=@FakePortRead32;
  Io.WritePort32:=@FakePortWrite32;
  Io.EnterCritical:=@EnterCritical;
  Io.LeaveCritical:=@LeaveCritical;
  Bdf.Bus:=1;
  Bdf.Device:=2;
  Bdf.Func:=3;
end;

procedure TestAddressEncoding;
begin
  ResetFixture;
  Check('encodes bus/device/function/register',
    WsmPciMechanism1Address(Bdf,$10,Address,Error) and
    (Address=$80011310) and (Error=pmeNone));
  Bdf.Bus:=$FF; Bdf.Device:=31; Bdf.Func:=7;
  Check('encodes maximum BDF and last aligned legacy register',
    WsmPciMechanism1Address(Bdf,$FC,Address,Error) and
    (Address=$80FFFFFC));
  Check('rejects unaligned register',
    not WsmPciMechanism1Address(Bdf,$02,Address,Error) and
    (Error=pmeBadOffset));
  Check('rejects register outside 256-byte mechanism #1 space',
    not WsmPciMechanism1Address(Bdf,$100,Address,Error) and
    (Error=pmeBadOffset));
  Bdf.Device:=32;
  Check('rejects device number above 31',
    not WsmPciMechanism1Address(Bdf,0,Address,Error) and
    (Error=pmeBadDeviceNumber));
  Bdf.Device:=0; Bdf.Func:=8;
  Check('rejects function number above 7',
    not WsmPciMechanism1Address(Bdf,0,Address,Error) and
    (Error=pmeBadFunctionNumber));
end;

procedure TestReadTransaction;
begin
  ResetFixture;
  Fake.ConfigValue:=$1234ABCD;
  Check('reads configuration dword through CF8 then CFC',
    WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Value=$1234ABCD) and (Error=pmeNone));
  Check('read transaction writes CF8 once then reads CFC once',
    (Fake.PortWrites=1) and (Fake.PortReads=1) and
    (Fake.Address=$80011310) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_ADDRESS_PORT) and
    (Fake.LastReadPort=WSM_PCI_CONFIG_DATA_PORT));
  Check('read transaction releases the critical section',
    (Fake.LockEnters=1) and (Fake.LockLeaves=1) and
    not Fake.LockHeld and not Fake.SequenceError);
end;

procedure TestWriteTransaction;
begin
  ResetFixture;
  Check('writes configuration dword through CF8 then CFC',
    WsmPciMechanism1Write32Ex(@Io,Bdf,$24,$DEADBEEF,Error) and
    (Error=pmeNone) and (Fake.WrittenValue=$DEADBEEF));
  Check('write transaction writes CF8 then CFC exactly once',
    (Fake.PortWrites=2) and (Fake.PortReads=0) and
    (Fake.Address=$80011324) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_DATA_PORT));
  Check('write transaction releases the critical section',
    (Fake.LockEnters=1) and (Fake.LockLeaves=1) and
    not Fake.LockHeld and not Fake.SequenceError);
end;

procedure TestFailurePaths;
begin
  ResetFixture;
  Fake.RejectAddressWrite:=True;
  Check('read address-port failure skips data-port read',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeAddressWriteFailed) and (Fake.PortWrites=1) and
    (Fake.PortReads=0) and (Fake.LockLeaves=1) and
    not Fake.LockHeld);

  ResetFixture;
  Fake.RejectAddressWrite:=True;
  Check('write address-port failure skips data-port write',
    not WsmPciMechanism1Write32Ex(@Io,Bdf,$10,$A5A5A5A5,Error) and
    (Error=pmeAddressWriteFailed) and (Fake.PortWrites=1) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_ADDRESS_PORT) and
    (Fake.WrittenValue=0) and (Fake.LockLeaves=1) and
    not Fake.LockHeld);

  ResetFixture;
  Fake.RejectDataRead:=True;
  Check('data-port read failure resets value and unlocks',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeDataReadFailed) and (Value=0) and
    (Fake.PortWrites=1) and (Fake.PortReads=1) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_ADDRESS_PORT) and
    (Fake.LastReadPort=WSM_PCI_CONFIG_DATA_PORT) and
    (Fake.LockLeaves=1) and not Fake.LockHeld and
    not Fake.SequenceError);

  ResetFixture;
  Fake.RejectDataWrite:=True;
  Check('data-port write failure is reported and unlocks',
    not WsmPciMechanism1Write32Ex(@Io,Bdf,$10,$A5A5A5A5,Error) and
    (Error=pmeDataWriteFailed) and
    (Fake.PortWrites=2) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_DATA_PORT) and
    (Fake.LockLeaves=1) and not Fake.LockHeld and
    not Fake.SequenceError);

  ResetFixture;
  Fake.RejectLock:=True;
  Check('lock refusal performs no port I/O',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeLockFailed) and
    (Fake.LockEnters=0) and (Fake.LockLeaves=0) and
    (Fake.PortWrites=0) and (Fake.PortReads=0));

  ResetFixture;
  Check('bad offset is rejected before taking lock',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$11,Value,Error) and
    (Error=pmeBadOffset) and
    (Fake.LockEnters=0) and (Fake.PortWrites=0));

  ResetFixture;
  Io.WritePort32:=nil;
  Check('missing mandatory port callback is rejected',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeMissingCallback));
end;

procedure TestDiscoveryCallbackCompatibility;
begin
  ResetFixture;
  Fake.ConfigValue:=$AABBCCDD;
  Check('read adapter keeps the VirtIO discovery callback signature',
    WsmPciMechanism1Read32(@Io,Bdf,$00,Value) and
    (Value=$AABBCCDD));
end;

begin
  Checks:=0;
  Failures:=0;
  WriteLn('WSM K5 PCI mechanism #1 self-test');
  TestAddressEncoding;
  TestReadTransaction;
  TestWriteTransaction;
  TestFailurePaths;
  TestDiscoveryCallbackCompatibility;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_PCI_MECH1_SELFTEST_OK');
end.
