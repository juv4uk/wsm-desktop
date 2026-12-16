{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted adversarial checks of the bounded active-CR3 MMIO alias audit. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_alias_selftest;

uses
  wsm_dma, wsm_x86_cpu, wsm_x86_pat, wsm_x86_mtrr, wsm_mmio_alias;

const
  CR3_PHYSICAL = $1000;
  HIGH_PDPT_PHYSICAL = $2000;
  HIGH_PD_PHYSICAL = $3000;
  HIGH_PT_PHYSICAL = $4000;
  LOW_PDPT_PHYSICAL = $5000;
  LOW_PD_PHYSICAL = $6000;
  LOW_PT_PHYSICAL = $7000;
  DIRECT_MAP_BAR = $00900FF0;
  BAR_LENGTH = 32;
  PAT_UC_INDEX_7 = QWord($08) or QWord($10) or QWord($80);
  PAT_UC_LARGE_INDEX_7 = QWord($08) or QWord($10) or QWord($1000);
  DEFAULT_PAT: QWord = QWord($0007040600070406);

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record
    Tables: array[0..6] of TPageEntries;
  end;
  PFakeTables = ^TFakeTables;

var
  Fake: TFakeTables;
  FailReadAt: QWord;
  Snapshot: TX86CpuSnapshot;
  Proof: TMMIOAliasProof;
  Error: TMMIOAliasError;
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
  TableIndex, EntryIndex: LongWord;
begin
  Value := 0;
  Result := False;
  F := PFakeTables(Context);
  if F = nil then Exit;
  if (PhysicalAddress < CR3_PHYSICAL) or
     (PhysicalAddress >= CR3_PHYSICAL + QWord(7) * 4096) or
     ((PhysicalAddress and 7) <> 0) or
     ((FailReadAt <> 0) and (PhysicalAddress = FailReadAt)) then Exit;
  TableIndex := LongWord((PhysicalAddress - CR3_PHYSICAL) div 4096);
  EntryIndex := LongWord(((PhysicalAddress - CR3_PHYSICAL) mod 4096) div 8);
  Value := F^.Tables[TableIndex][EntryIndex];
  Result := True;
end;

procedure ResetSnapshot;
begin
  FailReadAt := 0;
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

procedure ResetTwoFourKAliases(FlagsA, FlagsB: QWord);
begin
  FillChar(Fake, SizeOf(Fake), 0);
  { High-half direct map and a second low-half alias in the same CR3. }
  Fake.Tables[0][256] := HIGH_PDPT_PHYSICAL or 3;
  Fake.Tables[0][0] := LOW_PDPT_PHYSICAL or 3;

  Fake.Tables[1][0] := HIGH_PD_PHYSICAL or 3;
  Fake.Tables[2][4] := HIGH_PT_PHYSICAL or 3;
  Fake.Tables[3][$100] := $00900000 or 3 or FlagsA;
  Fake.Tables[3][$101] := $00901000 or 3 or FlagsA;

  Fake.Tables[4][0] := LOW_PD_PHYSICAL or 3;
  Fake.Tables[5][4] := LOW_PT_PHYSICAL or 3;
  Fake.Tables[6][$100] := $00900000 or 3 or FlagsB;
  Fake.Tables[6][$101] := $00901000 or 3 or FlagsB;
end;

procedure TestAllAliases;
begin
  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Check('accepts two UC aliases across low and high canonical halves',
    WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaeNone) and Proof.Valid and
    (Proof.AliasPageCount = 4) and (Proof.TableVisitCount = 7));

  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, 0);
  Check('rejects a WB alias even when the direct-map alias is UC',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaeAliasNotUC) and not Proof.Valid);

  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Fake.Tables[4][0] := CR3_PHYSICAL or 3;
  Check('rejects a page-table cycle instead of recursing indefinitely',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaePageTableCycle));
end;

procedure TestLargePageAlias;
begin
  ResetSnapshot;
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Tables[0][256] := HIGH_PDPT_PHYSICAL or 3;
  Fake.Tables[1][0] := HIGH_PD_PHYSICAL or 3;
  { 2 MiB page: PAT is bit 12; PCD/PWT are bits 4/3. }
  Fake.Tables[2][4] := $00800000 or $83 or
    PAT_UC_LARGE_INDEX_7;

  Check('audits the UC selector on a 2 MiB leaf',
    WsmMmioAuditAliasesInCr3($00800FF0, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaeNone) and Proof.Valid and
    (Proof.AliasPageCount = 2));
end;

procedure TestFailClosed;
begin
  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Check('rejects absent physical page-table reader',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, nil, Snapshot, 0, Proof, Error) and
    (Error = xmaeMissingReader));

  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  FailReadAt := LOW_PDPT_PHYSICAL;
  Check('rejects an unreadable present page-table page',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaePageTableRead));

  ResetSnapshot;
  ResetTwoFourKAliases(PAT_UC_INDEX_7, PAT_UC_INDEX_7);
  Snapshot.PhysicalAddressBits := 35;
  Check('rejects unsupported physical-address width',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaeInvalidPhysicalAddressWidth));

  ResetSnapshot;
  FillChar(Fake, SizeOf(Fake), 0);
  Check('rejects a CR3 with no present BAR mapping',
    not WsmMmioAuditAliasesInCr3(DIRECT_MAP_BAR, BAR_LENGTH,
      CR3_PHYSICAL, @Fake, @ReadFake, Snapshot, 0, Proof, Error) and
    (Error = xmaeNoAliasFound));
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM active-CR3 MMIO alias audit self-test');
  TestAllAliases;
  TestLargePageAlias;
  TestFailClosed;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_ALIAS_SELFTEST_OK');
end.
