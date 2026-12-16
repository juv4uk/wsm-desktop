{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Hosted tests for CPUID/MTRR snapshot policy. All RDMSR values are faked.
  The linked hardware object is used only for the unprivileged CPUID check;
  the CPL0-only RDMSR symbol is deliberately never invoked.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_x86_cpu_selftest;

uses wsm_x86_pat, wsm_x86_cpu, wsm_x86_cpu_x86_64;

const
  CPUID_PAT = LongWord(1) shl WSM_X86_CPUID_PAT_EDX_BIT;
  CPUID_MTRR = LongWord(1) shl WSM_X86_CPUID_MTRR_EDX_BIT;
  CPUID_PAT_MTRR = CPUID_PAT or CPUID_MTRR;
  DEFAULT_PAT: QWord = QWord($0007040600070406);
  DEFAULT_MTRRCAP: QWord = $108;
  DEFAULT_MTRR_DEF_TYPE: QWord = $C06;

  FIXED_MSRS: array[0..WSM_X86_MTRR_FIXED_COUNT - 1] of LongWord = (
    $250, $258, $259, $268, $269, $26A, $26B, $26C, $26D, $26E, $26F
  );

type
  TFakeCpu = record
    MaximumBasicLeaf: LongWord;
    MaximumExtendedLeaf: LongWord;
    PhysicalAddressBits: LongWord;
    FeatureEdx: LongWord;
    CpuidFailLeaf: LongInt;
    MsrFailCall: LongInt;
    MsrCalls: LongInt;
    LastMsrIndex: LongWord;
    PatValue: QWord;
    MtrrCapability: QWord;
    MtrrDefaultType: QWord;
  end;
  PFakeCpu = ^TFakeCpu;

var
  Fake: TFakeCpu;
  Source: TX86CpuProbeSource;
  Snapshot: TX86CpuSnapshot;
  Error: TX86CpuProbeError;
  Eax, Ebx, Ecx, Edx: LongWord;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function ReadFakeCpuid(Context: Pointer; Leaf, SubLeaf: LongWord;
  out A, B, C, D: LongWord): Boolean; cdecl; forward;

function ReadFakeMsr(Context: Pointer; MsrIndex: LongWord;
  out MsrValue: QWord): Boolean; cdecl; forward;

procedure ResetFake(Features: LongWord);
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.MaximumBasicLeaf := 1;
  Fake.MaximumExtendedLeaf := WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH;
  Fake.PhysicalAddressBits := 46;
  Fake.FeatureEdx := Features;
  Fake.CpuidFailLeaf := -1;
  Fake.MsrFailCall := -1;
  Fake.PatValue := DEFAULT_PAT;
  Fake.MtrrCapability := DEFAULT_MTRRCAP;
  Fake.MtrrDefaultType := DEFAULT_MTRR_DEF_TYPE;
  Source.Context := @Fake;
  Source.ReadCpuid := @ReadFakeCpuid;
  Source.ReadMsr64 := @ReadFakeMsr;
end;

function ReadFakeCpuid(Context: Pointer; Leaf, SubLeaf: LongWord;
  out A, B, C, D: LongWord): Boolean; cdecl;
var F: PFakeCpu;
begin
  A := 0; B := 0; C := 0; D := 0;
  Result := False;
  F := PFakeCpu(Context);
  if F = nil then Exit;
  if LongInt(Leaf) = F^.CpuidFailLeaf then Exit;
  case Leaf of
    0:
      begin
        A := F^.MaximumBasicLeaf;
        B := $756E6547;
        D := $49656E69;
        C := $6C65746E;
      end;
    1:
      begin
        A := $000906E9;
        B := $00000800;
        C := 0;
        D := F^.FeatureEdx;
      end;
    WSM_X86_CPUID_LEAF_EXTENDED_MAX:
      begin
        A := F^.MaximumExtendedLeaf;
      end;
    WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH:
      begin
        A := F^.PhysicalAddressBits;
      end;
  else
    Exit;
  end;
  Result := True;
end;

function ReadFakeMsr(Context: Pointer; MsrIndex: LongWord;
  out MsrValue: QWord): Boolean; cdecl;
var
  F: PFakeCpu;
  I: LongWord;
begin
  MsrValue := 0;
  Result := False;
  F := PFakeCpu(Context);
  if F = nil then Exit;
  Inc(F^.MsrCalls);
  F^.LastMsrIndex := MsrIndex;
  if (F^.MsrFailCall > 0) and
     (F^.MsrCalls = F^.MsrFailCall) then Exit;

  case MsrIndex of
    WSM_X86_IA32_PAT: MsrValue := F^.PatValue;
    WSM_X86_IA32_MTRRCAP: MsrValue := F^.MtrrCapability;
    WSM_X86_IA32_MTRR_DEF_TYPE: MsrValue := F^.MtrrDefaultType;
  else
    for I := 0 to WSM_X86_MTRR_FIXED_COUNT - 1 do
      if MsrIndex = FIXED_MSRS[I] then
      begin
        MsrValue := QWord($0101010101010101) * QWord(I + 1);
        Exit(True);
      end;

    if (MsrIndex >= WSM_X86_IA32_MTRR_PHYSBASE0) and
       (MsrIndex < WSM_X86_IA32_MTRR_PHYSBASE0 +
         (WSM_X86_MTRR_MAX_VARIABLE_RANGES * 2)) then
    begin
      I := MsrIndex - WSM_X86_IA32_MTRR_PHYSBASE0;
      if (I and 1) = 0 then
        MsrValue := QWord($0000000000000606) + QWord(I div 2)
      else
        MsrValue := QWord($0000000FFFFFF800);
    end
    else
      Exit;
  end;
  Result := True;
end;

procedure TestLiveCpuid;
begin
  Check('x86-64 CPUID primitive returns leaf zero',
    WsmX86ReadCpuid(0, 0, Eax, Ebx, Ecx, Edx) and (Eax >= 1));
  Check('x86-64 CPUID primitive returns a vendor signature',
    (Ebx <> 0) and (Ecx <> 0) and (Edx <> 0));

end;

procedure TestFullCapture;
begin
  ResetFake(CPUID_PAT_MTRR);
  Fake.MtrrCapability := QWord(2) or WSM_X86_MTRRCAP_FIXED_SUPPORT;
  Check('captures full PAT/MTRR snapshot',
    WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceNone) and Snapshot.Valid);
  Check('records PAT capability and full IA32_PAT value',
    Snapshot.PatSupported and (Snapshot.PatValue = DEFAULT_PAT));
  Check('captures MAXPHYADDR from CPUID 80000008H',
    (Snapshot.MaximumExtendedLeaf = WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH) and
    (Snapshot.PhysicalAddressBits = 46));
  Check('records raw MTRR capability and default type',
    Snapshot.MtrrSupported and
    (Snapshot.MtrrCapability = Fake.MtrrCapability) and
    (Snapshot.MtrrDefaultType = DEFAULT_MTRR_DEF_TYPE));
  Check('reads all eleven fixed MTRR registers',
    (Snapshot.MtrrFixedCount = WSM_X86_MTRR_FIXED_COUNT) and
    (Snapshot.MtrrFixed[0] = QWord($0101010101010101)) and
    (Snapshot.MtrrFixed[10] = QWord($0B0B0B0B0B0B0B0B)));
  Check('reads exactly two variable MTRR pairs',
    (Snapshot.MtrrVariableCount = 2) and
    (Snapshot.MtrrVariable[0].PhysicalBase = $606) and
    (Snapshot.MtrrVariable[1].PhysicalBase = $607) and
    (Snapshot.MtrrVariable[1].PhysicalMask = $0FFFFFF800));
  Check('successful complete capture consumes exact MSR count',
    Fake.MsrCalls = 1 + 1 + 1 + 11 + 4);
end;

procedure TestFeatureGates;
begin
  ResetFake(0);
  Check('captures CPU with neither PAT nor MTRR',
    WsmX86CpuCapture(Source, Snapshot, Error) and Snapshot.Valid and
    not Snapshot.PatSupported and not Snapshot.MtrrSupported and
    (Fake.MsrCalls = 0));

  ResetFake(CPUID_PAT);
  Check('reads PAT but never probes MTRRs on PAT-only CPU',
    WsmX86CpuCapture(Source, Snapshot, Error) and Snapshot.Valid and
    Snapshot.PatSupported and not Snapshot.MtrrSupported and
    (Snapshot.PatValue = DEFAULT_PAT) and (Fake.MsrCalls = 1));

  ResetFake(CPUID_MTRR);
  Fake.MtrrCapability := 0;
  Check('supports zero variable ranges without unsigned underflow',
    WsmX86CpuCapture(Source, Snapshot, Error) and Snapshot.Valid and
    Snapshot.MtrrSupported and
    (Snapshot.MtrrVariableCount = 0) and
    (Snapshot.MtrrFixedCount = 0) and (Fake.MsrCalls = 2));
end;

procedure TestFailures;
begin
  ResetFake(CPUID_PAT_MTRR);
  Source.ReadCpuid := nil;
  Check('rejects a missing CPUID reader',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMissingCpuidReader) and not Snapshot.Valid);

  ResetFake(CPUID_PAT);
  Source.ReadMsr64 := nil;
  Check('rejects a missing MSR reader when PAT is advertised',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMissingMsrReader) and not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.CpuidFailLeaf := 0;
  Check('fails closed when CPUID leaf zero fails',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceCpuidBasicMaxFailed) and not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.MaximumBasicLeaf := 0;
  Check('does not read MSRs when leaf one is unavailable',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceCpuidLeaf1Unavailable) and
    (Fake.MsrCalls = 0) and not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.CpuidFailLeaf := 1;
  Check('fails closed when CPUID leaf one fails',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceCpuidLeaf1Failed) and (Fake.MsrCalls = 0) and
    not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.CpuidFailLeaf := LongInt(WSM_X86_CPUID_LEAF_EXTENDED_MAX);
  Check('fails closed when extended CPUID maximum cannot be read',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceCpuidExtendedMaxFailed) and (Fake.MsrCalls = 0) and
    not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.PhysicalAddressBits := 53;
  Check('rejects an unsupported physical address width',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceInvalidPhysicalAddressWidth) and (Fake.MsrCalls = 0) and
    not Snapshot.Valid);

  ResetFake(CPUID_PAT_MTRR);
  Fake.MaximumExtendedLeaf := $80000007;
  Check('uses the documented 36-bit fallback when CPUID 80000008 is absent',
    WsmX86CpuCapture(Source, Snapshot, Error) and Snapshot.Valid and
    (Snapshot.PhysicalAddressBits = 36));

  ResetFake(CPUID_PAT_MTRR);
  Fake.MsrFailCall := 1;
  Check('fails closed on IA32_PAT read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xcePatMsrReadFailed) and not Snapshot.Valid and
    (Snapshot.MaximumBasicLeaf = 0) and not Snapshot.PatSupported);

  ResetFake(CPUID_MTRR);
  Fake.MsrFailCall := 1;
  Check('fails closed on MTRRCAP read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMtrrCapabilityReadFailed) and not Snapshot.Valid);

  ResetFake(CPUID_MTRR);
  Fake.MsrFailCall := 2;
  Check('fails closed on MTRR_DEF_TYPE read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMtrrDefaultTypeReadFailed) and not Snapshot.Valid);

  ResetFake(CPUID_MTRR);
  Fake.MtrrCapability := WSM_X86_MTRRCAP_FIXED_SUPPORT;
  Fake.MsrFailCall := 3;
  Check('fails closed on first fixed MTRR read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMtrrFixedReadFailed) and not Snapshot.Valid);

  ResetFake(CPUID_MTRR);
  Fake.MtrrCapability := 1;
  Fake.MsrFailCall := 3;
  Check('fails closed on variable MTRR base read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMtrrVariableBaseReadFailed) and not Snapshot.Valid);

  ResetFake(CPUID_MTRR);
  Fake.MtrrCapability := 1;
  Fake.MsrFailCall := 4;
  Check('fails closed on variable MTRR mask read failure',
    not WsmX86CpuCapture(Source, Snapshot, Error) and
    (Error = xceMtrrVariableMaskReadFailed) and not Snapshot.Valid);
end;

procedure TestMaximumVariableRanges;
begin
  ResetFake(CPUID_MTRR);
  Fake.MtrrCapability := WSM_X86_MTRR_MAX_VARIABLE_RANGES;
  Check('captures every advertised variable MTRR pair',
    WsmX86CpuCapture(Source, Snapshot, Error) and Snapshot.Valid and
    (Snapshot.MtrrVariableCount = WSM_X86_MTRR_MAX_VARIABLE_RANGES) and
    (Fake.MsrCalls = 2 + (WSM_X86_MTRR_MAX_VARIABLE_RANGES * 2)) and
    (Fake.LastMsrIndex = $3FD));
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM x86 CPUID/MTRR snapshot self-test');

  TestLiveCpuid;
  TestFullCapture;
  TestFeatureGates;
  TestFailures;
  TestMaximumVariableRanges;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_X86_CPU_SELFTEST_OK');
end.
