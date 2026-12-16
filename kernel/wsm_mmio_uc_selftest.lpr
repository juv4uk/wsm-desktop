{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted checks of per-page effective UC validation; no privileged ops. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_uc_selftest;

uses
  wsm_dma, wsm_mmio, wsm_x86_cpu, wsm_x86_pat,
  wsm_x86_mtrr, wsm_mmio_uc;

const
  CR3_PHYSICAL = $1000;
  PDPT_PHYSICAL = $2000;
  PD_PHYSICAL = $3000;
  PT_PHYSICAL = $4000;
  DIRECT_MAP_OFFSET: QWord = $FFFF800000000000;
  RANGE_PHYSICAL: QWord = $00900FF0;
  RANGE_LENGTH: QWord = 32;
  PAT_UC_INDEX_7 = QWord($08) or QWord($10) or QWord($80);
  DEFAULT_PAT: QWord = QWord($0007040600070406);

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record
    Pml4, Pdpt, Pd, Pt: TPageEntries;
  end;
  PFakeTables = ^TFakeTables;

var
  Fake: TFakeTables;
  Snapshot: TX86CpuSnapshot;
  Proof: TMMIORangeProof;
  Error: TX86MmioUcError;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function ReadFake(Context: Pointer; PhysicalAddress: QWord;
  out Value: QWord): Boolean; cdecl;
var
  F: PFakeTables;
  Index: LongWord;
begin
  Value := 0;
  Result := False;
  F := PFakeTables(Context);
  if F = nil then Exit;

  if (PhysicalAddress >= CR3_PHYSICAL) and
     (PhysicalAddress < CR3_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - CR3_PHYSICAL) div 8);
    Value := F^.Pml4[Index];
  end
  else if (PhysicalAddress >= PDPT_PHYSICAL) and
          (PhysicalAddress < PDPT_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PDPT_PHYSICAL) div 8);
    Value := F^.Pdpt[Index];
  end
  else if (PhysicalAddress >= PD_PHYSICAL) and
          (PhysicalAddress < PD_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PD_PHYSICAL) div 8);
    Value := F^.Pd[Index];
  end
  else if (PhysicalAddress >= PT_PHYSICAL) and
          (PhysicalAddress < PT_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PT_PHYSICAL) div 8);
    Value := F^.Pt[Index];
  end
  else Exit;
  Result := True;
end;

procedure ResetSnapshot;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Snapshot.Valid := True;
  Snapshot.PhysicalAddressBits := 36;
  Snapshot.Leaf1Edx := LongWord(1) shl WSM_X86_CPUID_PAT_EDX_BIT;
  Snapshot.PatSupported := True;
  Snapshot.PatValue := DEFAULT_PAT;
  Snapshot.MtrrSupported := True;
  Snapshot.MtrrCapability := 0;
  Snapshot.MtrrDefaultType := WSM_X86_MTRR_DEF_ENABLE or QWord(6);
  Snapshot.MtrrVariableCount := 0;
  Snapshot.MtrrFixedCount := 0;
end;

procedure Reset4K(PteFlags0, PteFlags1: QWord);
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[256] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := PD_PHYSICAL or 3;
  Fake.Pd[4] := PT_PHYSICAL or 3;
  Fake.Pt[$100] := $00900000 or 3 or PteFlags0;
  Fake.Pt[$101] := $00901000 or 3 or PteFlags1;
end;

procedure TestUcRange;
begin
  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Check('proves PAT7 UC over a direct-map range spanning two 4 KiB pages',
    WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and (Error = xmueNone) and
    Proof.Valid and (Proof.PhysicalBase = RANGE_PHYSICAL) and
    (Proof.ByteLength = RANGE_LENGTH));

  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, 0);
  Check('rejects mixed UC/WB effective type across BAR pages',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and (Error = xmueEffectiveTypeNotUC) and
    not Proof.Valid);

  ResetSnapshot;
  Reset4K(0, 0);
  Check('rejects WB direct-map alias even when MTRR default is WB',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and (Error = xmueEffectiveTypeNotUC));

  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Check('rejects CD=1 because normal PAT/MTRR type table does not apply',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, WSM_X86_CR0_CD, Proof, Error) and
    (Error = xmueMtrrResolutionFailed));
end;

procedure TestFailures;
begin
  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Snapshot.PatSupported := False;
  Check('rejects CPU without PAT support',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and (Error = xmuePatUnsupported));

  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Snapshot.Valid := False;
  Check('rejects an invalid CPU snapshot',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and
    (Error = xmueInvalidCpuSnapshot));

  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Check('rejects absent page-table reader',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, nil,
      Snapshot, 0, Proof, Error) and
    (Error = xmueDirectMapProofFailed));

  ResetSnapshot;
  Reset4K(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Fake.Pt[$101] := $00A01000 or 3 or PAT_UC_INDEX_7;
  Check('rejects a later page mapped to the wrong physical frame',
    not WsmMmioCheckEffectiveUcDirectMap(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and
    (Error = xmueDirectMapProofFailed));
end;

procedure TestLargePagePat;
begin
  ResetSnapshot;
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[256] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := PD_PHYSICAL or 3;
  { 2 MiB leaf: PAT is bit 12, PCD/PWT are bits 4/3. }
  Fake.Pd[4] := $00800000 or $83 or $1000 or $18;
  Check('reads PAT bit 12 on a 2 MiB direct-map leaf',
    WsmMmioCheckEffectiveUcDirectMap($00800FF0, 32,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Snapshot, 0, Proof, Error) and (Error = xmueNone) and Proof.Valid);
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM per-page effective UC direct-map self-test');
  TestUcRange;
  TestFailures;
  TestLargePagePat;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_UC_SELFTEST_OK');
end.
