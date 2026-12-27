{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Deterministic hosted tests for ACPI S5 discovery and x86 power command framing. }
program wsm_power_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.acpi, wsm.power, wsm.power_x86_64;

const
  RsdpAt = $20;
  RsdtAt = $100;
  FadtAt = $200;
  DsdtAt = $400;
  BufferSize = $600;
  Pm1aPort = $404;
  Pm1bPort = $408;
  ResetPort = $CF9;

type
  TFakeIo = record
    Pm1aValue: Word;
    Pm1bValue: Word;
    Status: Byte;
    Read8Count: LongInt;
    Write8Count: LongInt;
    LastWrite8Port: Word;
    LastWrite8Value: Byte;
    Read16Count: LongInt;
    Write16Count: LongInt;
    LastWrite16Port: Word;
    LastWrite16Value: Word;
    FirstWrite16Port: Word;
    FirstWrite16Value: Word;
  end;

var
  Failures: LongInt;
  Buffer: array[0..BufferSize - 1] of Byte;
  Fake: TFakeIo;

procedure Check(Condition: Boolean; const What: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function MapPhysical(Phys: QWord; Length: LongWord): PByte;
begin
  if Phys > BufferSize then Exit(nil);
  if QWord(Length) > QWord(BufferSize) - Phys then Exit(nil);
  Result := @Buffer[Phys];
end;

procedure PutByte(At: LongInt; Value: Byte);
begin
  Buffer[At] := Value;
end;

procedure PutStr(At: LongInt; const Value: string);
var
  I: LongInt;
begin
  for I := 1 to Length(Value) do
    Buffer[At + I - 1] := Ord(Value[I]);
end;

procedure PutU32(At: LongInt; Value: LongWord);
begin
  Buffer[At] := Byte(Value);
  Buffer[At + 1] := Byte(Value shr 8);
  Buffer[At + 2] := Byte(Value shr 16);
  Buffer[At + 3] := Byte(Value shr 24);
end;

procedure PutU64(At: LongInt; Value: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    Buffer[At + I] := Byte(Value shr (I * 8));
end;

procedure FixChecksum(At, Count, CheckOffset: LongInt);
var
  I, Sum: LongInt;
begin
  Buffer[At + CheckOffset] := 0;
  Sum := 0;
  for I := 0 to Count - 1 do
    Inc(Sum, Buffer[At + I]);
  Buffer[At + CheckOffset] := Byte((256 - (Sum mod 256)) mod 256);
end;

procedure PutGas(At: LongInt; Space, Width, Access: Byte; Address: QWord);
begin
  PutByte(At, Space);
  PutByte(At + 1, Width);
  PutByte(At + 2, 0);
  PutByte(At + 3, Access);
  PutU64(At + 4, Address);
end;

procedure BuildGood;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  PutStr(RsdpAt, 'RSD PTR ');
  PutByte(RsdpAt + 15, 0);
  PutU32(RsdpAt + 16, RsdtAt);
  FixChecksum(RsdpAt, 20, 8);

  PutStr(RsdtAt, 'RSDT');
  PutU32(RsdtAt + 4, 40);
  PutU32(RsdtAt + 36, FadtAt);
  FixChecksum(RsdtAt, 40, 9);

  PutStr(DsdtAt, 'DSDT');
  PutU32(DsdtAt + 4, 48);
  PutByte(DsdtAt + 36, $08);
  PutStr(DsdtAt + 37, '_S5_');
  PutByte(DsdtAt + 41, $12);
  PutByte(DsdtAt + 42, 6);
  PutByte(DsdtAt + 43, 2);
  PutByte(DsdtAt + 44, $0A);
  PutByte(DsdtAt + 45, 5);
  PutByte(DsdtAt + 46, $0A);
  PutByte(DsdtAt + 47, 5);
  FixChecksum(DsdtAt, 48, 9);

  PutStr(FadtAt, 'FACP');
  PutU32(FadtAt + 4, 196);
  PutByte(FadtAt + 8, 6);
  PutU32(FadtAt + 40, DsdtAt);
  PutU32(FadtAt + 64, Pm1aPort);
  PutByte(FadtAt + 89, 2);
  PutGas(FadtAt + 116, 1, 8, 1, ResetPort);
  PutByte(FadtAt + 128, 6);
  PutU64(FadtAt + 140, DsdtAt);
  FixChecksum(FadtAt, 196, 9);
end;

function FakeRead8(Context: Pointer; Port: Word; out Value: Byte): Boolean; cdecl;
begin
  Inc(Fake.Read8Count);
  Result := Port = WSM_POWER_KBC_STATUS;
  Value := Fake.Status;
end;

function FakeWrite8(Context: Pointer; Port: Word; Value: Byte): Boolean; cdecl;
begin
  Inc(Fake.Write8Count);
  Fake.LastWrite8Port := Port;
  Fake.LastWrite8Value := Value;
  Result := True;
end;

function FakeRead16(Context: Pointer; Port: Word; out Value: Word): Boolean; cdecl;
begin
  Inc(Fake.Read16Count);
  Result := (Port = Pm1aPort) or (Port = Pm1bPort);
  Value := 0;
  if Port = Pm1aPort then Value := Fake.Pm1aValue
  else if Port = Pm1bPort then Value := Fake.Pm1bValue;
end;

function FakeWrite16(Context: Pointer; Port: Word; Value: Word): Boolean; cdecl;
begin
  Inc(Fake.Write16Count);
  if Fake.Write16Count = 1 then
  begin
    Fake.FirstWrite16Port := Port;
    Fake.FirstWrite16Value := Value;
  end;
  Fake.LastWrite16Port := Port;
  Fake.LastWrite16Value := Value;
  Result := True;
end;

function ReadPowerInfo(out Info: TWsmAcpiPowerInfo): Boolean;
var
  Summary: TWsmAcpiSummary;
begin
  Result := WsmAcpiRead(RsdpAt, @MapPhysical, Summary);
  Info := Summary.Power;
end;

function FakeIo: TWsmPowerIo;
begin
  Result.Context := nil;
  Result.ReadPort8 := @FakeRead8;
  Result.WritePort8 := @FakeWrite8;
  Result.ReadPort16 := @FakeRead16;
  Result.WritePort16 := @FakeWrite16;
end;

procedure TestAcpiDiscovery;
var
  Info: TWsmAcpiPowerInfo;
begin
  BuildGood;
  Check(ReadPowerInfo(Info), 'valid ACPI root parses');
  Check(Info.ShutdownValid, 'unique static _S5_ enables shutdown');
  Check(Info.Pm1aControlPort = Pm1aPort, 'legacy PM1a port decoded');
  Check(Info.Pm1bControlPort = 0, 'absent PM1b remains absent');
  Check(Info.Pm1ControlLength = 2, 'PM1 register length decoded');
  Check((Info.SleepTypeA = 5) and (Info.SleepTypeB = 5), 'S5 types decoded');
  Check(Info.ResetValid, 'FADT ResetReg decoded');
  Check((Info.ResetPort = ResetPort) and (Info.ResetValue = 6), 'reset register decoded');

  BuildGood;
  PutByte(DsdtAt + 47, 6);
  { Intentionally do not repair the DSDT checksum: power data must be rejected. }
  Check(ReadPowerInfo(Info), 'bad DSDT does not invalidate ACPI root');
  Check(not Info.ShutdownValid, 'bad DSDT checksum refuses S5');
  Check(Info.ResetValid, 'independent reset register remains available');

  BuildGood;
  PutByte(DsdtAt + 45, 8);
  FixChecksum(DsdtAt, 48, 9);
  Check(ReadPowerInfo(Info), 'invalid S5 remains a readable root');
  Check(not Info.ShutdownValid, 'out-of-range S5 type rejected');

  BuildGood;
  PutU32(DsdtAt + 4, 60);
  PutByte(DsdtAt + 48, $08);
  PutStr(DsdtAt + 49, '_S5_');
  PutByte(DsdtAt + 53, $12);
  PutByte(DsdtAt + 54, 6);
  PutByte(DsdtAt + 55, 2);
  PutByte(DsdtAt + 56, $0A);
  PutByte(DsdtAt + 57, 5);
  PutByte(DsdtAt + 58, $0A);
  PutByte(DsdtAt + 59, 5);
  FixChecksum(DsdtAt, 60, 9);
  FixChecksum(FadtAt, 196, 9);
  Check(ReadPowerInfo(Info), 'duplicate _S5_ leaves ACPI root readable');
  Check(not Info.ShutdownValid, 'duplicate _S5_ is ambiguous');

  BuildGood;
  PutByte(FadtAt + 89, 3);
  FixChecksum(FadtAt, 196, 9);
  Check(ReadPowerInfo(Info), 'invalid PM1 width leaves ACPI root readable');
  Check(not Info.ShutdownValid, 'non-16-bit PM1 control length is rejected');

  BuildGood;
  PutGas(FadtAt + 172, 0, 32, 3, $FEE00000);
  FixChecksum(FadtAt, 196, 9);
  Check(ReadPowerInfo(Info), 'unsupported GAS leaves root readable');
  Check(not Info.ShutdownValid, 'MMIO PM1a fails closed');
end;

procedure TestIntegerS5;
var
  Info: TWsmAcpiPowerInfo;
begin
  BuildGood;
  { ACPI описує _S5 як Package, але частина прошивок (таблиці QEMU серед них)
    подає його одним числом. Обидві форми несуть той самий SLP_TYP. }
  PutByte(DsdtAt + 41, $0A);
  PutByte(DsdtAt + 42, 5);
  PutByte(DsdtAt + 43, 0);
  PutByte(DsdtAt + 44, 0);
  PutByte(DsdtAt + 45, 0);
  PutByte(DsdtAt + 46, 0);
  PutByte(DsdtAt + 47, 0);
  FixChecksum(DsdtAt, 48, 9);
  Check(ReadPowerInfo(Info), 'integer _S5 keeps the ACPI root readable');
  Check(Info.ShutdownValid, 'integer _S5 enables shutdown');
  Check((Info.SleepTypeA = 5) and (Info.SleepTypeB = 0),
    'integer _S5 decodes SLP_TYP');
end;

procedure TestShutdown;
var
  Info: TWsmAcpiPowerInfo;
  Io: TWsmPowerIo;
  Error: TWsmPowerError;
begin
  BuildGood;
  Check(ReadPowerInfo(Info), 'shutdown fixture parses');
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pm1aValue := $0001;
  Io := FakeIo;
  Check(WsmPowerShutdown(Info, Io, Error), 'valid S5 command issued');
  Check(Fake.Read16Count = 1, 'PM1a read once');
  Check(Fake.Write16Count = 1, 'PM1a written once');
  Check(Fake.LastWrite16Port = Pm1aPort, 'write targets PM1a');
  Check(Fake.LastWrite16Value = $3401, 'SLP_TYP and SLP_EN preserve SCI_EN');

  BuildGood;
  PutU32(FadtAt + 68, Pm1bPort);
  FixChecksum(FadtAt, 196, 9);
  Check(ReadPowerInfo(Info), 'dual PM1 fixture parses');
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pm1aValue := $0001;
  Fake.Pm1bValue := $0001;
  Io := FakeIo;
  Check(WsmPowerShutdown(Info, Io, Error), 'dual PM1 S5 command issued');
  Check(Fake.Write16Count = 2, 'PM1b and PM1a each written once');
  Check(Fake.FirstWrite16Port = Pm1bPort, 'PM1b is written first');
  Check(Fake.LastWrite16Port = Pm1aPort, 'PM1a is written last');
  Check(Fake.FirstWrite16Value = $3401, 'PM1b receives S5 control word');
  Check(Fake.LastWrite16Value = $3401, 'PM1a receives S5 control word');

  FillChar(Fake, SizeOf(Fake), 0);
  Io := FakeIo;
  Check(not WsmPowerShutdown(Info, Io, Error), 'shutdown refuses without SCI_EN');
  Check(Fake.Write16Count = 0, 'SCI_EN refusal writes nothing');

  FillChar(Fake, SizeOf(Fake), 0);
  Io := FakeIo;
  Info.ShutdownValid := False;
  Check(not WsmPowerShutdown(Info, Io, Error), 'shutdown refuses unverified data');
  Check(Fake.Write16Count = 0, 'unverified data writes nothing');
end;

procedure TestReboot;
var
  Info: TWsmAcpiPowerInfo;
  Io: TWsmPowerIo;
  Error: TWsmPowerError;
begin
  BuildGood;
  Check(ReadPowerInfo(Info), 'reboot fixture parses');
  FillChar(Fake, SizeOf(Fake), 0);
  Io := FakeIo;
  Check(WsmPowerReboot(Info, Io, Error), 'ACPI ResetReg command issued');
  Check(Fake.Write8Count = 1, 'ResetReg written once');
  Check((Fake.LastWrite8Port = ResetPort) and (Fake.LastWrite8Value = 6),
    'firmware reset value used');

  FillChar(Fake, SizeOf(Fake), 0);
  Info.ResetValid := False;
  Io := FakeIo;
  Check(WsmPowerReboot(Info, Io, Error), 'i8042 fallback command issued');
  Check(Fake.Read8Count = 1, 'controller status checked');
  Check((Fake.LastWrite8Port = WSM_POWER_KBC_COMMAND) and
    (Fake.LastWrite8Value = WSM_POWER_KBC_RESET), 'i8042 reset command byte');

  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Status := 2;
  Io := FakeIo;
  Check(not WsmPowerReboot(Info, Io, Error), 'busy controller times out');
  Check(Fake.Write8Count = 0, 'timeout issues no reset command');
  Check(Fake.Read8Count = WSM_POWER_KBC_POLL_MAX, 'poll count is bounded');
end;

procedure TestX86Binding;
var
  Io: TWsmPowerIo;
begin
  Check(WsmPowerX86Bind(Io), 'x86-64 I/O callbacks bind');
  Check(Assigned(Io.ReadPort8) and Assigned(Io.WritePort8), '8-bit callbacks bound');
  Check(Assigned(Io.ReadPort16) and Assigned(Io.WritePort16), '16-bit callbacks bound');
  { Hosted CI must never invoke these privileged IN/OUT callbacks. }
end;

begin
  Failures := 0;
  TestAcpiDiscovery;
  TestIntegerS5;
  TestShutdown;
  TestReboot;
  TestX86Binding;
  WriteLn('wsm.power selftest: ', Failures, ' failures');
  if Failures = 0 then WriteLn('all checks passed');
  Halt(Failures);
end.
