{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Fail-closed Intel MTRR range resolver.

  Based on Intel SDM Vol. 3A:
  - §13.11.2: IA32_MTRR_CAP / DEF_TYPE / fixed and variable ranges
  - §13.11.4.1: fixed/variable precedence and legal variable overlaps
  - §13.5.2.2 Table 13-7: PAT/MTRR effective page-level memory type

  No register is written. This unit resolves a captured, immutable snapshot
  for one physical address. The caller must still prove the complete BAR
  range, all active virtual aliases, and stable CPU-wide MTRR state.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_x86_mtrr;

interface

uses wsm_x86_cpu, wsm_x86_pat;

const
  WSM_X86_MTRRCAP_WC = QWord($400);
  WSM_X86_MTRRCAP_SMRR = QWord($800);
  WSM_X86_MTRRCAP_ALLOWED = QWord($0DFF);
  WSM_X86_MTRR_DEF_ALLOWED = QWord($CFF);
  WSM_X86_MTRR_VALID = QWord($800);
  WSM_X86_MTRR_PHYSICAL_BASE_MASK = QWord($000FFFFFFFFFF000);
  WSM_X86_CR0_NW = QWord($20000000);
  WSM_X86_CR0_CD = QWord($40000000);
  WSM_X86_CR0_CACHE_CONTROL_MASK = WSM_X86_CR0_NW or WSM_X86_CR0_CD;

type
  TX86MtrrSource = (xmsDefault, xmsFixed, xmsVariable, xmsDisabled);

  TX86MtrrError = (
    xmeNone,
    xmeInvalidSnapshot,
    xmeMtrrUnsupported,
    xmeInvalidPhysicalAddressWidth,
    xmePhysicalAddressOutOfRange,
    xmeReservedCapabilityBits,
    xmeReservedDefaultTypeBits,
    xmeInvalidDefaultType,
    xmeWriteCombiningUnsupported,
    xmeFixedRegistersMissing,
    xmeUnexpectedFixedRegisters,
    xmeFixedTypeInvalid,
    xmeVariableRegisterCountMismatch,
    xmeVariableReservedBits,
    xmeVariableTypeInvalid,
    xmeVariableMaskNonContiguous,
    xmeVariableBaseMisaligned,
    xmeUndefinedVariableOverlap,
    xmeInvalidPatType,
    xmeCr0CachingNotNormal
  );

  TX86MtrrResolution = record
    Valid: Boolean;
    MemoryType: TX86MtrrMemoryType;
    Source: TX86MtrrSource;
    VariableMatchCount: LongWord;
  end;

function WsmX86Cr0NormalCaching(Cr0: QWord): Boolean;

function WsmX86MtrrResolve(const Snapshot: TX86CpuSnapshot;
  PhysicalAddress: QWord; out Resolution: TX86MtrrResolution;
  out Error: TX86MtrrError): Boolean;

function WsmX86ResolveEffectivePageType(const Snapshot: TX86CpuSnapshot;
  PhysicalAddress: QWord; PatType: TX86MemoryType; Cr0: QWord;
  out EffectiveType: TX86MemoryType; out Error: TX86MtrrError): Boolean;

implementation

function WsmX86Cr0NormalCaching(Cr0: QWord): Boolean;
begin
  Result := (Cr0 and WSM_X86_CR0_CACHE_CONTROL_MASK) = 0;
end;

function DecodeMtrrType(RawType: Byte; WcSupported: Boolean;
  out MemoryType: TX86MtrrMemoryType;
  out Error: TX86MtrrError): Boolean;
begin
  Error := xmeNone;
  Result := True;
  case RawType of
    0: MemoryType := xmtMtrrUC;
    1:
      begin
        MemoryType := xmtMtrrWC;
        if not WcSupported then
        begin Error := xmeWriteCombiningUnsupported; Exit(False); end;
      end;
    4: MemoryType := xmtMtrrWT;
    5: MemoryType := xmtMtrrWP;
    6: MemoryType := xmtMtrrWB;
  else
    MemoryType := xmtMtrrUC;
    Error := xmeInvalidDefaultType;
    Result := False;
  end;
end;

function ResolveFixed(const Snapshot: TX86CpuSnapshot;
  PhysicalAddress: QWord; WcSupported: Boolean;
  out MemoryType: TX86MtrrMemoryType;
  out Error: TX86MtrrError): Boolean;
var
  RegisterIndex, Slot: LongWord;
  Relative: QWord;
  RawType: Byte;
begin
  MemoryType := xmtMtrrUC;
  Error := xmeNone;
  Result := False;

  if PhysicalAddress < QWord($80000) then
  begin
    RegisterIndex := 0;
    Slot := LongWord(PhysicalAddress div QWord($10000));
  end
  else if PhysicalAddress < QWord($A0000) then
  begin
    RegisterIndex := 1;
    Slot := LongWord((PhysicalAddress - QWord($80000)) div QWord($4000));
  end
  else if PhysicalAddress < QWord($C0000) then
  begin
    RegisterIndex := 2;
    Slot := LongWord((PhysicalAddress - QWord($A0000)) div QWord($4000));
  end
  else
  begin
    Relative := PhysicalAddress - QWord($C0000);
    RegisterIndex := 3 + LongWord(Relative div QWord($8000));
    Slot := LongWord((Relative mod QWord($8000)) div QWord($1000));
  end;

  if (RegisterIndex >= WSM_X86_MTRR_FIXED_COUNT) or (Slot > 7) then
  begin Error := xmeFixedRegistersMissing; Exit; end;
  RawType := Byte((Snapshot.MtrrFixed[RegisterIndex] shr
    (Slot * 8)) and QWord($FF));
  Result := DecodeMtrrType(RawType, WcSupported, MemoryType, Error);
  if not Result and (Error = xmeInvalidDefaultType) then
    Error := xmeFixedTypeInvalid;
end;

function VariableMaskValid(MaskField: QWord;
  PhysicalAddressBits: Byte): Boolean;
var
  BitIndex: LongWord;
  SeenOne: Boolean;
begin
  { A legal variable MTRR PhysMask has zeroes in the low wildcard bits and
    then an uninterrupted run of ones through MAXPHYADDR-1. All zeroes
    describes the full physical address space and is legal. }
  SeenOne := False;
  for BitIndex := 12 to LongWord(PhysicalAddressBits) - 1 do
  begin
    if (MaskField and (QWord(1) shl BitIndex)) <> 0 then
      SeenOne := True
    else if SeenOne then
      Exit(False);
  end;
  Result := True;
end;

function VariableRangeMatches(const Snapshot: TX86CpuSnapshot;
  PairIndex: LongWord; PhysicalAddress: QWord;
  PhysicalMask: QWord; WcSupported: Boolean;
  out MemoryType: TX86MtrrMemoryType;
  out Matches: Boolean; out Error: TX86MtrrError): Boolean;
var
  BaseValue, MaskValue, BaseField, MaskField: QWord;
  BaseAllowed, MaskAllowed: QWord;
  RawType: Byte;
begin
  MemoryType := xmtMtrrUC;
  Matches := False;
  Error := xmeNone;
  Result := False;

  BaseValue := Snapshot.MtrrVariable[PairIndex].PhysicalBase;
  MaskValue := Snapshot.MtrrVariable[PairIndex].PhysicalMask;
  if (MaskValue and WSM_X86_MTRR_VALID) = 0 then
  begin Result := True; Exit; end;

  BaseAllowed := PhysicalMask or QWord($FF);
  MaskAllowed := PhysicalMask or WSM_X86_MTRR_VALID;
  if ((BaseValue and not BaseAllowed) <> 0) or
     ((MaskValue and not MaskAllowed) <> 0) then
  begin Error := xmeVariableReservedBits; Exit; end;

  RawType := Byte(BaseValue and QWord($FF));
  if not DecodeMtrrType(RawType, WcSupported, MemoryType, Error) then
  begin
    if Error = xmeInvalidDefaultType then Error := xmeVariableTypeInvalid;
    Exit;
  end;

  BaseField := BaseValue and PhysicalMask;
  MaskField := MaskValue and PhysicalMask;
  if not VariableMaskValid(MaskField, Snapshot.PhysicalAddressBits) then
  begin Error := xmeVariableMaskNonContiguous; Exit; end;

  if (BaseField and (PhysicalMask and not MaskField)) <> 0 then
  begin Error := xmeVariableBaseMisaligned; Exit; end;

  Matches := (PhysicalAddress and MaskField) = BaseField;
  Result := True;
end;

function CombineVariableOverlap(Current, Next: TX86MtrrMemoryType;
  out Combined: TX86MtrrMemoryType): Boolean;
begin
  Combined := Current;
  if Current = Next then Exit(True);
  if (Current = xmtMtrrUC) or (Next = xmtMtrrUC) then
  begin Combined := xmtMtrrUC; Exit(True); end;
  if ((Current = xmtMtrrWT) and (Next = xmtMtrrWB)) or
     ((Current = xmtMtrrWB) and (Next = xmtMtrrWT)) then
  begin Combined := xmtMtrrWT; Exit(True); end;
  Result := False;
end;

function WsmX86MtrrResolve(const Snapshot: TX86CpuSnapshot;
  PhysicalAddress: QWord; out Resolution: TX86MtrrResolution;
  out Error: TX86MtrrError): Boolean;
var
  AddressLimit, PhysicalMask, Cap, DefType: QWord;
  VariableCount, I: LongWord;
  WcSupported, MtrrEnabled, FixedSupported, FixedEnabled: Boolean;
  DefaultType, CurrentType, NextType, CombinedType: TX86MtrrMemoryType;
  PairMatches: Boolean;
begin
  FillChar(Resolution, SizeOf(Resolution), 0);
  Error := xmeNone;
  Result := False;

  if not Snapshot.Valid then
  begin Error := xmeInvalidSnapshot; Exit; end;
  if not Snapshot.MtrrSupported then
  begin Error := xmeMtrrUnsupported; Exit; end;
  if (Snapshot.PhysicalAddressBits < 36) or
     (Snapshot.PhysicalAddressBits > 52) then
  begin Error := xmeInvalidPhysicalAddressWidth; Exit; end;

  AddressLimit := QWord(1) shl Snapshot.PhysicalAddressBits;
  if PhysicalAddress >= AddressLimit then
  begin Error := xmePhysicalAddressOutOfRange; Exit; end;
  PhysicalMask := (AddressLimit - 1) and not QWord($FFF);

  Cap := Snapshot.MtrrCapability;
  DefType := Snapshot.MtrrDefaultType;
  if (Cap and not WSM_X86_MTRRCAP_ALLOWED) <> 0 then
  begin Error := xmeReservedCapabilityBits; Exit; end;
  if (DefType and not WSM_X86_MTRR_DEF_ALLOWED) <> 0 then
  begin Error := xmeReservedDefaultTypeBits; Exit; end;

  WcSupported := (Cap and WSM_X86_MTRRCAP_WC) <> 0;
  if not DecodeMtrrType(Byte(DefType and WSM_X86_MTRR_DEF_TYPE_MASK),
    WcSupported, DefaultType, Error) then
    Exit;

  VariableCount := LongWord(Cap and WSM_X86_MTRRCAP_VARIABLE_MASK);
  if VariableCount <> Snapshot.MtrrVariableCount then
  begin Error := xmeVariableRegisterCountMismatch; Exit; end;
  if VariableCount > WSM_X86_MTRR_MAX_VARIABLE_RANGES then
  begin Error := xmeVariableRegisterCountMismatch; Exit; end;

  FixedSupported := (Cap and WSM_X86_MTRRCAP_FIXED_SUPPORT) <> 0;
  if FixedSupported then
  begin
    if Snapshot.MtrrFixedCount <> WSM_X86_MTRR_FIXED_COUNT then
    begin Error := xmeFixedRegistersMissing; Exit; end;
  end
  else if Snapshot.MtrrFixedCount <> 0 then
  begin Error := xmeUnexpectedFixedRegisters; Exit; end;

  MtrrEnabled := (DefType and WSM_X86_MTRR_DEF_ENABLE) <> 0;
  if not MtrrEnabled then
  begin
    Resolution.MemoryType := xmtMtrrUC;
    Resolution.Source := xmsDisabled;
    Resolution.Valid := True;
    Result := True;
    Exit;
  end;

  FixedEnabled := (DefType and WSM_X86_MTRR_DEF_FIXED_ENABLE) <> 0;
  if FixedEnabled and not FixedSupported then
  begin Error := xmeFixedRegistersMissing; Exit; end;
  if FixedEnabled and (PhysicalAddress < QWord($100000)) then
  begin
    if not ResolveFixed(Snapshot, PhysicalAddress, WcSupported,
      Resolution.MemoryType, Error) then Exit;
    Resolution.Source := xmsFixed;
    Resolution.Valid := True;
    Result := True;
    Exit;
  end;

  Resolution.VariableMatchCount := 0;
  if VariableCount > 0 then
    for I := 0 to VariableCount - 1 do
    begin
      if not VariableRangeMatches(Snapshot, I, PhysicalAddress,
        PhysicalMask, WcSupported, NextType, PairMatches, Error) then Exit;
      if not PairMatches then Continue;

      if Resolution.VariableMatchCount = 0 then
        CurrentType := NextType
      else if not CombineVariableOverlap(CurrentType, NextType,
        CombinedType) then
      begin Error := xmeUndefinedVariableOverlap; Exit; end
      else
        CurrentType := CombinedType;
      Inc(Resolution.VariableMatchCount);
    end;

  if Resolution.VariableMatchCount = 0 then
  begin
    Resolution.MemoryType := DefaultType;
    Resolution.Source := xmsDefault;
  end
  else
  begin
    Resolution.MemoryType := CurrentType;
    Resolution.Source := xmsVariable;
  end;
  Resolution.Valid := True;
  Result := True;
end;

function WsmX86ResolveEffectivePageType(const Snapshot: TX86CpuSnapshot;
  PhysicalAddress: QWord; PatType: TX86MemoryType; Cr0: QWord;
  out EffectiveType: TX86MemoryType; out Error: TX86MtrrError): Boolean;
var
  Resolution: TX86MtrrResolution;
begin
  EffectiveType := xmtUC;
  Error := xmeNone;
  Result := False;
  if not WsmX86Cr0NormalCaching(Cr0) then
  begin Error := xmeCr0CachingNotNormal; Exit; end;
  if not WsmX86MtrrResolve(Snapshot, PhysicalAddress, Resolution, Error) then
    Exit;
  if not WsmX86CombineMemoryTypes(Resolution.MemoryType, PatType,
    EffectiveType) then
  begin Error := xmeInvalidPatType; Exit; end;
  Result := True;
end;

end.
