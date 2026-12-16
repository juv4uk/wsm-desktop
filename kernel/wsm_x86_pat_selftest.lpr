{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted witnesses for IA32_PAT decoding and page-table leaf selection. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_x86_pat_selftest;

uses wsm_dma, wsm_x86_pat;

const
  CR3_PHYSICAL = $1000;
  PDPT_PHYSICAL = $2000;
  PD_PHYSICAL = $3000;
  PT_PHYSICAL = $4000;
  CPUID_PAT = LongWord(1) shl WSM_X86_CPUID_PAT_EDX_BIT;
  DEFAULT_PAT: QWord = QWord($0007040600070406);

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record
    Pml4, Pdpt, Pd, Pt: TPageEntries;
  end;
  PFakeTables = ^TFakeTables;

var
  Fake: TFakeTables;
  Pat: TX86PatTable;
  Mapping: TDmaPageMapping;
  Error: TX86PatError;
  DmaError: TDmaError;
  Index: Byte;
  IsUC: Boolean;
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
  I: LongWord;
begin
  Value := 0;
  Result := False;
  F := PFakeTables(Context);
  if F = nil then Exit;

  if (PhysicalAddress >= CR3_PHYSICAL) and
     (PhysicalAddress < CR3_PHYSICAL + 4096) then
  begin
    I := LongWord((PhysicalAddress - CR3_PHYSICAL) div 8);
    Value := F^.Pml4[I];
  end
  else if (PhysicalAddress >= PDPT_PHYSICAL) and
          (PhysicalAddress < PDPT_PHYSICAL + 4096) then
  begin
    I := LongWord((PhysicalAddress - PDPT_PHYSICAL) div 8);
    Value := F^.Pdpt[I];
  end
  else if (PhysicalAddress >= PD_PHYSICAL) and
          (PhysicalAddress < PD_PHYSICAL + 4096) then
  begin
    I := LongWord((PhysicalAddress - PD_PHYSICAL) div 8);
    Value := F^.Pd[I];
  end
  else if (PhysicalAddress >= PT_PHYSICAL) and
          (PhysicalAddress < PT_PHYSICAL + 4096) then
  begin
    I := LongWord((PhysicalAddress - PT_PHYSICAL) div 8);
    Value := F^.Pt[I];
  end
  else Exit;
  Result := True;
end;

procedure Reset4K(LeafFlags: QWord);
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[0] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := PD_PHYSICAL or 3;
  Fake.Pd[0] := PT_PHYSICAL or 3;
  Fake.Pt[1] := $00900000 or 3 or LeafFlags;
end;

procedure TestPatDecode;
begin
  Check('recognizes CPUID.01H:EDX.MTRR',
    WsmX86MtrrSupported(CPUID_PAT or (LongWord(1) shl
      WSM_X86_CPUID_MTRR_EDX_BIT)));
  Check('rejects CPU without MTRR support',
    not WsmX86MtrrSupported(CPUID_PAT));
  Check('recognizes CPUID.01H:EDX.PAT', WsmX86PatSupported(CPUID_PAT));
  Check('rejects CPU without PAT support',
    not WsmX86PatDecode(0, DEFAULT_PAT, Pat, Error) and
    (Error = xpeUnsupported));

  Check('decodes all eight default PAT entries',
    WsmX86PatDecode(CPUID_PAT, DEFAULT_PAT, Pat, Error) and Pat.Valid and
    (Pat.Entry(0) = xmtWB) and (Pat.Entry(1) = xmtWT) and
    (Pat.Entry(2) = xmtUCMinus) and (Pat.Entry(3) = xmtUC) and
    (Pat.Entry(4) = xmtWB) and (Pat.Entry(5) = xmtWT) and
    (Pat.Entry(6) = xmtUCMinus) and (Pat.Entry(7) = xmtUC));

  Check('rejects reserved high bits in a PAT byte',
    not WsmX86PatDecode(CPUID_PAT, DEFAULT_PAT or QWord($80),
      Pat, Error) and (Error = xpeReservedPatBits));

  Check('rejects reserved PAT memory type encoding 2',
    not WsmX86PatDecode(CPUID_PAT,
      (DEFAULT_PAT and not QWord($FF)) or QWord(2), Pat, Error) and
    (Error = xpeReservedMemoryType));

  Check('rejects reserved PAT memory type encoding 3',
    not WsmX86PatDecode(CPUID_PAT,
      (DEFAULT_PAT and not QWord($FF)) or QWord(3), Pat, Error) and
    (Error = xpeReservedMemoryType));
end;

procedure Test4KSelector;
begin
  Reset4K(QWord($08) or QWord($10) or QWord($80));
  Check('walks a 4 KiB PTE and preserves its leaf entry',
    WsmDmaInspectVirtual(CR3_PHYSICAL, $1000, @Fake, @ReadFake,
      Mapping, DmaError) and Mapping.Valid and
    (Mapping.PageSize = dps4K) and
    (Mapping.PhysicalAddress = $00900000));
  Check('extracts PAT index 7 from 4 KiB PAT/PCD/PWT bits',
    WsmX86PatIndexFromLeaf(Mapping, Index, Error) and (Index = 7));
  Check('recognizes selected PAT7 as UC',
    WsmX86PatLeafSelectsUC(Pat, Mapping, Index, Error) and (Index = 7));

  Reset4K(0);
  Check('recognizes PAT0 WB as not an explicit UC selection',
    WsmDmaInspectVirtual(CR3_PHYSICAL, $1000, @Fake, @ReadFake,
      Mapping, DmaError) and
    not WsmX86PatLeafSelectsUC(Pat, Mapping, Index, Error) and
    (Error = xpeNone) and (Index = 0));
end;

procedure TestLargePageSelectors;
begin
  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[0] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := $40000000 or $83 or $1000;
  Check('walks a 1 GiB leaf and recognizes large-page PAT bit 12',
    WsmDmaInspectVirtual(CR3_PHYSICAL, $2000, @Fake, @ReadFake,
      Mapping, DmaError) and Mapping.Valid and
    (Mapping.PageSize = dps1G) and
    WsmX86PatIndexFromLeaf(Mapping, Index, Error) and (Index = 4));

  FillChar(Fake, SizeOf(Fake), 0);
  Fake.Pml4[0] := PDPT_PHYSICAL or 3;
  Fake.Pdpt[0] := PD_PHYSICAL or 3;
  Fake.Pd[0] := $00800000 or $83 or $1000;
  Check('walks a 2 MiB leaf and recognizes large-page PAT bit 12',
    WsmDmaInspectVirtual(CR3_PHYSICAL, $2000, @Fake, @ReadFake,
      Mapping, DmaError) and Mapping.Valid and
    (Mapping.PageSize = dps2M) and
    WsmX86PatIndexFromLeaf(Mapping, Index, Error) and (Index = 4));
end;

procedure TestEffectiveType;
begin
  Check('PAT UC is effective UC with MTRR enabled and WB range',
    WsmX86EffectiveMemoryTypeIsUC(xmtUC, True, True, xmtMtrrWB,
      IsUC, Error) and IsUC);
  Check('PAT UC- plus MTRR UC is effective UC',
    WsmX86EffectiveMemoryTypeIsUC(xmtUCMinus, True, True, xmtMtrrUC,
      IsUC, Error) and IsUC);
  Check('MTRR UC overrides PAT WB',
    WsmX86EffectiveMemoryTypeIsUC(xmtWB, True, True, xmtMtrrUC,
      IsUC, Error) and IsUC);
  Check('disabled MTRRs produce UC',
    WsmX86EffectiveMemoryTypeIsUC(xmtWB, True, False, xmtMtrrWB,
      IsUC, Error) and IsUC);
  Check('PAT WB with MTRR WB is not UC',
    WsmX86EffectiveMemoryTypeIsUC(xmtWB, True, True, xmtMtrrWB,
      IsUC, Error) and not IsUC);
  Check('PAT UC- with MTRR WB resolves to UC',
    WsmX86EffectiveMemoryTypeIsUC(xmtUCMinus, True, True, xmtMtrrWB,
      IsUC, Error) and IsUC);
  Check('PAT WC with MTRR UC resolves to WC by Table 13-7',
    WsmX86EffectiveMemoryTypeIsUC(xmtWC, True, True, xmtMtrrUC,
      IsUC, Error) and not IsUC);
  Check('PAT UC- with MTRR WC resolves to WC',
    WsmX86EffectiveMemoryTypeIsUC(xmtUCMinus, True, True, xmtMtrrWC,
      IsUC, Error) and not IsUC);

  Check('rejects effective-type resolution when MTRRs are unsupported',
    not WsmX86EffectiveMemoryTypeIsUC(xmtWB, False, False, xmtMtrrWB,
      IsUC, Error) and (Error = xpeMtrrUnsupported));
end;

begin
  Checks := 0;
  Failures := 0;
  Check('loads the default PAT fixture',
    WsmX86PatDecode(CPUID_PAT, DEFAULT_PAT, Pat, Error));

  TestPatDecode;
  { Restore a valid decoded table after negative decoder cases. }
  Check('restores a valid PAT after negative decoder cases',
    WsmX86PatDecode(CPUID_PAT, DEFAULT_PAT, Pat, Error));
  Test4KSelector;
  TestLargePageSelectors;
  TestEffectiveType;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_X86_PAT_SELFTEST_OK');
end.
