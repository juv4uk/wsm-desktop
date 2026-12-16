{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted adversarial tests for fixed/variable MTRR and PAT resolution. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_x86_mtrr_selftest;

uses wsm_x86_cpu, wsm_x86_pat, wsm_x86_mtrr;

const
  PHYSICAL_BITS = 36;
  ADDRESS_LIMIT: QWord = QWord(1) shl PHYSICAL_BITS;
  PHYSICAL_MASK: QWord = (QWord(1) shl PHYSICAL_BITS) - 1;
  VARIABLE_SIZE: QWord = $10000;
  VARIABLE_BASE: QWord = $20000000;
  CAP_TWO_FIXED_WC: QWord = 2 or WSM_X86_MTRRCAP_FIXED_SUPPORT or
    WSM_X86_MTRRCAP_WC;
  CAP_TWO_FIXED: QWord = 2 or WSM_X86_MTRRCAP_FIXED_SUPPORT;

var
  Snapshot: TX86CpuSnapshot;
  Resolution: TX86MtrrResolution;
  Error: TX86MtrrError;
  Effective: TX86MemoryType;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function VariableMask(Size: QWord): QWord;
begin
  Result := ((QWord(1) shl PHYSICAL_BITS) - 1) and
    not (Size - 1) and not QWord($FFF);
end;

procedure SetFixedType(RegisterIndex, Slot: LongWord; MemoryType: Byte);
var Shift: LongWord;
begin
  Shift := Slot * 8;
  Snapshot.MtrrFixed[RegisterIndex] :=
    (Snapshot.MtrrFixed[RegisterIndex] and not (QWord($FF) shl Shift)) or
    (QWord(MemoryType) shl Shift);
end;

procedure ResetSnapshot;
var I: LongWord;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Snapshot.Valid := True;
  Snapshot.MtrrSupported := True;
  Snapshot.PhysicalAddressBits := PHYSICAL_BITS;
  Snapshot.MtrrCapability := CAP_TWO_FIXED_WC;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or
    WSM_X86_MTRR_DEF_FIXED_ENABLE or QWord(6);
  Snapshot.MtrrFixedCount := WSM_X86_MTRR_FIXED_COUNT;
  Snapshot.MtrrVariableCount := 2;
  for I := 0 to WSM_X86_MTRR_FIXED_COUNT - 1 do
    Snapshot.MtrrFixed[I] := QWord($0606060606060606);
  Snapshot.MtrrVariable[0].PhysicalBase := 0;
  Snapshot.MtrrVariable[0].PhysicalMask := 0;
  Snapshot.MtrrVariable[1].PhysicalBase := 0;
  Snapshot.MtrrVariable[1].PhysicalMask := 0;
end;

procedure SetVariable(Index: LongWord; Base: QWord; Size: QWord;
  MemoryType: Byte);
begin
  Snapshot.MtrrVariable[Index].PhysicalBase :=
    (Base and not QWord($FFF)) or QWord(MemoryType);
  Snapshot.MtrrVariable[Index].PhysicalMask :=
    VariableMask(Size) or WSM_X86_MTRR_VALID;
end;

procedure TestFixedRanges;
begin
  ResetSnapshot;
  SetVariable(0, $40000, VARIABLE_SIZE, 0);
  Check('fixed range overrides overlapping variable UC',
    WsmX86MtrrResolve(Snapshot, $40010, Resolution, Error) and
    (Error = xmeNone) and Resolution.Valid and
    (Resolution.Source = xmsFixed) and
    (Resolution.MemoryType = xmtMtrrWB));

  ResetSnapshot;
  SetFixedType(0, 3, 0);
  Check('maps 64 KiB fixed-range slot from FIX64K_00000',
    WsmX86MtrrResolve(Snapshot, $30000, Resolution, Error) and
    (Resolution.Source = xmsFixed) and
    (Resolution.MemoryType = xmtMtrrUC));

  ResetSnapshot;
  SetFixedType(1, 0, 1);
  Check('maps first 16 KiB slot from FIX16K_80000',
    WsmX86MtrrResolve(Snapshot, $80000, Resolution, Error) and
    (Resolution.MemoryType = xmtMtrrWC));

  ResetSnapshot;
  SetFixedType(2, 7, 4);
  Check('maps final 16 KiB slot from FIX16K_A0000',
    WsmX86MtrrResolve(Snapshot, $BC000, Resolution, Error) and
    (Resolution.MemoryType = xmtMtrrWT));

  ResetSnapshot;
  SetFixedType(10, 7, 5);
  Check('maps final 4 KiB slot at the top of the fixed range',
    WsmX86MtrrResolve(Snapshot, $FF000, Resolution, Error) and
    (Resolution.MemoryType = xmtMtrrWP));
end;

procedure TestVariableAndDefault;
begin
  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 0);
  Check('resolves one matching variable range',
    WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $1234,
      Resolution, Error) and
    (Resolution.Source = xmsVariable) and
    (Resolution.VariableMatchCount = 1) and
    (Resolution.MemoryType = xmtMtrrUC));

  Check('falls back to default outside variable ranges',
    WsmX86MtrrResolve(Snapshot, $10000000,
      Resolution, Error) and
    (Resolution.Source = xmsDefault) and
    (Resolution.MemoryType = xmtMtrrWB));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  Check('handles zero variable MTRR ranges without underflow',
    (Snapshot.MtrrCapability and WSM_X86_MTRRCAP_VARIABLE_MASK) = 2);
  Snapshot.MtrrCapability := WSM_X86_MTRRCAP_FIXED_SUPPORT or
    WSM_X86_MTRRCAP_WC;
  Snapshot.MtrrVariableCount := 0;
  Check('resolves default when variable range count is zero',
    WsmX86MtrrResolve(Snapshot, $200000, Resolution, Error) and
    (Resolution.Source = xmsDefault) and
    (Resolution.MemoryType = xmtMtrrWB));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := QWord(6);
  Check('disabled MTRRs resolve MTRR base type as UC',
    WsmX86MtrrResolve(Snapshot, $FEE00000, Resolution, Error) and
    (Resolution.Source = xmsDisabled) and
    (Resolution.MemoryType = xmtMtrrUC));
end;

procedure TestVariableOverlaps;
begin
  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  SetVariable(1, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Check('accepts identical overlapping variable types',
    WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and
    (Resolution.VariableMatchCount = 2) and
    (Resolution.MemoryType = xmtMtrrWB));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  SetVariable(1, VARIABLE_BASE, VARIABLE_SIZE, 0);
  Check('UC wins over WB for overlapping variable MTRRs',
    WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Resolution.MemoryType = xmtMtrrUC));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 4);
  SetVariable(1, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Check('WT wins over WB for overlapping variable MTRRs',
    WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Resolution.MemoryType = xmtMtrrWT));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  SetVariable(1, VARIABLE_BASE, VARIABLE_SIZE, 1);
  Check('rejects architecturally undefined WB/WC overlap',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeUndefinedVariableOverlap));
end;

procedure TestMalformedRanges;
begin
  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Snapshot.MtrrVariable[0].PhysicalMask :=
    Snapshot.MtrrVariable[0].PhysicalMask and not (QWord(1) shl 22);
  Check('rejects non-contiguous variable PhysMask',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeVariableMaskNonContiguous));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE + $1000, VARIABLE_SIZE, 6);
  Check('rejects a base not aligned to its variable range',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeVariableBaseMisaligned));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Snapshot.MtrrVariable[0].PhysicalBase :=
    Snapshot.MtrrVariable[0].PhysicalBase or QWord($100);
  Check('rejects reserved bits in variable PHYSBASE',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeVariableReservedBits));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Snapshot.MtrrVariable[0].PhysicalMask :=
    Snapshot.MtrrVariable[0].PhysicalMask or QWord(1);
  Check('rejects reserved bits in variable PHYSMASK',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeVariableReservedBits));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 2);
  Check('rejects reserved MTRR memory type encoding',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeVariableTypeInvalid));

  ResetSnapshot;
  Snapshot.MtrrCapability := CAP_TWO_FIXED;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 1);
  Check('rejects WC when MTRRCAP.WC is absent',
    not WsmX86MtrrResolve(Snapshot, VARIABLE_BASE + $20,
      Resolution, Error) and (Error = xmeWriteCombiningUnsupported));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(2);
  Check('rejects an invalid default MTRR memory type',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeInvalidDefaultType));

  ResetSnapshot;
  Snapshot.MtrrCapability := Snapshot.MtrrCapability or QWord($200);
  Check('rejects reserved MTRRCAP bits',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeReservedCapabilityBits));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := Snapshot.MtrrDefaultType or QWord($100);
  Check('rejects reserved IA32_MTRR_DEF_TYPE bits',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeReservedDefaultTypeBits));

  ResetSnapshot;
  Snapshot.MtrrVariableCount := 1;
  Check('rejects snapshot/register count disagreement',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeVariableRegisterCountMismatch));

  ResetSnapshot;
  Snapshot.MtrrFixedCount := 0;
  Check('rejects missing fixed MTRR values when FIX is advertised',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeFixedRegistersMissing));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or
    WSM_X86_MTRR_DEF_FIXED_ENABLE or QWord(6);
  Snapshot.MtrrCapability := CAP_TWO_FIXED;
  Check('rejects FE when fixed MTRRs are unsupported',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeFixedRegistersMissing));

  ResetSnapshot;
  Check('rejects physical addresses above MAXPHYADDR',
    not WsmX86MtrrResolve(Snapshot, ADDRESS_LIMIT,
      Resolution, Error) and (Error = xmePhysicalAddressOutOfRange));

  ResetSnapshot;
  Snapshot.Valid := False;
  Check('rejects invalid CPU snapshots',
    not WsmX86MtrrResolve(Snapshot, $200000,
      Resolution, Error) and (Error = xmeInvalidSnapshot));
end;

procedure TestEffectiveType;
begin
  ResetSnapshot;
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 6);
  Check('combines MTRR WB with PAT UC as effective UC',
    WsmX86ResolveEffectivePageType(Snapshot, VARIABLE_BASE + $20,
      xmtUC, 0, Effective, Error) and (Effective = xmtUC));

  ResetSnapshot;
  SetVariable(0, VARIABLE_BASE, VARIABLE_SIZE, 1);
  Check('combines MTRR WC with PAT UC- as effective WC',
    WsmX86ResolveEffectivePageType(Snapshot, VARIABLE_BASE + $20,
      xmtUCMinus, 0, Effective, Error) and (Effective = xmtWC));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(0);
  Check('combines MTRR UC with PAT WC as effective WC',
    WsmX86ResolveEffectivePageType(Snapshot, $200000,
      xmtWC, 0, Effective, Error) and (Effective = xmtWC));

  ResetSnapshot;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(4);
  Check('combines MTRR WT with PAT WB as effective WT',
    WsmX86ResolveEffectivePageType(Snapshot, $200000,
      xmtWB, 0, Effective, Error) and (Effective = xmtWT));

  Check('rejects non-normal CR0 cache state with CD set',
    not WsmX86ResolveEffectivePageType(Snapshot, $200000,
      xmtUC, WSM_X86_CR0_CD, Effective, Error) and
      (Error = xmeCr0CachingNotNormal));
  Check('rejects non-normal CR0 cache state with NW set',
    not WsmX86ResolveEffectivePageType(Snapshot, $200000,
      xmtUC, WSM_X86_CR0_NW, Effective, Error) and
      (Error = xmeCr0CachingNotNormal));

  Check('recognizes normal CR0 cache mode',
    WsmX86Cr0NormalCaching(0));
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM x86 MTRR/PAT effective type self-test');

  TestFixedRanges;
  TestVariableAndDefault;
  TestVariableOverlaps;
  TestMalformedRanges;
  TestEffectiveType;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_X86_MTRR_SELFTEST_OK');
end.
