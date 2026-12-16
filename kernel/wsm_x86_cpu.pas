{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Read-only x86 CPU capability and MTRR/PAT register snapshot.

  Caller must ensure that no CPU or firmware path is concurrently changing
  MTRR state while capture runs. This unit does not rendezvous other CPUs.

  This is a pure FPC policy/collection unit. All hardware access is injected
  through callbacks. Capture is fail-closed: a failed CPUID or MSR operation
  invalidates and clears the complete snapshot rather than exposing partial
  register state as a usable memory-type description.

  It records raw IA32_PAT, MTRRCAP, MTRR_DEF_TYPE, all advertised variable
  MTRR pairs, and the 11 fixed MTRR registers when supported. It deliberately
  does not calculate effective types for a physical address or grant MMIO
  access; that requires a separate range/alias/CR0 audit.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_x86_cpu;

interface

uses wsm_x86_pat;

const
  WSM_X86_CPUID_LEAF_BASIC_MAX = $00000000;
  WSM_X86_CPUID_LEAF_FEATURES = $00000001;
  WSM_X86_CPUID_LEAF_EXTENDED_MAX = $80000000;
  WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH = $80000008;
  WSM_X86_DEFAULT_PHYSICAL_ADDRESS_BITS = 36;

  WSM_X86_IA32_PAT = $00000277;
  WSM_X86_IA32_MTRRCAP = $000000FE;
  WSM_X86_IA32_MTRR_DEF_TYPE = $000002FF;
  WSM_X86_IA32_MTRR_PHYSBASE0 = $00000200;
  WSM_X86_MTRR_MAX_VARIABLE_RANGES = 255;
  WSM_X86_MTRR_FIXED_COUNT = 11;

  WSM_X86_MTRRCAP_VARIABLE_MASK = QWord($FF);
  WSM_X86_MTRRCAP_FIXED_SUPPORT = QWord($100);
  WSM_X86_MTRR_DEF_FIXED_ENABLE = QWord($400);
  WSM_X86_MTRR_DEF_ENABLE = QWord($800);
  WSM_X86_MTRR_DEF_TYPE_MASK = QWord($FF);

type
  TX86CpuidRead = function(Context: Pointer; Leaf, SubLeaf: LongWord;
    out Eax, Ebx, Ecx, Edx: LongWord): Boolean; cdecl;

  TX86MsrRead64 = function(Context: Pointer; MsrIndex: LongWord;
    out Value: QWord): Boolean; cdecl;

  TX86CpuProbeSource = record
    Context: Pointer;
    ReadCpuid: TX86CpuidRead;
    ReadMsr64: TX86MsrRead64;
  end;

  TX86MtrrVariablePair = record
    PhysicalBase: QWord;
    PhysicalMask: QWord;
  end;

  TX86CpuSnapshot = record
    Valid: Boolean;
    MaximumBasicLeaf: LongWord;
    MaximumExtendedLeaf: LongWord;
    PhysicalAddressBits: Byte;
    Leaf1Eax: LongWord;
    Leaf1Ebx: LongWord;
    Leaf1Ecx: LongWord;
    Leaf1Edx: LongWord;
    PatSupported: Boolean;
    PatValue: QWord;
    MtrrSupported: Boolean;
    MtrrCapability: QWord;
    MtrrDefaultType: QWord;
    MtrrFixedCount: LongWord;
    MtrrFixed: array[0..WSM_X86_MTRR_FIXED_COUNT - 1] of QWord;
    MtrrVariableCount: LongWord;
    MtrrVariable: array[0..WSM_X86_MTRR_MAX_VARIABLE_RANGES - 1]
      of TX86MtrrVariablePair;
  end;

  TX86CpuProbeError = (
    xceNone,
    xceMissingCpuidReader,
    xceMissingMsrReader,
    xceCpuidBasicMaxFailed,
    xceCpuidLeaf1Unavailable,
    xceCpuidLeaf1Failed,
    xceCpuidExtendedMaxFailed,
    xceCpuidPhysicalAddressWidthFailed,
    xceInvalidPhysicalAddressWidth,
    xcePatMsrReadFailed,
    xceMtrrCapabilityReadFailed,
    xceMtrrDefaultTypeReadFailed,
    xceMtrrFixedReadFailed,
    xceMtrrVariableBaseReadFailed,
    xceMtrrVariableMaskReadFailed
  );

function WsmX86CpuCapture(const Source: TX86CpuProbeSource;
  out Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;

implementation

const
  WSM_X86_MTRR_FIXED_MSRS: array[0..WSM_X86_MTRR_FIXED_COUNT - 1]
    of LongWord = (
      $00000250, { IA32_MTRR_FIX64K_00000 }
      $00000258, { IA32_MTRR_FIX16K_80000 }
      $00000259, { IA32_MTRR_FIX16K_A0000 }
      $00000268, { IA32_MTRR_FIX4K_C0000 }
      $00000269,
      $0000026A,
      $0000026B,
      $0000026C,
      $0000026D,
      $0000026E,
      $0000026F
    );

procedure FailCapture(out Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError; Failure: TX86CpuProbeError);
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Error := Failure;
end;

function ReadFixedMtrrs(const Source: TX86CpuProbeSource;
  var Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;
var
  I: LongWord;
begin
  Result := False;
  Snapshot.MtrrFixedCount := 0;
  for I := 0 to WSM_X86_MTRR_FIXED_COUNT - 1 do
  begin
    if not Source.ReadMsr64(Source.Context, WSM_X86_MTRR_FIXED_MSRS[I],
      Snapshot.MtrrFixed[I]) then
    begin
      Error := xceMtrrFixedReadFailed;
      Exit;
    end;
    Inc(Snapshot.MtrrFixedCount);
  end;
  Result := True;
end;

function ReadVariableMtrrs(const Source: TX86CpuProbeSource;
  var Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;
var
  I, BaseMsr, VariableCount: LongWord;
begin
  Result := False;
  Snapshot.MtrrVariableCount := 0;
  VariableCount := LongWord(Snapshot.MtrrCapability and
    WSM_X86_MTRRCAP_VARIABLE_MASK);

  { MTRRCAP.VCNT is an 8-bit count, so this loop is bounded to 255 pairs. }
  if VariableCount = 0 then Exit(True);
  for I := 0 to VariableCount - 1 do
  begin
    BaseMsr := WSM_X86_IA32_MTRR_PHYSBASE0 + (I * 2);
    if not Source.ReadMsr64(Source.Context, BaseMsr,
      Snapshot.MtrrVariable[I].PhysicalBase) then
    begin
      Error := xceMtrrVariableBaseReadFailed;
      Exit;
    end;
    if not Source.ReadMsr64(Source.Context, BaseMsr + 1,
      Snapshot.MtrrVariable[I].PhysicalMask) then
    begin
      Error := xceMtrrVariableMaskReadFailed;
      Exit;
    end;
    Inc(Snapshot.MtrrVariableCount);
  end;
  Result := True;
end;

function WsmX86CpuCapture(const Source: TX86CpuProbeSource;
  out Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;
var
  Eax, Ebx, Ecx, Edx: LongWord;
  FixedSupported: Boolean;
  ExtendedMaxEax, PhysicalWidthEax: LongWord;
  Failure: TX86CpuProbeError;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Error := xceNone;
  Result := False;

  if not Assigned(Source.ReadCpuid) then
  begin FailCapture(Snapshot, Error, xceMissingCpuidReader); Exit; end;

  if not Source.ReadCpuid(Source.Context, WSM_X86_CPUID_LEAF_BASIC_MAX,
    0, Eax, Ebx, Ecx, Edx) then
  begin FailCapture(Snapshot, Error, xceCpuidBasicMaxFailed); Exit; end;
  Snapshot.MaximumBasicLeaf := Eax;
  if Snapshot.MaximumBasicLeaf < WSM_X86_CPUID_LEAF_FEATURES then
  begin FailCapture(Snapshot, Error, xceCpuidLeaf1Unavailable); Exit; end;

  if not Source.ReadCpuid(Source.Context, WSM_X86_CPUID_LEAF_FEATURES,
    0, Eax, Ebx, Ecx, Edx) then
  begin FailCapture(Snapshot, Error, xceCpuidLeaf1Failed); Exit; end;
  Snapshot.Leaf1Eax := Eax;
  Snapshot.Leaf1Ebx := Ebx;
  Snapshot.Leaf1Ecx := Ecx;
  Snapshot.Leaf1Edx := Edx;

  Snapshot.Leaf1Edx := Edx;

  { CPUID 80000008 reports MAXPHYADDR. If unavailable, Intel SDM permits
    the architectural 36-bit fallback for MTRR PhysMask decoding. }
  if not Source.ReadCpuid(Source.Context, WSM_X86_CPUID_LEAF_EXTENDED_MAX,
    0, ExtendedMaxEax, Ebx, Ecx, Edx) then
  begin FailCapture(Snapshot, Error, xceCpuidExtendedMaxFailed); Exit; end;
  Snapshot.MaximumExtendedLeaf := ExtendedMaxEax;
  if Snapshot.MaximumExtendedLeaf >= WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH then
  begin
    if not Source.ReadCpuid(Source.Context,
      WSM_X86_CPUID_LEAF_PHYSICAL_WIDTH, 0,
      PhysicalWidthEax, Ebx, Ecx, Edx) then
    begin FailCapture(Snapshot, Error,
      xceCpuidPhysicalAddressWidthFailed); Exit; end;
    if ((PhysicalWidthEax and LongWord($FF)) < LongWord(36)) or
       ((PhysicalWidthEax and LongWord($FF)) > LongWord(52)) then
    begin FailCapture(Snapshot, Error,
      xceInvalidPhysicalAddressWidth); Exit; end;
    Snapshot.PhysicalAddressBits := Byte(PhysicalWidthEax and $FF);
  end
  else
    Snapshot.PhysicalAddressBits := WSM_X86_DEFAULT_PHYSICAL_ADDRESS_BITS;

  Snapshot.PatSupported := WsmX86PatSupported(Snapshot.Leaf1Edx);
  Snapshot.MtrrSupported := WsmX86MtrrSupported(Snapshot.Leaf1Edx);

  if Snapshot.PatSupported or Snapshot.MtrrSupported then
    if not Assigned(Source.ReadMsr64) then
    begin FailCapture(Snapshot, Error, xceMissingMsrReader); Exit; end;

  if Snapshot.PatSupported then
    if not Source.ReadMsr64(Source.Context, WSM_X86_IA32_PAT,
      Snapshot.PatValue) then
    begin FailCapture(Snapshot, Error, xcePatMsrReadFailed); Exit; end;

  if Snapshot.MtrrSupported then
  begin
    if not Source.ReadMsr64(Source.Context, WSM_X86_IA32_MTRRCAP,
      Snapshot.MtrrCapability) then
    begin FailCapture(Snapshot, Error, xceMtrrCapabilityReadFailed); Exit; end;

    if not Source.ReadMsr64(Source.Context, WSM_X86_IA32_MTRR_DEF_TYPE,
      Snapshot.MtrrDefaultType) then
    begin FailCapture(Snapshot, Error, xceMtrrDefaultTypeReadFailed); Exit; end;

    FixedSupported := (Snapshot.MtrrCapability and
      WSM_X86_MTRRCAP_FIXED_SUPPORT) <> 0;
    if FixedSupported then
      if not ReadFixedMtrrs(Source, Snapshot, Error) then
      begin
        Failure := Error;
        FailCapture(Snapshot, Error, Failure);
        Exit;
      end;

    if not ReadVariableMtrrs(Source, Snapshot, Error) then
    begin
      Failure := Error;
      FailCapture(Snapshot, Error, Failure);
      Exit;
    end;
  end;

  Snapshot.Valid := True;
  Error := xceNone;
  Result := True;
end;

end.
