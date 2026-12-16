{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Permanent x86-64 K5 DMA arena.

  Storage is a dedicated 4096-byte, 4096-aligned .bss object in
  kernel/x86_64/wsm_pci_x86_64.s. It is kernel-image storage: no general
  allocator or free operation can reclaim it while the kernel is running.
  The page is not DMA-ready until the active CR3 page walk proves the full
  page contiguous in physical memory.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_dma_arena_x86_64;

interface

uses wsm_dma,wsm_dma_x86_64,wsm_boot_memory_map;

function WsmDmaArenaX86_64Address:Pointer; cdecl;
  external name 'wsm_dma_arena_x86_64_address';

function WsmDmaArenaX86_64Prove(
  const MemoryMap:TWsmBootMemoryMap;
  out Proof:TDmaPageProof;
  out Error:TDmaError):Boolean;

implementation

function WsmDmaArenaX86_64Prove(
  const MemoryMap:TWsmBootMemoryMap;
  out Proof:TDmaPageProof;
  out Error:TDmaError):Boolean;
var
  DmaMap:TDmaX86MemoryMap;
  Arena:PByte;
begin
  FillChar(Proof,SizeOf(Proof),0);
  Error:=deMissingReader;
  Result:=False;
  if not WsmBootMemoryMapIsValid(MemoryMap) then Exit;
  Arena:=PByte(WsmDmaArenaX86_64Address);
  if Arena=nil then
  begin Error:=deBadVirtualAddress; Exit; end;
  if not WsmDmaX86Init(DmaMap,MemoryMap.PhysicalMemoryOffset,
    @MemoryMap,@WsmBootMemoryMapIsReadable) then Exit;
  Result:=WsmDmaX86ProveSinglePage(DmaMap,Arena,Proof,Error);
end;

end.
