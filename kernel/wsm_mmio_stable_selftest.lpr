{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted tests for fail-closed multi-CPU, multi-CR3 MMIO stability audits. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_stable_selftest;

uses
  wsm_dma, wsm_x86_cpu, wsm_x86_pat, wsm_x86_mtrr,
  wsm_mmio_alias, wsm_mmio_stable;

const
  FIRST_TABLE_PHYSICAL = $1000;
  TABLE_COUNT = 8;
  TABLE_BYTES = 4096;
  SECOND_ROOT_CR3 = $5000;
  BAR_PHYSICAL = $00900FF0;
  BAR_LENGTH = 32;
  PAT_UC_INDEX_7 = QWord($08) or QWord($10) or QWord($80);
  DEFAULT_PAT: QWord = QWord($0007040600070406);

type
  TPageEntries = array[0..511] of QWord;
  TPageTables = array[0..TABLE_COUNT - 1] of TPageEntries;
  TFakeState = record
    Tables: TPageTables;
    BeginObservation: TX86MmioStabilityObservation;
    EndObservation: TX86MmioStabilityObservation;
    CpuSnapshots: array[0..1] of TX86CpuSnapshot;
    CpuCr0: array[0..1] of QWord;
    Roots: array[0..1] of QWord;
    FailBegin: Boolean;
    FailEnd: Boolean;
    FailCpuIndex: LongInt;
    FailRootIndex: LongInt;
    ChangeGenerationAtEnd: Boolean;
    BeginCalls: LongWord;
    EndCalls: LongWord;
    Released: Boolean;
  end;
  PFakeState = ^TFakeState;

var
  Fake: TFakeState;
  Source: TX86MmioStabilitySource;
  Proof: TX86MmioStableProof;
  Error: TX86MmioStableError;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function ReadFakePhysical(Context: Pointer; PhysicalAddress: QWord;
  out Value: QWord): Boolean; cdecl;
var
  F: PFakeState;
  TableIndex, EntryIndex: LongWord;
begin
  Value := 0;
  Result := False;
  F := PFakeState(Context);
  if F = nil then Exit;
  if (PhysicalAddress < FIRST_TABLE_PHYSICAL) or
     (PhysicalAddress >= FIRST_TABLE_PHYSICAL +
       QWord(TABLE_COUNT) * TABLE_BYTES) or
     ((PhysicalAddress and QWord(7)) <> 0) then Exit;
  TableIndex := LongWord((PhysicalAddress - FIRST_TABLE_PHYSICAL) div
    TABLE_BYTES);
  EntryIndex := LongWord(((PhysicalAddress - FIRST_TABLE_PHYSICAL) mod
    TABLE_BYTES) div 8);
  Value := F^.Tables[TableIndex][EntryIndex];
  Result := True;
end;

function BeginRead(Context: Pointer;
  out Observation: TX86MmioStabilityObservation): Boolean; cdecl;
var F: PFakeState;
begin
  FillChar(Observation, SizeOf(Observation), 0);
  Result := False;
  F := PFakeState(Context);
  if F = nil then Exit;
  Inc(F^.BeginCalls);
  if F^.FailBegin then Exit;
  Observation := F^.BeginObservation;
  F^.Released := False;
  Result := True;
end;

function EndRead(Context: Pointer; Token: QWord;
  out Observation: TX86MmioStabilityObservation): Boolean; cdecl;
var F: PFakeState;
begin
  FillChar(Observation, SizeOf(Observation), 0);
  Result := False;
  F := PFakeState(Context);
  if F = nil then Exit;
  Inc(F^.EndCalls);
  Observation := F^.EndObservation;
  if F^.ChangeGenerationAtEnd then
    Inc(Observation.PageTableGeneration, 2);
  F^.Released := True;
  Result := (Token = F^.BeginObservation.Token) and not F^.FailEnd;
end;

function ReadCpu(Context: Pointer; Token: QWord; CpuIndex: LongWord;
  out Snapshot: TX86CpuSnapshot; out Cr0: QWord): Boolean; cdecl;
var F: PFakeState;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Cr0 := 0;
  Result := False;
  F := PFakeState(Context);
  if F = nil then Exit;
  if (Token <> F^.BeginObservation.Token) or (CpuIndex > 1) or
     (LongInt(CpuIndex) = F^.FailCpuIndex) then Exit;
  Snapshot := F^.CpuSnapshots[CpuIndex];
  Cr0 := F^.CpuCr0[CpuIndex];
  Result := True;
end;

function ReadRoot(Context: Pointer; Token: QWord; RootIndex: LongWord;
  out Cr3: QWord): Boolean; cdecl;
var F: PFakeState;
begin
  Cr3 := 0;
  Result := False;
  F := PFakeState(Context);
  if F = nil then Exit;
  if (Token <> F^.BeginObservation.Token) or (RootIndex > 1) or
     (LongInt(RootIndex) = F^.FailRootIndex) then Exit;
  Cr3 := F^.Roots[RootIndex];
  Result := True;
end;

procedure ResetCpuSnapshot(Index: LongWord);
begin
  FillChar(Fake.CpuSnapshots[Index], SizeOf(TX86CpuSnapshot), 0);
  Fake.CpuSnapshots[Index].Valid := True;
  Fake.CpuSnapshots[Index].PhysicalAddressBits := 36;
  Fake.CpuSnapshots[Index].Leaf1Edx :=
    (LongWord(1) shl WSM_X86_CPUID_PAT_EDX_BIT) or
    (LongWord(1) shl WSM_X86_CPUID_MTRR_EDX_BIT);
  Fake.CpuSnapshots[Index].PatSupported := True;
  Fake.CpuSnapshots[Index].PatValue := DEFAULT_PAT;
  Fake.CpuSnapshots[Index].MtrrSupported := True;
  Fake.CpuSnapshots[Index].MtrrCapability := 0;
  Fake.CpuSnapshots[Index].MtrrDefaultType :=
    WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  Fake.CpuSnapshots[Index].MtrrVariableCount := 0;
  Fake.CpuSnapshots[Index].MtrrFixedCount := 0;
  Fake.CpuCr0[Index] := 0;
end;

procedure SetRootTables(RootIndex: LongWord; Flags: QWord);
var
  Base, PdptIndex, PdIndex, PtIndex: LongWord;
begin
  Base := RootIndex * 4;
  PdptIndex := Base + 1;
  PdIndex := Base + 2;
  PtIndex := Base + 3;
  Fake.Tables[Base][256] :=
    (FIRST_TABLE_PHYSICAL + QWord(PdptIndex) * TABLE_BYTES) or 3;
  Fake.Tables[PdptIndex][0] :=
    (FIRST_TABLE_PHYSICAL + QWord(PdIndex) * TABLE_BYTES) or 3;
  Fake.Tables[PdIndex][4] :=
    (FIRST_TABLE_PHYSICAL + QWord(PtIndex) * TABLE_BYTES) or 3;
  Fake.Tables[PtIndex][$100] := $00900000 or 3 or Flags;
  Fake.Tables[PtIndex][$101] := $00901000 or 3 or Flags;
end;

procedure ResetAll;
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.BeginObservation.Valid := True;
  Fake.BeginObservation.Token := 99;
  Fake.BeginObservation.RootRegistryGeneration := 2;
  Fake.BeginObservation.PageTableGeneration := 4;
  Fake.BeginObservation.MtrrGeneration := 6;
  Fake.BeginObservation.OnlineCpuCount := 2;
  Fake.BeginObservation.RendezvousedCpuCount := 2;
  Fake.BeginObservation.RootCount := 2;
  Fake.EndObservation := Fake.BeginObservation;

  Fake.FailCpuIndex := -1;
  Fake.FailRootIndex := -1;
  Fake.Roots[0] := FIRST_TABLE_PHYSICAL;
  Fake.Roots[1] := SECOND_ROOT_CR3;
  ResetCpuSnapshot(0);
  ResetCpuSnapshot(1);
  SetRootTables(0, PAT_UC_INDEX_7);
  SetRootTables(1, PAT_UC_INDEX_7);

  Source.Context := @Fake;
  Source.BeginRead := @BeginRead;
  Source.EndRead := @EndRead;
  Source.ReadCpu := @ReadCpu;
  Source.ReadRoot := @ReadRoot;
end;

procedure TestSuccessfulAudit;
begin
  ResetAll;
  Check('audits every root after all CPUs rendezvous with identical MTRR/PAT',
    WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseNone) and Proof.Valid and
    (Proof.OnlineCpuCount = 2) and
    (Proof.RegisteredRootCount = 2) and
    (Proof.UniqueRootCount = 2) and
    (Proof.RootsWithAliases = 2) and
    (Proof.AliasPageCount = 4) and Fake.Released and
    (Fake.BeginCalls = 1) and (Fake.EndCalls = 1));
end;

procedure TestSecondRootConflict;
begin
  ResetAll;
  SetRootTables(1, 0);
  Check('rejects WB alias present only in the second CR3 root',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseAliasAuditFailed) and not Proof.Valid and Fake.Released);
end;

procedure TestCpuRendezvous;
begin
  ResetAll;
  Fake.BeginObservation.RendezvousedCpuCount := 1;
  Check('rejects incomplete CPU rendezvous and still releases the lease',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseCpuRendezvousIncomplete) and Fake.Released);
end;

procedure TestCpuStateMismatch;
begin
  ResetAll;
  Fake.CpuSnapshots[1].PatValue := Fake.CpuSnapshots[1].PatValue xor
    QWord($100);
  Check('rejects PAT disagreement between online CPUs',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseCpuMemoryStateMismatch) and Fake.Released);

  ResetAll;
  Fake.CpuSnapshots[1].MtrrDefaultType :=
    Fake.CpuSnapshots[1].MtrrDefaultType xor QWord(1);
  Check('rejects MTRR disagreement between online CPUs',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseCpuMemoryStateMismatch) and Fake.Released);

  ResetAll;
  Fake.CpuCr0[1] := WSM_X86_CR0_CD;
  Check('rejects non-normal CR0 cache mode on a secondary CPU',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseCpuMemoryStateMismatch) and Fake.Released);
end;

procedure TestGenerationAndCallbacks;
begin
  ResetAll;
  Fake.ChangeGenerationAtEnd := True;
  Check('rejects page-table generation change during the audit',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseGenerationChanged) and not Proof.Valid and Fake.Released);

  ResetAll;
  Fake.FailRootIndex := 1;
  Check('releases the global lease after root enumeration failure',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseRootReadFailed) and Fake.Released);

  ResetAll;
  Fake.FailCpuIndex := 1;
  Check('releases the global lease after CPU-state read failure',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseCpuStateReadFailed) and Fake.Released);

  ResetAll;
  Fake.FailEnd := True;
  Check('rejects provider failure while releasing the global lease',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseEndFailed) and Fake.Released);

  ResetAll;
  Fake.FailBegin := True;
  Check('does not call EndRead when BeginRead failed',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseBeginFailed) and (Fake.EndCalls = 0));
end;

procedure TestRootAndRangeCases;
var EmptySource: TX86MmioStabilitySource;
begin
  ResetAll;
  Fake.BeginObservation.RootCount := 0;
  Check('rejects an empty address-space root registry',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseInvalidObservation) and Fake.Released);

  ResetAll;
  Fake.BeginObservation.MtrrGeneration := 7;
  Check('rejects an odd MTRR seqlock generation',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseInvalidObservation) and Fake.Released);

  ResetAll;
  Fake.BeginObservation.OnlineCpuCount := WSM_MMIO_STABLE_MAX_CPUS + 1;
  Fake.BeginObservation.RendezvousedCpuCount := WSM_MMIO_STABLE_MAX_CPUS + 1;
  Check('rejects an unbounded online CPU inventory',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseTooManyCpus) and Fake.Released);

  ResetAll;
  Fake.BeginObservation.RootCount := WSM_MMIO_STABLE_MAX_ROOTS + 1;
  Check('rejects an unbounded CR3 root registry',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseTooManyRoots) and Fake.Released);

  ResetAll;
  Inc(Fake.EndObservation.MtrrGeneration, 2);
  Check('rejects MTRR generation change during the audit',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseGenerationChanged) and not Proof.Valid and Fake.Released);

  ResetAll;
  Inc(Fake.EndObservation.RootRegistryGeneration, 2);
  Check('rejects root-registry generation change during the audit',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseGenerationChanged) and not Proof.Valid and Fake.Released);

  ResetAll;
  Fake.Roots[1] := Fake.Roots[0]; { Duplicate CR3 roots, possibly different PCIDs. }
  Check('deduplicates roots sharing the same page-table physical address',
    WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseNone) and (Proof.UniqueRootCount = 1) and
    (Proof.RegisteredRootCount = 2) and (Proof.AliasPageCount = 2));

  ResetAll;
  EmptySource := Source;
  EmptySource.ReadCpu := nil;
  Check('rejects a missing per-CPU state provider',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, EmptySource, Proof, Error) and
    (Error = xmseMissingCallback));

  ResetAll;
  Check('rejects a missing physical page-table reader',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      nil, Source, Proof, Error) and
    (Error = xmseMissingCallback));

  ResetAll;
  FillChar(Fake.Tables[0], SizeOf(Fake.Tables[0]), 0);
  FillChar(Fake.Tables[1], SizeOf(Fake.Tables[1]), 0);
  FillChar(Fake.Tables[2], SizeOf(Fake.Tables[2]), 0);
  FillChar(Fake.Tables[3], SizeOf(Fake.Tables[3]), 0);
  FillChar(Fake.Tables[4], SizeOf(Fake.Tables[4]), 0);
  FillChar(Fake.Tables[5], SizeOf(Fake.Tables[5]), 0);
  FillChar(Fake.Tables[6], SizeOf(Fake.Tables[6]), 0);
  FillChar(Fake.Tables[7], SizeOf(Fake.Tables[7]), 0);
  Check('rejects a complete root set with no MMIO alias in any address space',
    not WsmMmioAuditStableAllRoots(BAR_PHYSICAL, BAR_LENGTH, @Fake,
      @ReadFakePhysical, Source, Proof, Error) and
    (Error = xmseNoAliasFound) and Fake.Released);
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM stable multi-CPU/multi-CR3 MMIO audit self-test');
  TestSuccessfulAudit;
  TestSecondRootConflict;
  TestCpuRendezvous;
  TestCpuStateMismatch;
  TestGenerationAndCallbacks;
  TestRootAndRangeCases;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_STABLE_SELFTEST_OK');
end.
