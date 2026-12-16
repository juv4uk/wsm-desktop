{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 PCI mechanism #1 address/transaction self-test over fake port I/O. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_pci_mech1_selftest;

uses wsm_virtio_pci, wsm_pci_mech1, wsm_pci_command;

type
  TFakePorts=record
    LockHeld:Boolean;
    RejectLock,RejectAddressWrite,RejectDataRead,RejectDataWrite:Boolean;
    RejectReadback,CorruptReadback:Boolean;
    LockEnters,LockLeaves,PortWrites,PortReads,DataWrites:LongInt;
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
  Result:=False;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if F^.LockHeld then F^.SequenceError:=True;
  if F^.RejectLock then Exit;
  F^.LockHeld:=True;
  Inc(F^.LockEnters);
  Result:=True;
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
  Result:=False;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if not F^.LockHeld then F^.SequenceError:=True;
  Inc(F^.PortWrites);
  F^.LastWritePort:=Port;
  if Port=WSM_PCI_CONFIG_ADDRESS_PORT then
  begin
    if F^.RejectAddressWrite then Exit;
    F^.Address:=PortValue;
    Result:=True;
  end
  else if Port=WSM_PCI_CONFIG_DATA_PORT then
  begin
    if F^.RejectDataWrite then Exit;
    F^.WrittenValue:=PortValue;
    Inc(F^.DataWrites);
    { PCI Status is W1C: a zero write preserves the high status word. }
    F^.ConfigValue:=(F^.ConfigValue and $FFFF0000) or (PortValue and $FFFF);
    Result:=True;
  end;
end;

function FakePortRead32(Context:Pointer; Port:Word;
  out PortValue:LongWord):Boolean; cdecl;
var F:PFakePorts;
begin
  Result:=False;
  PortValue:=0;
  F:=PFakePorts(Context);
  if F=nil then Exit;
  if not F^.LockHeld then F^.SequenceError:=True;
  Inc(F^.PortReads);
  F^.LastReadPort:=Port;
  if (Port<>WSM_PCI_CONFIG_DATA_PORT) or F^.RejectDataRead then Exit;
  if F^.RejectReadback and (F^.DataWrites<>0) then Exit;
  PortValue:=F^.ConfigValue;
  if F^.CorruptReadback and (F^.DataWrites<>0) then
    PortValue:=PortValue xor $00000002;
  Result:=True;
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
  Check('read transaction is serialized and releases critical section',
    (Fake.LockEnters=1) and (Fake.LockLeaves=1) and
    not Fake.LockHeld and not Fake.SequenceError);
  Check('read transaction uses expected address and data ports',
    (Fake.Address=$80011310) and
    (Fake.LastWritePort=WSM_PCI_CONFIG_ADDRESS_PORT) and
    (Fake.LastReadPort=WSM_PCI_CONFIG_DATA_PORT));
end;

procedure TestWriteTransaction;
begin
  ResetFixture;
  Check('writes configuration dword through CF8 then CFC',
    WsmPciMechanism1Write32Ex(@Io,Bdf,$24,$DEADBEEF,Error) and
    (Error=pmeNone) and (Fake.WrittenValue=$DEADBEEF));
  Check('write transaction releases lock and uses data port',
    (Fake.LockEnters=1) and (Fake.LockLeaves=1) and
    not Fake.LockHeld and not Fake.SequenceError and
    (Fake.LastWritePort=WSM_PCI_CONFIG_DATA_PORT));
end;

procedure TestFailurePaths;
begin
  ResetFixture;
  Fake.RejectAddressWrite:=True;
  Check('address-port failure is reported',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeAddressWriteFailed) and (Fake.LockLeaves=1) and
    not Fake.LockHeld);

  ResetFixture;
  Fake.RejectDataRead:=True;
  Check('data-port read failure is reported and unlocks',
    not WsmPciMechanism1Read32Ex(@Io,Bdf,$10,Value,Error) and
    (Error=pmeDataReadFailed) and (Value=0) and
    (Fake.LockLeaves=1) and not Fake.LockHeld);

  ResetFixture;
  Fake.RejectDataWrite:=True;
  Check('data-port write failure is reported and unlocks',
    not WsmPciMechanism1Write32Ex(@Io,Bdf,$10,$A5A5A5A5,Error) and
    (Error=pmeDataWriteFailed) and
    (Fake.LockLeaves=1) and not Fake.LockHeld);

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

procedure TestCommandRegisterRmw;
var Observed:Word;
begin
  ResetFixture;
  Fake.ConfigValue:=$A5A58005;
  Check('enables memory-space decode and disables bus mastering',
    WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Error=pmeNone) and (Observed=$8003));
  Check('command RMW preserves all unrelated command bits',
    (Fake.WrittenValue and $FFFF)=$8003);
  Check('command RMW writes zero to W1C PCI status bits',
    (Fake.WrittenValue and $FFFF0000)=0);
  Check('zero status write preserves existing W1C status flags',
    (Fake.ConfigValue and $FFFF0000)=$A5A50000);
  Check('command RMW performs read, write and readback under one lock',
    (Fake.LockEnters=1) and (Fake.LockLeaves=1) and
    (Fake.DataWrites=1) and (Fake.PortReads=2) and
    not Fake.LockHeld and not Fake.SequenceError);
end;

procedure TestCommandRmwNoopAndFailures;
var Observed:Word;
begin
  ResetFixture;
  Fake.ConfigValue:=$DEAD8003;
  Check('already-prepared command returns without an unnecessary write',
    WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Observed=$8003) and (Fake.DataWrites=0));

  ResetFixture;
  Check('rejects overlapping set and clear masks before I/O',
    not WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0002,Observed,Error) and
    (Error=pmeCommandMaskConflict) and (Fake.PortWrites=0));

  ResetFixture;
  Fake.RejectDataWrite:=True;
  Check('command write failure is reported and lock is released',
    not WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Error=pmeDataWriteFailed) and
    (Fake.LockLeaves=1) and not Fake.LockHeld);

  ResetFixture;
  Fake.RejectReadback:=True;
  Fake.ConfigValue:=$00000005;
  Check('command readback read failure is reported',
    not WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Error=pmeCommandReadbackFailed) and
    (Fake.LockLeaves=1) and not Fake.LockHeld);

  ResetFixture;
  Fake.CorruptReadback:=True;
  Fake.ConfigValue:=$00000005;
  Check('command readback mismatch is refused',
    not WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Error=pmeCommandReadbackMismatch) and
    (Fake.LockLeaves=1) and not Fake.LockHeld);

  ResetFixture;
  Fake.RejectLock:=True;
  Check('command RMW lock refusal performs no port I/O',
    not WsmPciMechanism1UpdateCommandEx(@Io,Bdf,$0002,$0004,Observed,Error) and
    (Error=pmeLockFailed) and
    (Fake.PortWrites=0) and (Fake.PortReads=0));
end;

procedure TestCommandPrepareMmio;
var Observed:Word;
begin
  ResetFixture;
  Fake.ConfigValue:=$5AA58005;
  Check('VirtIO MMIO preparation enables MSE while keeping BME off',
    WsmPciCommandPrepareMmio(@Io,Bdf,Observed,Error) and
    (Observed=$8003));
  Check('MMIO preparation preserves PCI Status and unrelated command bits',
    (Fake.ConfigValue=$5AA58003) and
    (Fake.WrittenValue=$00008003));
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
  TestCommandRegisterRmw;
  TestCommandRmwNoopAndFailures;
  TestCommandPrepareMmio;
  TestDiscoveryCallbackCompatibility;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_PCI_MECH1_SELFTEST_OK');
end.
