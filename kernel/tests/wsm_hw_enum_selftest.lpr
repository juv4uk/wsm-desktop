{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ H1: перел╕к PCI на вигадан╕й шин╕ й розб╕р карти пам'ят╕ з байт╕в. Зал╕за не ч╕па╓. }
program wsm_hw_enum_selftest;

{$mode objfpc}{$J-}

uses
  wsm.acpi,
  wsm.pci,
  wsm.memmap;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

{ Вигадана шина:
    00:00.0  м╕ст 8086:29c0, одна функц╕я (функц╕я 1 в╕дпов╕дала б, але читати ╖╖ не можна);
    00:1f    багатофункц╕ональний: функц╕╖ 0 ╕ 2, функц╕╖ 1 нема;
    03:00.0  пристр╕й за мостом, 10de:1c82;
    ff:1f.0  останн╓ можливе м╕сце. }
function FakeRead(Bus, Dev, Func, Offset: LongWord): LongWord;
var
  Vendor, Device, ClassReg, Header: LongWord;
begin
  Vendor := $FFFF;
  Device := $FFFF;
  ClassReg := 0;
  Header := 0;
  if (Bus = 0) and (Dev = 0) then
  begin
    Vendor := $8086;
    Device := $29C0;
    ClassReg := $06000000;
  end
  else if (Bus = 0) and (Dev = $1F) and ((Func = 0) or (Func = 2)) then
  begin
    Vendor := $8086;
    if Func = 0 then Device := $2918 else Device := $2922;
    if Func = 0 then ClassReg := $06010002 else ClassReg := $01060102;
    Header := $00800000;
  end
  else if (Bus = 3) and (Dev = 0) and (Func = 0) then
  begin
    Vendor := $10DE;
    Device := $1C82;
    ClassReg := $030000A1;
  end
  else if (Bus = $FF) and (Dev = $1F) and (Func = 0) then
  begin
    Vendor := $1234;
    Device := $5678;
  end;
  case Offset of
    0: Result := (Device shl 16) or Vendor;
    8: Result := ClassReg;
    $0C: Result := Header;
  else
    Result := 0;
  end;
end;

function EmptyRead(Bus, Dev, Func, Offset: LongWord): LongWord;
begin
  Result := $FFFFFFFF;
end;

procedure PutU64(P: PByte; V: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    P[I] := (V shr (I * 8)) and $FF;
end;

{ Вигадана ф╕зична пам'ять ACPI: в╕кно Ram почина╓ться з адреси RamBase. }
const
  RamBase = $100000;
  RsdpAt = RamBase;
  XsdtAt = RamBase + $100;
  MadtAt = RamBase + $200;
  HpetAt = RamBase + $300;
  McfgAt = RamBase + $400;

var
  Ram: array[0..$7FF] of Byte;

function FakeMap(Phys: QWord; Length: LongWord): PByte;
begin
  if (Phys < RamBase) or (Phys + Length > RamBase + SizeOf(Ram)) then
    Exit(nil);
  Result := @Ram[Phys - RamBase];
end;

procedure PutText(At: LongInt; const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    Ram[At + I - 1] := Ord(S[I]);
end;

procedure PutU32(At: LongInt; V: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 3 do
    Ram[At + I] := (V shr (I * 8)) and $FF;
end;

{ Виставля╓ байт контрольно╖ суми так, щоб сума перших N байт╕в стала нулем. }
procedure Seal(At, N, SumAt: LongInt);
var
  I, Sum: LongInt;
begin
  Ram[At + SumAt] := 0;
  Sum := 0;
  for I := 0 to N - 1 do
    Sum := (Sum + Ram[At + I]) and $FF;
  Ram[At + SumAt] := (256 - Sum) and $FF;
end;

procedure Header(At: LongInt; const Sig: string; Len: LongInt);
begin
  PutText(At, Sig);
  PutU32(At + 4, Len);
end;

procedure BuildAcpi;
var
  X, M: LongInt;
begin
  FillChar(Ram, SizeOf(Ram), 0);
  PutText(0, 'RSD PTR ');
  Ram[15] := 2;
  PutU32(20, 36);
  PutU32(24, XsdtAt);
  Seal(0, 20, 8);
  Seal(0, 36, 32);

  X := XsdtAt - RamBase;
  Header(X, 'XSDT', 36 + 4 * 8);
  PutU32(X + 36, MadtAt);
  PutU32(X + 44, HpetAt);
  PutU32(X + 52, McfgAt);
  PutU32(X + 60, $900000);        { поза в╕кном: погана таблиця }
  Seal(X, 36 + 4 * 8, 9);

  M := MadtAt - RamBase;
  Header(M, 'APIC', 44 + 8 + 8 + 8 + 12 + 16);
  PutU32(M + 36, $FEE00000);
  Ram[M + 44] := 0; Ram[M + 45] := 8; PutU32(M + 48, 1);       { ув╕мкнений }
  Ram[M + 52] := 0; Ram[M + 53] := 8; PutU32(M + 56, 2);       { можна вв╕мкнути }
  Ram[M + 60] := 0; Ram[M + 61] := 8; PutU32(M + 64, 0);       { вимкнений назовс╕м }
  Ram[M + 68] := 1; Ram[M + 69] := 12; PutU32(M + 72, $FEC00000);
  Ram[M + 80] := 9; Ram[M + 81] := 16; PutU32(M + 88, 1);      { x2APIC }
  Seal(M, 44 + 8 + 8 + 8 + 12 + 16, 9);

  Header(HpetAt - RamBase, 'HPET', 56);
  PutU32(HpetAt - RamBase + 44, $FED00000);
  Seal(HpetAt - RamBase, 56, 9);

  Header(McfgAt - RamBase, 'MCFG', 60);
  PutU32(McfgAt - RamBase + 44, $B0000000);
  Seal(McfgAt - RamBase, 60, 9);
end;

procedure TestAcpi;
var
  A: TWsmAcpiSummary;
begin
  BuildAcpi;
  Check('ACPI '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', WsmAcpiRead(RsdpAt, @FakeMap, A));
  Check(#$D4#$D2#$C9' '#$C4#$CF#$C2#$D2#$A6' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' '#$CA' '#$CF#$C4#$CE#$C1' '#$D0#$CF#$C7#$C1#$CE#$C1'', (A.Tables = 3) and (A.BadTables = 1));
  Check(#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2#$C9': '#$C4#$D7#$C1' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$A6' '#$CA' '#$CF#$C4#$C9#$CE' x2APIC, '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$CE#$C5' '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1'', A.Cpus = 3);
  Check('IOAPIC '#$A6' '#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C9#$CA' APIC', (A.IoApics = 1) and (A.IoApicAddress = $FEC00000) and
    (A.LapicAddress = $FEE00000));
  Check('HPET '#$A6' MCFG', (A.HpetAddress = $FED00000) and (A.McfgBase = $B0000000));

  BuildAcpi;
  Inc(Ram[MadtAt - RamBase + 36]);
  Check('MADT '#$DA' '#$C8#$C9#$C2#$CE#$CF#$C0' '#$D3#$D5#$CD#$CF#$C0' '#$D7#$A6#$C4#$CB#$C9#$C4#$C1#$A4#$D4#$D8#$D3#$D1', '#$D2#$C5#$DB#$D4#$C1' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    WsmAcpiRead(RsdpAt, @FakeMap, A) and (A.Cpus = 0) and (A.Tables = 2) and (A.BadTables = 2));

  BuildAcpi;
  Ram[MadtAt - RamBase + 45] := 0;
  Seal(MadtAt - RamBase, 44 + 8 + 8 + 8 + 12 + 16, 9);
  Check(#$DA#$C1#$D0#$C9#$D3' MADT '#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$A7' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' '#$CE#$C5' '#$DA#$C1#$C3#$C9#$CB#$CC#$C0#$A4'',
    WsmAcpiRead(RsdpAt, @FakeMap, A) and (A.Cpus = 0));

  BuildAcpi;
  Inc(Ram[10]);
  Check('RSDP '#$DA' '#$C8#$C9#$C2#$CE#$CF#$C0' '#$D3#$D5#$CD#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmAcpiRead(RsdpAt, @FakeMap, A));
  BuildAcpi;
  Ram[0] := Ord('X');
  Check(#$DE#$D5#$D6#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3' RSDP '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmAcpiRead(RsdpAt, @FakeMap, A));
  BuildAcpi;
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$C1#$C4#$D2#$C5#$D3#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmAcpiRead(0, @FakeMap, A));
  Check(#$C1#$C4#$D2#$C5#$D3#$C1' '#$D0#$CF#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D4#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmAcpiRead($900000, @FakeMap, A));

  { ACPI 1.0: зам╕сть XSDT список RSDT з 32-б╕тними адресами. }
  BuildAcpi;
  Ram[15] := 0;
  PutU32(16, XsdtAt);
  Seal(0, 20, 8);
  Header(XsdtAt - RamBase, 'RSDT', 36 + 4);
  PutU32(XsdtAt - RamBase + 36, MadtAt);
  Seal(XsdtAt - RamBase, 40, 9);
  Check('ACPI 1.0 '#$DE#$C5#$D2#$C5#$DA' RSDT', WsmAcpiRead(RsdpAt, @FakeMap, A) and (A.Cpus = 3) and
    (A.Tables = 1) and (A.Revision = 0));
end;

procedure Region(var Buffer: array of Byte; Index: LongInt; First, Last: QWord; Kind: Byte);
begin
  PutU64(@Buffer[Index * 24], First);
  PutU64(@Buffer[Index * 24 + 8], Last);
  Buffer[Index * 24 + 16] := Kind;
end;

var
  List: array[0..15] of TWsmPciDevice;
  Short: array[0..1] of TWsmPciDevice;
  Stored, Total: LongInt;
  Map: array[0..4 * 24 - 1] of Byte;
  Info: array[0..$17] of Byte;
  S: TWsmMemSummary;

begin
  Check(#$C1#$C4#$D2#$C5#$D3#$C1' CF8 '#$DA#$C2#$C9#$D2#$C1#$A4' '#$DB#$C9#$CE#$D5', '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA', '#$C6#$D5#$CE#$CB#$C3#$A6#$C0' '#$CA' '#$DA#$D3#$D5#$D7'',
    WsmPciAddress(3, $1F, 2, $0B) = $8003FA08);

  WsmPciEnumerate(@FakeRead, List, Stored, Total);
  Check(#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D0''''#$D1#$D4#$D8' '#$C6#$D5#$CE#$CB#$C3#$A6#$CA'', (Total = 5) and (Stored = 5));
  Check(#$D0#$C5#$D2#$DB#$C9#$CA': '#$CD#$A6#$D3#$D4' '#$C8#$CF#$D3#$D4#$C1' 8086:29c0, '#$CB#$CC#$C1#$D3' 06.00',
    (List[0].VendorId = $8086) and (List[0].DeviceId = $29C0) and (List[0].ClassCode = 6) and
    (List[0].SubClass = 0) and (List[0].Dev = 0));
  Check(#$C2#$C1#$C7#$C1#$D4#$CF#$C6#$D5#$CE#$CB#$C3#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$C9#$CA' '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA': '#$C6#$D5#$CE#$CB#$C3#$A6#$A7' 0 '#$A6' 2',
    (List[1].Dev = $1F) and (List[1].Func = 0) and (List[2].Func = 2) and
    (List[2].DeviceId = $2922));
  Check(#$CB#$CC#$C1#$D3', '#$D0#$A6#$C4#$CB#$CC#$C1#$D3', '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3' '#$A6' '#$D2#$C5#$D7#$A6#$DA#$A6#$D1' '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$A6'',
    (List[2].ClassCode = 1) and (List[2].SubClass = 6) and (List[2].ProgIf = 1) and
    (List[2].Revision = 2));
  Check(#$C2#$A6#$D4' '#$C2#$C1#$C7#$C1#$D4#$CF#$C6#$D5#$CE#$CB#$C3#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$CF#$D3#$D4#$A6' '#$CE#$C5' '#$D7' '#$D4#$C9#$D0#$A6' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C1'', List[1].HeaderType = 0);
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$CE#$C1' '#$DB#$C9#$CE#$A6' 3', (List[3].Bus = 3) and (List[3].VendorId = $10DE));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A4' '#$CD#$A6#$D3#$C3#$C5' ff:1f.0 '#$D4#$C5#$D6' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$CE#$D5#$D4#$CF'', (List[4].Bus = $FF) and (List[4].Dev = $1F));

  WsmPciEnumerate(@FakeRead, Short, Stored, Total);
  Check(#$CD#$C1#$CC#$C9#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB': '#$DA#$C1#$CA#$D7#$A6' '#$CC#$C9#$DB#$C5' '#$D2#$C1#$C8#$D5#$C0#$D4#$D8#$D3#$D1'', (Stored = 2) and (Total = 5));
  WsmPciEnumerate(@EmptyRead, List, Stored, Total);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$DB#$C9#$CE#$C1'', (Stored = 0) and (Total = 0));

  FillChar(Map, SizeOf(Map), 0);
  Region(Map, 0, 0, $A0000, 0);
  Region(Map, 1, $100000, $500000, 1);
  Region(Map, 2, $500000, $8000000, 0);
  Region(Map, 3, $FFFC0000, $100000000, 2);
  Check(#$CB#$C1#$D2#$D4#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', WsmMemMapDecode(@Map[0], 4, S));
  Check(#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D0#$CF#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$CF'', (S.Regions = 4) and (S.UsableRegions = 2));
  Check(#$D7#$A6#$CC#$D8#$CE#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C1'', S.UsableBytes = QWord($A0000) + ($8000000 - $500000));
  Check(#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$D7#$C1#$DE#$C1' '#$CF#$CB#$D2#$C5#$CD#$CF'', S.BootloaderBytes = $400000);
  Check(#$A6#$CE#$DB#$C5' '#$CF#$CB#$D2#$C5#$CD#$CF'', S.OtherBytes = $40000);
  Check(#$CE#$C1#$CA#$D7#$C9#$DD#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8' '#$D7#$A6#$CC#$D8#$CE#$CF#$A7' '#$D0#$C1#$CD''''#$D1#$D4#$A6'', S.HighestUsableEnd = $8000000);

  FillChar(Info, SizeOf(Info), 0);
  PutU64(@Info[WSM_MEMMAP_PTR_OFFSET], QWord(PtrUInt(@Map[0])));
  PutU64(@Info[WSM_MEMMAP_LEN_OFFSET], 4);
  Check('BootInfo: '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$A6' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$DA' '#$DA#$D3#$D5#$D7#$A6#$D7' 8 '#$A6' 16',
    WsmMemMapFromBootInfo(@Info[0], S) and (S.Regions = 4));
  Check(#$C2#$C5#$DA' BootInfo '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not WsmMemMapFromBootInfo(nil, S));

  Check(#$CE#$D5#$CC#$D8' '#$CF#$C2#$CC#$C1#$D3#$D4#$C5#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmMemMapDecode(@Map[0], 0, S));
  Check(#$CE#$C5#$D2#$C5#$C1#$CC#$D8#$CE#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmMemMapDecode(@Map[0], 5000, S));
  Region(Map, 0, $2000, $1000, 0);
  Check(#$CB#$A6#$CE#$C5#$C3#$D8' '#$D0#$C5#$D2#$C5#$C4' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmMemMapDecode(@Map[0], 4, S));
  Region(Map, 0, 0, High(QWord), 0);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$D3#$D5#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmMemMapDecode(@Map[0], 4, S));

  TestAcpi;

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('WSM_HW_ENUM_SELFTEST_OK');
end.
