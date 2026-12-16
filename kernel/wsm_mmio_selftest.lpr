{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted witnesses for bounded direct-map MMIO-range proof. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_selftest;

uses wsm_dma, wsm_mmio;

const
  CR3_PHYSICAL = $1000;
  PDPT_PHYSICAL = $2000;
  PD_PHYSICAL = $3000;
  PT_PHYSICAL = $4000;
  DIRECT_MAP_OFFSET: QWord = $FFFF800000000000;
  RANGE_PHYSICAL: QWord = $00900FF0;
  RANGE_LENGTH: QWord = 64;

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record
    Pml4, Pdpt, Pd, Pt: TPageEntries;
    ReadCount, FailAtRead: LongInt;
  end;
  PFakeTables = ^TFakeTables;

var
  Fake: TFakeTables;
  Proof: TMMIORangeProof;
  Error: TMMIOProofError;
  Address: PtrUInt;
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
  Inc(F^.ReadCount);
  if (F^.FailAtRead <> 0) and
     (F^.ReadCount = F^.FailAtRead) then Exit;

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

procedure ResetFixture;
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[256] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := PD_PHYSICAL or 3;
  Fake.Pd[4] := PT_PHYSICAL or 3;
  Fake.Pt[256] := $00900000 or 3;
  Fake.Pt[257] := $00901000 or 3;
end;

procedure TestPositiveRange;
var Expected: QWord;
begin
  ResetFixture;
  Check('proves a range crossing a 4 KiB page boundary',
    WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and Proof.Valid and (Error = mmpeNone) and
      (Proof.PhysicalBase = RANGE_PHYSICAL) and
      (Proof.ByteLength = RANGE_LENGTH));
  Expected := DIRECT_MAP_OFFSET + RANGE_PHYSICAL;
  Check('records the exact direct-map virtual base',
    Proof.VirtualBase = Expected);
  Check('resolves an aligned 32-bit register wholly inside the proof',
    WsmMmioProofAddress32(Proof, 12, Address, Error) and
    (Address = PtrUInt(Expected + 12)));
end;

procedure TestRejectsBadRegisters;
begin
  Check('rejects an unaligned 32-bit register offset',
    not WsmMmioProofAddress32(Proof, 2, Address, Error) and
    (Error = mmpeBadRegisterOffset));
  Check('rejects a register extending past the proven range',
    not WsmMmioProofAddress32(Proof, RANGE_LENGTH - 2,
      Address, Error) and (Error = mmpeBadRegisterOffset));

  ResetFixture;
  Check('rejects an unaligned absolute register address',
    WsmMmioProveDirectMapRange(RANGE_PHYSICAL + 1, RANGE_LENGTH - 1,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and
    not WsmMmioProofAddress32(Proof, 0, Address, Error) and
    (Error = mmpeBadRegisterOffset));

  FillChar(Proof, SizeOf(Proof), 0);
  Check('rejects an uninitialized proof object',
    not WsmMmioProofAddress32(Proof, 0, Address, Error) and
    (Error = mmpeInvalidProof));
end;

procedure TestRejectsMissingOrInvalidMap;
begin
  ResetFixture;
  Check('rejects an absent physical-memory mapping offset',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      0, CR3_PHYSICAL, @Fake, @ReadFake, Proof, Error) and
    (Error = mmpeMissingPhysicalMap));

  Check('rejects a non-canonical physical-memory mapping offset',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      $0001000000000000, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeBadPhysicalMapOffset));

  Check('rejects an unaligned physical-memory mapping offset',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET + 1, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeBadPhysicalMapOffset));

  Check('rejects a zero-length MMIO interval',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, 0,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeInvalidLength));

  Check('rejects a missing page-table reader',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, nil,
      Proof, Error) and (Error = mmpeMissingReader));
end;

procedure TestRejectsBadRanges;
begin
  ResetFixture;
  Check('rejects physical-range arithmetic overflow',
    not WsmMmioProveDirectMapRange(High(QWord) - 3, 8,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeAddressOverflow));

  Check('rejects direct-map virtual address arithmetic overflow',
    not WsmMmioProveDirectMapRange($8000000000000000, 1,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeAddressOverflow));

  Fake.FailAtRead := 1;
  Check('reports unreadable page-table memory separately',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpePageTableRead));

  Check('rejects a range exceeding the bounded page-walk budget',
    not WsmMmioProveDirectMapRange($00900000,
      (WSM_MMIO_MAX_PROOF_PAGES + 1) * WSM_DMA_PAGE_SIZE,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeTooManyPages));

  ResetFixture;
  Fake.Pt[257] := $00B00000 or 3;
  Check('rejects a second page mapped to the wrong physical frame',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpeMappingMismatch));

  ResetFixture;
  Fake.Pt[257] := 0;
  Check('rejects a missing second-page mapping',
    not WsmMmioProveDirectMapRange(RANGE_PHYSICAL, RANGE_LENGTH,
      DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Fake, @ReadFake,
      Proof, Error) and (Error = mmpePageNotPresent));
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM K5 MMIO range-proof self-test');
  TestPositiveRange;
  TestRejectsBadRegisters;
  TestRejectsMissingOrInvalidMap;
  TestRejectsBadRanges;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_SELFTEST_OK');
end.
