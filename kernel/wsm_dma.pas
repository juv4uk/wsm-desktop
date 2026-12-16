{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5 x86-64 four-level page-table walker and single-page DMA proof.

  This unit is pure FPC logic. It never reads CR3 and never dereferences
  physical memory directly: page-table entries are supplied by a platform
  reader callback. The x86 adapter is responsible for proving that each
  physical page-table entry range is safe to read through the boot direct map.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_dma;

interface

const
  WSM_DMA_PAGE_SIZE=4096;
  WSM_DMA_PAGE_MASK=QWord($000FFFFFFFFFF000);
  WSM_DMA_2M_FRAME_MASK=QWord($000FFFFFFFE00000);
  WSM_DMA_1G_FRAME_MASK=QWord($000FFFFFC0000000);

type
  TDmaError=(deNone,deMissingReader,deBadVirtualAddress,deBadCr3,
    deBadPageTableAddress,deAddressOverflow,dePageTableRead,
    deNotPresent,deReservedLargePageBits,deBadVirtualAlignment,
    deZeroPhysicalAddress,deBadPhysicalAlignment,deNonContiguous);

  TDmaReadPhysical64=function(Context:Pointer; PhysicalAddress:QWord;
    out Value:QWord):Boolean; cdecl;

  TDmaPageSize=(dps4K,dps2M,dps1G);

  TDmaPageMapping=record
  private
    FPhysicalAddress:QWord;
    FLeafEntry:QWord;
    FPageSize:TDmaPageSize;
    FValid:Boolean;
  public
    property PhysicalAddress:QWord read FPhysicalAddress;
    property LeafEntry:QWord read FLeafEntry;
    property PageSize:TDmaPageSize read FPageSize;
    property Valid:Boolean read FValid;
  end;

  TDmaPageProof=record
  private
    FVirtualBase:QWord;
    FPhysicalBase:QWord;
    FByteLength:LongWord;
    FValid:Boolean;
  public
    property VirtualBase:QWord read FVirtualBase;
    property PhysicalBase:QWord read FPhysicalBase;
    property ByteLength:LongWord read FByteLength;
    property Valid:Boolean read FValid;
  end;

function WsmDmaCheckedAdd(A,B:QWord; out Sum:QWord):Boolean;
function WsmDmaIsCanonical48(Address:QWord):Boolean;

function WsmDmaInspectVirtual(Cr3,VirtualAddress:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out Mapping:TDmaPageMapping; out Error:TDmaError):Boolean;

function WsmDmaTranslateVirtual(Cr3,VirtualAddress:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out PhysicalAddress:QWord; out Error:TDmaError):Boolean;

function WsmDmaProveSinglePage(VirtualBase,Cr3:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out Proof:TDmaPageProof; out Error:TDmaError):Boolean;

implementation

const
  WSM_PTE_PRESENT=QWord(1);
  WSM_PTE_LARGE=QWord($80);
  WSM_1G_RESERVED=QWord($000000003FFFE000);
  WSM_2M_RESERVED=QWord($00000000001FE000);

function WsmDmaCheckedAdd(A,B:QWord; out Sum:QWord):Boolean;
begin
  Sum:=0;
  if A>High(QWord)-B then Exit(False);
  Sum:=A+B;
  Result:=True;
end;

function WsmDmaIsCanonical48(Address:QWord):Boolean;
var Top:Word;
begin
  Top:=Word(Address shr 48);
  if (Address and QWord($0000800000000000))=0 then
    Result:=Top=0
  else
    Result:=Top=$FFFF;
end;

function ReadTableEntry(Context:Pointer; Reader:TDmaReadPhysical64;
  TablePhysical:QWord; Index:LongWord; out Entry:QWord;
  out Error:TDmaError):Boolean;
var Offset,EntryPhysical:QWord;
begin
  Entry:=0;
  Result:=False;
  if (TablePhysical=0) or
    ((TablePhysical and QWord($FFF))<>0) or (Index>511) then
  begin Error:=deBadPageTableAddress; Exit; end;
  Offset:=QWord(Index)*8;
  if not WsmDmaCheckedAdd(TablePhysical,Offset,EntryPhysical) then
  begin Error:=deAddressOverflow; Exit; end;
  if not Reader(Context,EntryPhysical,Entry) then
  begin Entry:=0; Error:=dePageTableRead; Exit; end;
  Error:=deNone;
  Result:=True;
end;

function NextTable(Entry:QWord; out TablePhysical:QWord;
  out Error:TDmaError):Boolean;
begin
  TablePhysical:=Entry and WSM_DMA_PAGE_MASK;
  if (TablePhysical=0) or ((TablePhysical and QWord($FFF))<>0) then
  begin Error:=deBadPageTableAddress; Exit(False); end;
  Error:=deNone;
  Result:=True;
end;

function ResolveLeaf(Entry,FrameMask,PageOffset:QWord;
  PageSize:TDmaPageSize; out Mapping:TDmaPageMapping;
  out Error:TDmaError):Boolean;
var PhysicalAddress:QWord;
begin
  FillChar(Mapping,SizeOf(Mapping),0);
  if not WsmDmaCheckedAdd(Entry and FrameMask,PageOffset,
    PhysicalAddress) then
  begin Error:=deAddressOverflow; Exit(False); end;
  Mapping.FPhysicalAddress:=PhysicalAddress;
  Mapping.FLeafEntry:=Entry;
  Mapping.FPageSize:=PageSize;
  Mapping.FValid:=True;
  Error:=deNone;
  Result:=True;
end;

function WsmDmaInspectVirtual(Cr3,VirtualAddress:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out Mapping:TDmaPageMapping; out Error:TDmaError):Boolean;
var
  Pml4, Pdpt, Pd:QWord;
  Entry:QWord;
  Index:LongWord;
begin
  FillChar(Mapping,SizeOf(Mapping),0);
  Error:=deNone;
  Result:=False;

  if not Assigned(ReadPhysical64) then
  begin Error:=deMissingReader; Exit; end;
  if not WsmDmaIsCanonical48(VirtualAddress) then
  begin Error:=deBadVirtualAddress; Exit; end;

  Pml4:=Cr3 and WSM_DMA_PAGE_MASK;
  if Pml4=0 then
  begin Error:=deBadCr3; Exit; end;

  Index:=LongWord((VirtualAddress shr 39) and $1FF);
  if not ReadTableEntry(Context,ReadPhysical64,Pml4,Index,Entry,Error) then Exit;
  if (Entry and WSM_PTE_PRESENT)=0 then
  begin Error:=deNotPresent; Exit; end;
  if (Entry and WSM_PTE_LARGE)<>0 then
  begin Error:=deReservedLargePageBits; Exit; end;
  if not NextTable(Entry,Pdpt,Error) then Exit;

  Index:=LongWord((VirtualAddress shr 30) and $1FF);
  if not ReadTableEntry(Context,ReadPhysical64,Pdpt,Index,Entry,Error) then Exit;
  if (Entry and WSM_PTE_PRESENT)=0 then
  begin Error:=deNotPresent; Exit; end;

  if (Entry and WSM_PTE_LARGE)<>0 then
  begin
    if (Entry and WSM_1G_RESERVED)<>0 then
    begin Error:=deReservedLargePageBits; Exit; end;
    Result:=ResolveLeaf(Entry,WSM_DMA_1G_FRAME_MASK,
      VirtualAddress and QWord($3FFFFFFF),dps1G,Mapping,Error);
    Exit;
  end;
  if not NextTable(Entry,Pd,Error) then Exit;

  Index:=LongWord((VirtualAddress shr 21) and $1FF);
  if not ReadTableEntry(Context,ReadPhysical64,Pd,Index,Entry,Error) then Exit;
  if (Entry and WSM_PTE_PRESENT)=0 then
  begin Error:=deNotPresent; Exit; end;

  if (Entry and WSM_PTE_LARGE)<>0 then
  begin
    if (Entry and WSM_2M_RESERVED)<>0 then
    begin Error:=deReservedLargePageBits; Exit; end;
    Result:=ResolveLeaf(Entry,WSM_DMA_2M_FRAME_MASK,
      VirtualAddress and QWord($1FFFFF),dps2M,Mapping,Error);
    Exit;
  end;
  if not NextTable(Entry,Pd,Error) then Exit;

  Index:=LongWord((VirtualAddress shr 12) and $1FF);
  if not ReadTableEntry(Context,ReadPhysical64,Pd,Index,Entry,Error) then Exit;
  if (Entry and WSM_PTE_PRESENT)=0 then
  begin Error:=deNotPresent; Exit; end;

  Result:=ResolveLeaf(Entry,WSM_DMA_PAGE_MASK,
    VirtualAddress and QWord($FFF),dps4K,Mapping,Error);
end;

function WsmDmaTranslateVirtual(Cr3,VirtualAddress:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out PhysicalAddress:QWord; out Error:TDmaError):Boolean;
var Mapping:TDmaPageMapping;
begin
  PhysicalAddress:=0;
  Result:=WsmDmaInspectVirtual(Cr3,VirtualAddress,Context,
    ReadPhysical64,Mapping,Error);
  if Result then PhysicalAddress:=Mapping.PhysicalAddress;
end;

function WsmDmaProveSinglePage(VirtualBase,Cr3:QWord;
  Context:Pointer; ReadPhysical64:TDmaReadPhysical64;
  out Proof:TDmaPageProof; out Error:TDmaError):Boolean;
var
  VirtualLast,PhysicalLast,ExpectedLast:QWord;
begin
  FillChar(Proof,SizeOf(Proof),0);
  Error:=deNone;
  Result:=False;

  if (VirtualBase and QWord($FFF))<>0 then
  begin Error:=deBadVirtualAlignment; Exit; end;
  if not WsmDmaCheckedAdd(VirtualBase,WSM_DMA_PAGE_SIZE-1,VirtualLast) then
  begin Error:=deAddressOverflow; Exit; end;

  if not WsmDmaTranslateVirtual(Cr3,VirtualBase,Context,ReadPhysical64,
    Proof.FPhysicalBase,Error) then Exit;
  if Proof.FPhysicalBase=0 then
  begin Error:=deZeroPhysicalAddress; Exit; end;
  if (Proof.FPhysicalBase and QWord($FFF))<>0 then
  begin Error:=deBadPhysicalAlignment; Exit; end;
  if not WsmDmaCheckedAdd(Proof.FPhysicalBase,WSM_DMA_PAGE_SIZE-1,
    ExpectedLast) then
  begin Error:=deAddressOverflow; Exit; end;

  if not WsmDmaTranslateVirtual(Cr3,VirtualLast,Context,ReadPhysical64,
    PhysicalLast,Error) then Exit;
  if PhysicalLast<>ExpectedLast then
  begin Error:=deNonContiguous; Exit; end;

  Proof.FVirtualBase:=VirtualBase;
  Proof.FByteLength:=WSM_DMA_PAGE_SIZE;
  Proof.FValid:=True;
  Error:=deNone;
  Result:=True;
end;

end.
