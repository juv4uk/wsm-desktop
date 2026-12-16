{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  x86-64 adapter for checking an existing PCI MMIO direct-map range.

  The caller must initialize this context once and keep it at a stable address.
  IsMapped reads CR3 and walks the active page tables; it never touches the
  device's BAR contents. It proves virtual-to-physical coverage only, not
  UC/WC cache attributes or safe MMIO register access.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_pci_mmio_x86_64;

interface

uses wsm_boot_memory_map,wsm_dma_x86_64,wsm_pci_mmio;

type
  TPciMmioX86Context=record
  private
    FBootMemoryMap:TWsmBootMemoryMap;
    FDmaMemoryMap:TDmaX86MemoryMap;
    FValid:Boolean;
  public
    property Valid:Boolean read FValid;
  end;
  PPciMmioX86Context=^TPciMmioX86Context;

function WsmPciMmioX86Init(var Context:TPciMmioX86Context;
  const MemoryMap:TWsmBootMemoryMap):Boolean;

{ Signature-compatible with wsm_virtio_pci.TPCIIsMapped. CPL0-only: reads CR3. }
function WsmPciMmioX86IsMapped(Context:Pointer; Physical,
  ByteLength:QWord):Boolean; cdecl;

implementation

uses wsm_pci_x86_64;

function WsmPciMmioX86Init(var Context:TPciMmioX86Context;
  const MemoryMap:TWsmBootMemoryMap):Boolean;
begin
  FillChar(Context,SizeOf(Context),0);
  Result:=False;
  if not WsmBootMemoryMapIsValid(MemoryMap) then Exit;
  Context.FBootMemoryMap:=MemoryMap;
  if not WsmDmaX86Init(Context.FDmaMemoryMap,
    Context.FBootMemoryMap.PhysicalMemoryOffset,
    @Context.FBootMemoryMap,@WsmBootMemoryMapIsReadable) then Exit;
  Context.FValid:=True;
  Result:=True;
end;

function WsmPciMmioX86IsMapped(Context:Pointer; Physical,
  ByteLength:QWord):Boolean; cdecl;
var
  C:PPciMmioX86Context;
  Error:TPciMmioMapError;
  Cr3:QWord;
begin
  Result:=False;
  if Context=nil then Exit;
  C:=PPciMmioX86Context(Context);
  if not C^.FValid then Exit;
  Cr3:=WsmPciX86ReadCr3;
  Result:=WsmPciMmioRangeIsMapped(
    C^.FDmaMemoryMap.PhysicalMemoryOffset,Physical,ByteLength,Cr3,
    @C^.FDmaMemoryMap,@WsmDmaX86ReadPhysical64,Error);
end;

end.
