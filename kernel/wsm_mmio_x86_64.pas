{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  CPL0-only x86-64 adapter for MMIO translation/cache-type proofs.

  The current-CR3 helper is diagnostic only. The stable all-roots helper
  requires a platform rendezvous provider, verifies its all-CPU evidence, and
  audits every registered CR3 while the provider holds its global lease.
  Neither helper reads or writes MMIO registers.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_mmio_x86_64;

interface

uses
  wsm_dma, wsm_dma_x86_64, wsm_mmio, wsm_x86_cpu,
  wsm_mmio_uc, wsm_mmio_alias, wsm_mmio_stable;

function WsmMmioX86IsMapped(Context: Pointer; Physical,
  ByteLength: QWord): Boolean; cdecl;

{ Proves effective UC for the direct-map range and every alias reachable
  from the captured active CR3. The caller must keep page tables and MTRRs
  stable during this inspection; other CR3 roots and SMP rendezvous are not
  covered. No device register is accessed. }
function WsmMmioX86VerifyUcAndAliases(Context: Pointer; Physical,
  ByteLength: QWord; const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out DirectProof: TMMIORangeProof;
  out AliasProof: TMMIOAliasProof;
  out DirectError: TX86MmioUcError;
  out AliasError: TMMIOAliasError): Boolean; cdecl;

{ Stable system-wide gate. Context is a TDmaX86MemoryMap. The supplied
  StabilitySource must hold an all-CPU/page-table/root-registry lease until
  EndRead; this routine itself does not implement APIC/IPI rendezvous. }
function WsmMmioX86VerifyStableAllRoots(Context: Pointer; Physical,
  ByteLength: QWord; const StabilitySource: TX86MmioStabilitySource;
  out Proof: TX86MmioStableProof;
  out Error: TX86MmioStableError): Boolean; cdecl;

implementation

uses wsm_pci_x86_64;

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


function WsmMmioX86VerifyUcAndAliases(Context: Pointer; Physical,
  ByteLength: QWord; const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out DirectProof: TMMIORangeProof;
  out AliasProof: TMMIOAliasProof;
  out DirectError: TX86MmioUcError;
  out AliasError: TMMIOAliasError): Boolean; cdecl;
var
  SourceMap: PDmaX86MemoryMap;
  CheckedMap: TDmaX86MemoryMap;
  Cr3: QWord;
begin
  FillChar(DirectProof, SizeOf(DirectProof), 0);
  FillChar(AliasProof, SizeOf(AliasProof), 0);
  DirectError := xmueDirectMapProofFailed;
  AliasError := xmaeNone;
  Result := False;

  if (Context = nil) or (Physical = 0) or (ByteLength = 0) then
  begin
    AliasError := xmaeInvalidRange;
    Exit;
  end;
  SourceMap := PDmaX86MemoryMap(Context);

  { Never execute MOV CR3 until the BootInfo RAM-reader contract is valid. }
  if not WsmDmaX86Init(CheckedMap, SourceMap^.PhysicalMemoryOffset,
    SourceMap^.MapContext, SourceMap^.IsReadable) then
  begin
    AliasError := xmaeMissingReader;
    Exit;
  end;

  Cr3 := WsmPciX86ReadCr3;
  if not WsmMmioCheckEffectiveUcDirectMap(Physical, ByteLength,
    CheckedMap.PhysicalMemoryOffset, Cr3, @CheckedMap,
    @WsmDmaX86ReadPhysical64, Snapshot, Cr0,
    DirectProof, DirectError) then Exit;

  if not WsmMmioAuditAliasesInCr3(Physical, ByteLength, Cr3,
    @CheckedMap, @WsmDmaX86ReadPhysical64, Snapshot, Cr0,
    AliasProof, AliasError) then Exit;

  Result := True;
end;


function WsmMmioX86VerifyStableAllRoots(Context: Pointer; Physical,
  ByteLength: QWord; const StabilitySource: TX86MmioStabilitySource;
  out Proof: TX86MmioStableProof;
  out Error: TX86MmioStableError): Boolean; cdecl;
var
  SourceMap: PDmaX86MemoryMap;
  CheckedMap: TDmaX86MemoryMap;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  Error := xmseNone;
  Result := False;

  if (Physical = 0) or (ByteLength = 0) then
  begin Error := xmseInvalidRange; Exit; end;
  if Context = nil then
  begin Error := xmseMissingMemoryMap; Exit; end;
  SourceMap := PDmaX86MemoryMap(Context);

  { Validate BootInfo-backed RAM reads before any page-table dereference. }
  if not WsmDmaX86Init(CheckedMap, SourceMap^.PhysicalMemoryOffset,
    SourceMap^.MapContext, SourceMap^.IsReadable) then
  begin Error := xmseMissingMemoryMap; Exit; end;

  Result := WsmMmioAuditStableAllRoots(Physical, ByteLength,
    @CheckedMap, @WsmDmaX86ReadPhysical64, StabilitySource, Proof, Error);
end;

end.
