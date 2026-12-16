{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  CPL0-only x86-64 adapter: prove a complete PCI MMIO range is mapped.

  It reuses the active CR3 walker and the BootInfo-backed readable-RAM guard.
  A direct-map offset is never treated as identity when it is absent. This
  adapter proves translation only; it does not read or write MMIO registers.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_mmio_x86_64;

interface

uses wsm_dma, wsm_dma_x86_64;

function WsmMmioX86IsMapped(Context: Pointer; Physical,
  ByteLength: QWord): Boolean; cdecl;

implementation

uses wsm_pci_x86_64, wsm_mmio;

type
  PDmaX86MemoryMap = ^TDmaX86MemoryMap;

function WsmMmioX86IsMapped(Context: Pointer; Physical,
  ByteLength: QWord): Boolean; cdecl;
var
  SourceMap: PDmaX86MemoryMap;
  CheckedMap: TDmaX86MemoryMap;
  Proof: TMMIORangeProof;
  Error: TMMIOProofError;
  Cr3: QWord;
begin
  Result := False;
  if (Context = nil) or (Physical = 0) or (ByteLength = 0) then Exit;
  SourceMap := PDmaX86MemoryMap(Context);

  { Validate the BootInfo-derived direct-map contract before CPL0 CR3 access. }
  if not WsmDmaX86Init(CheckedMap, SourceMap^.PhysicalMemoryOffset,
    SourceMap^.MapContext, SourceMap^.IsReadable) then Exit;

  Cr3 := WsmPciX86ReadCr3;
  Result := WsmMmioProveDirectMapRange(Physical, ByteLength,
    CheckedMap.PhysicalMemoryOffset, Cr3, @CheckedMap,
    @WsmDmaX86ReadPhysical64, Proof, Error);
end;

end.
