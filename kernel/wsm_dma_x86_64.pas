{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  CPL0-only x86-64 adapter for the pure K5 DMA page walker.

  The bootloader physical-memory offset is not by itself sufficient evidence
  to dereference arbitrary physical addresses. A memory-map owner must supply
  IsReadable and attest each page-table entry range before the direct-map read.
  The adapter then reads CR3 and invokes the tested four-level page walker.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_dma_x86_64;

interface

uses wsm_dma, wsm_pci_x86_64;

type
  TDmaPhysicalRangeReadable=function(Context:Pointer; Physical,ByteLength:QWord):Boolean; cdecl;

  TDmaX86MemoryMap=record
    PhysicalMemoryOffset:QWord;
    MapContext:Pointer;
    IsReadable:TDmaPhysicalRangeReadable;
  end;

function WsmDmaX86Init(var MemoryMap:TDmaX86MemoryMap;
  PhysicalMemoryOffset:QWord; MapContext:Pointer;
  IsReadable:TDmaPhysicalRangeReadable):Boolean;

function WsmDmaX86ReadPhysical64(Context:Pointer; PhysicalAddress:QWord;
  var Value:QWord):Boolean; cdecl;

function WsmDmaX86ProveSinglePage(const MemoryMap:TDmaX86MemoryMap;
  ArenaVirtual:PByte; var Proof:TDmaPageProof;
  var Error:TDmaError):Boolean;

implementation

type
  PQWord=^QWord;
  PDmaX86MemoryMap=^TDmaX86MemoryMap;

function WsmDmaX86Init(var MemoryMap:TDmaX86MemoryMap;
  PhysicalMemoryOffset:QWord; MapContext:Pointer;
  IsReadable:TDmaPhysicalRangeReadable):Boolean;
begin
  WsmDmaX86Init:=False;
  if (PhysicalMemoryOffset=0) or
    ((PhysicalMemoryOffset and QWord($FFF))<>0) or
    not WsmDmaIsCanonical48(PhysicalMemoryOffset) or
    not Assigned(IsReadable) then Exit;
  MemoryMap.PhysicalMemoryOffset:=PhysicalMemoryOffset;
  MemoryMap.MapContext:=MapContext;
  MemoryMap.IsReadable:=IsReadable;
  WsmDmaX86Init:=True;
end;

function WsmDmaX86ReadPhysical64(Context:Pointer; PhysicalAddress:QWord;
  var Value:QWord):Boolean; cdecl;
var
  M:PDmaX86MemoryMap;
  DirectVirtual:QWord;
begin
  Value:=0;
  WsmDmaX86ReadPhysical64:=False;
  if Context=nil then Exit;
  M:=PDmaX86MemoryMap(Context);
  if (M^.PhysicalMemoryOffset=0) or
    ((M^.PhysicalMemoryOffset and QWord($FFF))<>0) or
    not WsmDmaIsCanonical48(M^.PhysicalMemoryOffset) or
    not Assigned(M^.IsReadable) then Exit;
  if (PhysicalAddress and 7)<>0 then Exit;
  if PhysicalAddress>High(QWord)-7 then Exit;
  if not M^.IsReadable(M^.MapContext,PhysicalAddress,8) then Exit;
  if not WsmDmaCheckedAdd(M^.PhysicalMemoryOffset,PhysicalAddress,
    DirectVirtual) then Exit;
  if not WsmDmaIsCanonical48(DirectVirtual) then Exit;
  Value:=PQWord(PtrUInt(DirectVirtual))^;
  WsmDmaX86ReadPhysical64:=True;
end;

function WsmDmaX86ProveSinglePage(const MemoryMap:TDmaX86MemoryMap;
  ArenaVirtual:PByte; var Proof:TDmaPageProof;
  var Error:TDmaError):Boolean;
var Cr3:QWord; LocalMap:TDmaX86MemoryMap;
begin
  FillChar(Proof,SizeOf(Proof),0);
  Error:=deNone;
  WsmDmaX86ProveSinglePage:=False;
  if (ArenaVirtual=nil) or
    ((PtrUInt(ArenaVirtual) and $FFF)<>0) then
  begin Error:=deBadVirtualAddress; Exit; end;
  if (MemoryMap.PhysicalMemoryOffset=0) or
    ((MemoryMap.PhysicalMemoryOffset and QWord($FFF))<>0) or
    not WsmDmaIsCanonical48(MemoryMap.PhysicalMemoryOffset) or
    not Assigned(MemoryMap.IsReadable) then
  begin Error:=deMissingReader; Exit; end;
  LocalMap:=MemoryMap;
  Cr3:=WsmPciX86ReadCr3;
  WsmDmaX86ProveSinglePage:=WsmDmaProveSinglePage(PtrUInt(ArenaVirtual),Cr3,
    @LocalMap,@WsmDmaX86ReadPhysical64,Proof,Error);
end;

end.
