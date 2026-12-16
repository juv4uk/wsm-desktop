{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 PCI MMIO direct-map page-walk range falsifiers. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_pci_mmio_selftest;

uses wsm_pci_mmio,wsm_pci_mmio_x86_64,wsm_boot_memory_map,wsm_virtio_pci;

const
  CR3_PHYSICAL=$1000;
  PDPT_PHYSICAL=$2000;
  DIRECT_MAP_OFFSET:QWord=High(QWord)-QWord($00007FFFFFFFFFFF);
  MAX_1G_LEAF=4;

type
  TPageEntries=array[0..511] of QWord;
  TFakeTables=record
    Pml4,Pdpt:TPageEntries;
    Reads,FailAtRead:LongInt;
  end;
  PFakeTables=^TFakeTables;

var
  Fake:TFakeTables;
  Error:TPciMmioMapError;
  Physical:QWord;
  Checks,Failures:LongInt;
  X86Callback:TPCIIsMapped;
  X86Context:TPciMmioX86Context;
  InvalidMap:TWsmBootMemoryMap;

procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

function ReadFake(Context:Pointer; PhysicalAddress:QWord;
  out Value:QWord):Boolean; cdecl;
var T:PFakeTables; Index:LongWord;
begin
  Value:=0;
  Result:=False;
  if Context=nil then Exit;
  T:=PFakeTables(Context);
  Inc(T^.Reads);
  if (T^.FailAtRead<>0) and (T^.Reads=T^.FailAtRead) then Exit;
  if (PhysicalAddress>=CR3_PHYSICAL) and
    (PhysicalAddress<CR3_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-CR3_PHYSICAL) div 8);
    Value:=T^.Pml4[Index];
  end
  else if (PhysicalAddress>=PDPT_PHYSICAL) and
    (PhysicalAddress<PDPT_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-PDPT_PHYSICAL) div 8);
    Value:=T^.Pdpt[Index];
  end
  else Exit;
  Result:=True;
end;

procedure ResetMapped;
var I:LongWord;
begin
  FillChar(Fake,SizeOf(Fake),0);
  { PML4[256] -> PDPT. Four 1 GiB leaves identity-map 0..4 GiB. }
  Fake.Pml4[256]:=PDPT_PHYSICAL or 3;
  for I:=0 to MAX_1G_LEAF-1 do
    Fake.Pdpt[I]:=(QWord(I) shl 30) or $83;
end;

procedure TestSingleAndMultiPageRanges;
begin
  ResetMapped;
  Check('proves a single 4 KiB-contained BAR range',
    WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeNone));
  ResetMapped;
  Check('proves a range crossing several 4 KiB page boundaries',
    WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000FF0,$3020,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeNone));
  ResetMapped;
  Check('proves a range crossing a 1 GiB page-table leaf boundary',
    WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$BFFFFFF0,$2020,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeNone));
end;

procedure TestUnmappedAndMismatchedPages;
begin
  ResetMapped;
  Fake.Pdpt[3]:=0;
  Check('rejects a BAR range with a non-present direct-map leaf',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and
    (Error=pmmePageWalkFailed));

  ResetMapped;
  Fake.Pdpt[3]:=$80000000 or $83;
  Check('rejects a present mapping to the wrong physical frame',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and
    (Error=pmmeTranslationMismatch));

  ResetMapped;
  Fake.FailAtRead:=2;
  Check('fails closed when a page-table read is unavailable',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and
    (Error=pmmePageWalkFailed));
end;

procedure TestRangeGuards;
begin
  ResetMapped;
  Check('rejects a zero-length MMIO capability',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,0,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeZeroLength));
  Check('caps MMIO page-walk work to 16 MiB per query',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,
      WSM_PCI_MMIO_MAX_VERIFY_BYTES+1,CR3_PHYSICAL,@Fake,@ReadFake,Error) and
    (Error=pmmeRangeTooLarge));
  Check('rejects physical range overflow',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,High(QWord)-3,8,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmePhysicalOverflow));
  Check('rejects virtual direct-map addition overflow',
    not WsmPciMmioRangeIsMapped(High(QWord)-$FFF,$1000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeVirtualOverflow));
  Check('rejects an unaligned direct-map offset',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET+1,$F0000000,$100,
      CR3_PHYSICAL,@Fake,@ReadFake,Error) and (Error=pmmeBadDirectMapOffset));
  Check('rejects a missing page-table reader',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      CR3_PHYSICAL,nil,nil,Error) and (Error=pmmeMissingReader));
  Check('rejects an unavailable CR3 root',
    not WsmPciMmioRangeIsMapped(DIRECT_MAP_OFFSET,$F0000000,$100,
      0,@Fake,@ReadFake,Error) and (Error=pmmeBadCr3));
end;

procedure TestX86CallbackBinding;
begin
  X86Callback:=@WsmPciMmioX86IsMapped;
  Check('x86 MMIO verifier matches the VirtIO PCI IsMapped ABI',
    Assigned(X86Callback));
  FillChar(X86Context,SizeOf(X86Context),0);
  FillChar(InvalidMap,SizeOf(InvalidMap),0);
  Check('x86 MMIO context rejects an absent BootInfo memory map',
    not WsmPciMmioX86Init(X86Context,InvalidMap) and
    not X86Context.Valid);
end;

begin
  Checks:=0;
  Failures:=0;
  WriteLn('WSM K5 PCI MMIO direct-map self-test');
  TestSingleAndMultiPageRanges;
  TestUnmappedAndMismatchedPages;
  TestRangeGuards;
  TestX86CallbackBinding;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_PCI_MMIO_SELFTEST_OK');
end.
