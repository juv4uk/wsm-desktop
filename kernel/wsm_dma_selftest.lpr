{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 four-level x86-64 page-walk and DMA-contiguity falsifiers. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_dma_selftest;

uses wsm_dma;

const
  CR3_PHYSICAL=$1000;
  PDPT_PHYSICAL=$2000;
  PD_PHYSICAL=$3000;
  PT_PHYSICAL=$4000;

type
  TPageEntries=array[0..511] of QWord;
  TFakeTables=record
    Pml4,Pdpt,Pd,Pt:TPageEntries;
    ReadCount,FailAtRead,MutateAtRead:LongInt;
    MutatedValue:QWord;
  end;
  PFakeTables=^TFakeTables;

var
  Fake:TFakeTables;
  Proof:TDmaPageProof;
  Error:TDmaError;
  Physical:QWord;
  Checks,Failures:LongInt;

procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

function ReadFake(Context:Pointer; PhysicalAddress:QWord;
  out Value:QWord):Boolean; cdecl;
var F:PFakeTables; Index:LongWord;
begin
  Value:=0;
  Result:=False;
  F:=PFakeTables(Context);
  if F=nil then Exit;
  Inc(F^.ReadCount);
  if (F^.FailAtRead<>0) and (F^.ReadCount=F^.FailAtRead) then Exit;

  if (PhysicalAddress>=CR3_PHYSICAL) and
    (PhysicalAddress<CR3_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-CR3_PHYSICAL) div 8);
    Value:=F^.Pml4[Index];
  end
  else if (PhysicalAddress>=PDPT_PHYSICAL) and
    (PhysicalAddress<PDPT_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-PDPT_PHYSICAL) div 8);
    Value:=F^.Pdpt[Index];
  end
  else if (PhysicalAddress>=PD_PHYSICAL) and
    (PhysicalAddress<PD_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-PD_PHYSICAL) div 8);
    Value:=F^.Pd[Index];
  end
  else if (PhysicalAddress>=PT_PHYSICAL) and
    (PhysicalAddress<PT_PHYSICAL+4096) then
  begin
    Index:=LongWord((PhysicalAddress-PT_PHYSICAL) div 8);
    Value:=F^.Pt[Index];
    if (F^.MutateAtRead<>0) and (F^.ReadCount=F^.MutateAtRead) then
      Value:=F^.MutatedValue;
  end
  else Exit;
  Result:=True;
end;

procedure Reset4K;
begin
  FillChar(Fake,SizeOf(Fake),0);
  Fake.Pml4[0]:=PDPT_PHYSICAL or 3;
  Fake.Pdpt[0]:=PD_PHYSICAL or 3;
  Fake.Pd[0]:=PT_PHYSICAL or 3;
  Fake.Pt[2]:=$00900000 or 3;
  Fake.Pt[3]:=$00A00000 or 3;
end;

procedure Test4KPage;
begin
  Reset4K;
  Check('proves page-aligned 4 KiB DMA arena',
    WsmDmaProveSinglePage($2000,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Error=deNone) and Proof.Valid and
    (Proof.VirtualBase=$2000) and
    (Proof.PhysicalBase=$00900000) and
    (Proof.ByteLength=4096));
  Check('4 KiB arena checks both first and last translations',
    Fake.ReadCount=8);
end;

procedure TestHugePages;
begin
  Reset4K;
  Fake.Pdpt[1]:=$40000000 or $83;
  Check('translates a 1 GiB leaf and proves a contained 4 KiB page',
    WsmDmaProveSinglePage($40002000,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Proof.PhysicalBase=$40002000));

  Reset4K;
  Fake.Pd[1]:=$00800000 or $83;
  Check('translates a 2 MiB leaf and proves a contained 4 KiB page',
    WsmDmaProveSinglePage($202000,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Proof.PhysicalBase=$00802000));
end;

procedure TestFailures;
begin
  Reset4K;
  Check('rejects an unaligned virtual arena',
    not WsmDmaProveSinglePage($2001,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Error=deBadVirtualAlignment));

  Reset4K;
  Check('rejects a non-canonical virtual address',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$0001000000000000,
      @Fake,@ReadFake,Physical,Error) and (Error=deBadVirtualAddress));

  Reset4K;
  Fake.Pt[2]:=0;
  Check('rejects a non-present terminal PTE',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$2000,
      @Fake,@ReadFake,Physical,Error) and (Error=deNotPresent));

  Reset4K;
  Fake.FailAtRead:=1;
  Check('fails closed when a page-table physical read fails',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$2000,
      @Fake,@ReadFake,Physical,Error) and (Error=dePageTableRead));

  Reset4K;
  Fake.Pt[0]:=3;
  Check('rejects a DMA page mapped to physical address zero',
    not WsmDmaProveSinglePage(0,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Error=deZeroPhysicalAddress));

  Reset4K;
  Fake.MutateAtRead:=8;
  Fake.MutatedValue:=$00A00000 or 3;
  Check('rejects different physical translations at the page endpoints',
    not WsmDmaProveSinglePage($2000,CR3_PHYSICAL,@Fake,@ReadFake,Proof,Error) and
    (Error=deNonContiguous));

  Reset4K;
  Fake.Pdpt[1]:=$40000000 or $83 or $2000;
  Check('rejects reserved address bits in a 1 GiB leaf',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$40002000,
      @Fake,@ReadFake,Physical,Error) and
    (Error=deReservedLargePageBits));

  Reset4K;
  Fake.Pd[1]:=$00800000 or $83 or $2000;
  Check('rejects reserved address bits in a 2 MiB leaf',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$202000,
      @Fake,@ReadFake,Physical,Error) and
    (Error=deReservedLargePageBits));

  Reset4K;
  Fake.Pml4[0]:=PDPT_PHYSICAL or 3 or $80;
  Check('rejects a page-size bit at PML4 level',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$2000,
      @Fake,@ReadFake,Physical,Error) and
    (Error=deReservedLargePageBits));

  Reset4K;
  Check('rejects an unavailable CR3 root',
    not WsmDmaTranslateVirtual(0,$2000,@Fake,@ReadFake,Physical,Error) and
    (Error=deBadCr3));

  Reset4K;
  Check('rejects a missing physical reader',
    not WsmDmaTranslateVirtual(CR3_PHYSICAL,$2000,@Fake,nil,Physical,Error) and
    (Error=deMissingReader));

  Check('checked arithmetic accepts an exact non-overflowing sum',
    WsmDmaCheckedAdd(100,4095,Physical) and (Physical=4195));
  Check('checked arithmetic rejects unsigned overflow',
    not WsmDmaCheckedAdd(High(QWord),1,Physical) and (Physical=0));
end;

begin
  Checks:=0;
  Failures:=0;
  WriteLn('WSM K5 DMA page-walk self-test');
  Test4KPage;
  TestHugePages;
  TestFailures;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_DMA_SELFTEST_OK');
end.
