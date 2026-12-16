{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Stable multi-CR3 MMIO alias audit coordinator.

  The platform provider must hold one global audit lease from BeginRead until
  EndRead returns. During the lease it must:
    * stop page-table/root-registry mutation on every online CPU;
    * rendezvous every online CPU and provide its local CR0/PAT/MTRR snapshot;
    * prevent MTRR/PAT reprogramming until the lease is released;
    * expose the complete registered CR3-root set for this kernel instance.

  This unit verifies the provider's evidence, compares memory-type state on
  every CPU, and audits every registered root. It does NOT implement APIC/IPI,
  scheduler root registration, or MTRR programming; absent a platform provider
  the operation fails closed. The callbacks are a privileged trust boundary.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_mmio_stable;

interface

uses
  wsm_dma, wsm_x86_cpu, wsm_mmio_alias;

const
  WSM_MMIO_STABLE_MAX_CPUS = 256;
  WSM_MMIO_STABLE_MAX_ROOTS = 256;

type
  TX86MmioStabilityObservation = record
    Valid: Boolean;
    Token: QWord;
    RootRegistryGeneration: QWord;
    PageTableGeneration: QWord;
    MtrrGeneration: QWord;
    OnlineCpuCount: LongWord;
    RendezvousedCpuCount: LongWord;
    RootCount: LongWord;
  end;

  { True means the global audit lease is held. False MUST leave no lease held. }
  TX86MmioStableBegin = function(Context: Pointer;
    out Observation: TX86MmioStabilityObservation): Boolean; cdecl;
  { MUST release the lease for Token even when returning False. }
  TX86MmioStableEnd = function(Context: Pointer; Token: QWord;
    out Observation: TX86MmioStabilityObservation): Boolean; cdecl;
  { Samples the indexed online CPU while the lease has all CPUs rendezvoused. }
  TX86MmioStableReadCpu = function(Context: Pointer; Token: QWord;
    CpuIndex: LongWord; out Snapshot: TX86CpuSnapshot;
    out Cr0: QWord): Boolean; cdecl;
  { Enumerates every registered root, including kernel/idle roots, under lease. }
  TX86MmioStableReadRoot = function(Context: Pointer; Token: QWord;
    RootIndex: LongWord; out Cr3: QWord): Boolean; cdecl;

  TX86MmioStabilitySource = record
    Context: Pointer;
    BeginRead: TX86MmioStableBegin;
    EndRead: TX86MmioStableEnd;
    ReadCpu: TX86MmioStableReadCpu;
    ReadRoot: TX86MmioStableReadRoot;
  end;

  TX86MmioStableError = (
    xmseNone,
    xmseMissingCallback,
    xmseMissingMemoryMap,
    xmseInvalidRange,
    xmseBeginFailed,
    xmseInvalidObservation,
    xmseCpuRendezvousIncomplete,
    xmseTooManyCpus,
    xmseTooManyRoots,
    xmseCpuStateReadFailed,
    xmseCpuMemoryStateMismatch,
    xmseRootReadFailed,
    xmseInvalidRoot,
    xmseAliasAuditFailed,
    xmseAliasCountOverflow,
    xmseNoAliasFound,
    xmseEndFailed,
    xmseGenerationChanged
  );

  TX86MmioStableProof = record
    Valid: Boolean;
    Token: QWord;
    RootRegistryGeneration: QWord;
    PageTableGeneration: QWord;
    MtrrGeneration: QWord;
    OnlineCpuCount: LongWord;
    RegisteredRootCount: LongWord;
    UniqueRootCount: LongWord;
    RootsWithAliases: LongWord;
    AliasPageCount: LongWord;
    PageTableVisitCount: LongWord;
  end;

function WsmX86MmioCpuMemoryStateEqual(const A, B: TX86CpuSnapshot;
  Cr0A, Cr0B: QWord): Boolean;

function WsmMmioAuditStableAllRoots(PhysicalBase, ByteLength: QWord;
  Context: Pointer; ReadPhysical64: TDmaReadPhysical64;
  const Source: TX86MmioStabilitySource;
  out Proof: TX86MmioStableProof;
  out Error: TX86MmioStableError): Boolean;

implementation

uses wsm_x86_pat, wsm_x86_mtrr;

function SameObservation(const A, B: TX86MmioStabilityObservation): Boolean;
begin
  Result :=
    A.Valid and B.Valid and
    (A.Token = B.Token) and
    (A.RootRegistryGeneration = B.RootRegistryGeneration) and
    (A.PageTableGeneration = B.PageTableGeneration) and
    (A.MtrrGeneration = B.MtrrGeneration) and
    (A.OnlineCpuCount = B.OnlineCpuCount) and
    (A.RendezvousedCpuCount = B.RendezvousedCpuCount) and
    (A.RootCount = B.RootCount);
end;

function ObservationValid(const O: TX86MmioStabilityObservation): Boolean;
begin
  Result := O.Valid and (O.Token <> 0) and
    (O.OnlineCpuCount > 0) and
    (O.RendezvousedCpuCount <= O.OnlineCpuCount) and
    (O.RootCount > 0) and
    ((O.RootRegistryGeneration and QWord(1)) = 0) and
    ((O.PageTableGeneration and QWord(1)) = 0) and
    ((O.MtrrGeneration and QWord(1)) = 0);
end;

function WsmX86MmioCpuMemoryStateEqual(const A, B: TX86CpuSnapshot;
  Cr0A, Cr0B: QWord): Boolean;
var
  I: LongWord;
begin
  Result := False;
  if not A.Valid or not B.Valid then Exit;
  if (A.PhysicalAddressBits <> B.PhysicalAddressBits) or
     (A.PatSupported <> B.PatSupported) or
     (A.MtrrSupported <> B.MtrrSupported) or
     (A.PatValue <> B.PatValue) or
     (A.MtrrCapability <> B.MtrrCapability) or
     (A.MtrrDefaultType <> B.MtrrDefaultType) or
     (A.MtrrFixedCount <> B.MtrrFixedCount) or
     (A.MtrrVariableCount <> B.MtrrVariableCount) then Exit;
  if not WsmX86Cr0NormalCaching(Cr0A) or
     not WsmX86Cr0NormalCaching(Cr0B) then Exit;
  if (Cr0A and WSM_X86_CR0_CACHE_CONTROL_MASK) <>
     (Cr0B and WSM_X86_CR0_CACHE_CONTROL_MASK) then Exit;

  if (A.MtrrFixedCount > WSM_X86_MTRR_FIXED_COUNT) or
     (A.MtrrVariableCount > WSM_X86_MTRR_MAX_VARIABLE_RANGES) then Exit;

  if A.MtrrFixedCount > 0 then
    for I := 0 to A.MtrrFixedCount - 1 do
      if A.MtrrFixed[I] <> B.MtrrFixed[I] then Exit;

  if A.MtrrVariableCount > 0 then
    for I := 0 to A.MtrrVariableCount - 1 do
      if (A.MtrrVariable[I].PhysicalBase <>
          B.MtrrVariable[I].PhysicalBase) or
         (A.MtrrVariable[I].PhysicalMask <>
          B.MtrrVariable[I].PhysicalMask) then Exit;

  Result := True;
end;

function WsmMmioAuditStableAllRoots(PhysicalBase, ByteLength: QWord;
  Context: Pointer; ReadPhysical64: TDmaReadPhysical64;
  const Source: TX86MmioStabilitySource;
  out Proof: TX86MmioStableProof;
  out Error: TX86MmioStableError): Boolean;
var
  BeginObservation, EndObservation: TX86MmioStabilityObservation;
  ReferenceSnapshot, CpuSnapshot: TX86CpuSnapshot;
  ReferenceCr0, CpuCr0: QWord;
  RootCr3, RootPhysical: QWord;
  SeenRoots: array[0..WSM_MMIO_STABLE_MAX_ROOTS - 1] of QWord;
  CpuIndex, RootIndex, I: LongWord;
  AliasProof: TMMIOAliasProof;
  AliasError: TMMIOAliasError;
  Acquired, EndOk, AuditOk, FoundAlias, DuplicateRoot: Boolean;
  AliasTotal, VisitTotal: QWord;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  FillChar(BeginObservation, SizeOf(BeginObservation), 0);
  FillChar(EndObservation, SizeOf(EndObservation), 0);
  FillChar(ReferenceSnapshot, SizeOf(ReferenceSnapshot), 0);
  FillChar(SeenRoots, SizeOf(SeenRoots), 0);
  ReferenceCr0 := 0;
  Error := xmseNone;
  Result := False;
  Acquired := False;
  EndOk := False;
  AuditOk := False;
  FoundAlias := False;
  AliasTotal := 0;
  VisitTotal := 0;

  if not Assigned(Source.BeginRead) or not Assigned(Source.EndRead) or
     not Assigned(Source.ReadCpu) or not Assigned(Source.ReadRoot) or
     not Assigned(ReadPhysical64) then
  begin Error := xmseMissingCallback; Exit; end;

  if not Source.BeginRead(Source.Context, BeginObservation) then
  begin Error := xmseBeginFailed; Exit; end;
  Acquired := True;

  try
    if not ObservationValid(BeginObservation) then
    begin Error := xmseInvalidObservation; Exit; end;
    if BeginObservation.OnlineCpuCount > WSM_MMIO_STABLE_MAX_CPUS then
    begin Error := xmseTooManyCpus; Exit; end;
    if BeginObservation.RootCount > WSM_MMIO_STABLE_MAX_ROOTS then
    begin Error := xmseTooManyRoots; Exit; end;

    if BeginObservation.RendezvousedCpuCount <>
       BeginObservation.OnlineCpuCount then
    begin Error := xmseCpuRendezvousIncomplete; Exit; end;

    for CpuIndex := 0 to BeginObservation.OnlineCpuCount - 1 do
    begin
      FillChar(CpuSnapshot, SizeOf(CpuSnapshot), 0);
      CpuCr0 := 0;
      if not Source.ReadCpu(Source.Context, BeginObservation.Token,
        CpuIndex, CpuSnapshot, CpuCr0) then
      begin Error := xmseCpuStateReadFailed; Exit; end;

      if CpuIndex = 0 then
      begin
        if not CpuSnapshot.Valid or
           (CpuSnapshot.PhysicalAddressBits < 36) or
           (CpuSnapshot.PhysicalAddressBits > 52) or
           not WsmX86Cr0NormalCaching(CpuCr0) then
        begin Error := xmseCpuMemoryStateMismatch; Exit; end;
        ReferenceSnapshot := CpuSnapshot;
        ReferenceCr0 := CpuCr0;
      end
      else if not WsmX86MmioCpuMemoryStateEqual(ReferenceSnapshot,
        CpuSnapshot, ReferenceCr0, CpuCr0) then
      begin Error := xmseCpuMemoryStateMismatch; Exit; end;
    end;

    for RootIndex := 0 to BeginObservation.RootCount - 1 do
    begin
      RootCr3 := 0;
      if not Source.ReadRoot(Source.Context, BeginObservation.Token,
        RootIndex, RootCr3) then
      begin Error := xmseRootReadFailed; Exit; end;

      RootPhysical := RootCr3 and WSM_DMA_PAGE_MASK;
      if (RootPhysical = 0) or
         (RootPhysical >= (QWord(1) shl ReferenceSnapshot.PhysicalAddressBits)) then
      begin Error := xmseInvalidRoot; Exit; end;

      DuplicateRoot := False;
      if Proof.UniqueRootCount > 0 then
        for I := 0 to Proof.UniqueRootCount - 1 do
          if SeenRoots[I] = RootPhysical then
          begin
            DuplicateRoot := True;
            Break;
          end;
      if DuplicateRoot then Continue;

      SeenRoots[Proof.UniqueRootCount] := RootPhysical;
      Inc(Proof.UniqueRootCount);

      if not WsmMmioAuditAliasesInCr3(PhysicalBase, ByteLength,
        RootCr3, Context, ReadPhysical64, ReferenceSnapshot,
        ReferenceCr0, AliasProof, AliasError) then
      begin
        if AliasError = xmaeNoAliasFound then Continue;
        Error := xmseAliasAuditFailed;
        Exit;
      end;

      FoundAlias := True;
      Inc(Proof.RootsWithAliases);
      AliasTotal := AliasTotal + QWord(AliasProof.AliasPageCount);
      VisitTotal := VisitTotal + QWord(AliasProof.TableVisitCount);
      if (AliasTotal > High(LongWord)) or
         (VisitTotal > High(LongWord)) then
      begin Error := xmseAliasCountOverflow; Exit; end;
    end;

    if not FoundAlias then
    begin Error := xmseNoAliasFound; Exit; end;
    AuditOk := True;
  finally
    EndOk := Source.EndRead(Source.Context, BeginObservation.Token,
      EndObservation);
    Acquired := False;
    if not AuditOk then FillChar(Proof, SizeOf(Proof), 0);
  end;

  if Acquired then
  begin Error := xmseEndFailed; Exit; end;
  if not EndOk then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := xmseEndFailed;
    Exit;
  end;

  if not SameObservation(BeginObservation, EndObservation) then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := xmseGenerationChanged;
    Exit;
  end;

  if not AuditOk then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    if Error = xmseNone then Error := xmseAliasAuditFailed;
    Exit;
  end;

  Proof.Token := BeginObservation.Token;
  Proof.RootRegistryGeneration := BeginObservation.RootRegistryGeneration;
  Proof.PageTableGeneration := BeginObservation.PageTableGeneration;
  Proof.MtrrGeneration := BeginObservation.MtrrGeneration;
  Proof.OnlineCpuCount := BeginObservation.OnlineCpuCount;
  Proof.RegisteredRootCount := BeginObservation.RootCount;
  Proof.AliasPageCount := LongWord(AliasTotal);
  Proof.PageTableVisitCount := LongWord(VisitTotal);
  Proof.Valid := True;
  Error := xmseNone;
  Result := True;
end;

end.
