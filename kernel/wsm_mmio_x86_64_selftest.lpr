{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Adapter guard tests; no privileged CR3 or MMIO instruction is executed. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_x86_64_selftest;

uses
  wsm_virtio_pci, wsm_dma_x86_64, wsm_mmio_x86_64,
  wsm_virtio_pci_x86_64, wsm_mmio, wsm_x86_cpu,
  wsm_mmio_uc, wsm_mmio_alias, wsm_mmio_stable,
  wsm_virtio_blk_capacity_x86_64, wsm_virtio_blk_capacity_proof;

var
  Context: TPciX86VirtioContext;
  Transport: TVirtioPciTransport;
  Error: TVirtioPciError;
  CapacityProof: TVirtioBlkCapacityCr3Proof;
  CapacityX86Error: TVirtioBlkCapacityX86Error;
  CpuSnapshot: TX86CpuSnapshot;
  DirectProof: TMMIORangeProof;
  AliasProof: TMMIOAliasProof;
  DirectError: TX86MmioUcError;
  AliasError: TMMIOAliasError;
  StabilitySource: TX86MmioStabilitySource;
  StableProof: TX86MmioStableProof;
  StableError: TX86MmioStableError;
  Checks, Failures: LongInt;

function RejectPhysicalReads(Context: Pointer; Physical,
  ByteLength: QWord): Boolean; cdecl;
begin
  Result := False;
end;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

begin
  Checks := 0;
  Failures := 0;
  FillChar(Context, SizeOf(Context), 0);
  FillChar(CpuSnapshot, SizeOf(CpuSnapshot), 0);
  FillChar(StabilitySource, SizeOf(StabilitySource), 0);
  FillChar(Transport, SizeOf(Transport), 0);

  Check('rejects a nil MMIO mapping context before CR3 access',
    not WsmMmioX86IsMapped(nil, $F0001000, $100));

  Check('rejects an empty direct-map context before CR3 access',
    not WsmMmioX86IsMapped(@Context.MemoryMap, $F0001000, $100));

  Check('rejects a nil context before the composed UC/alias gate reads CR3',
    not WsmMmioX86VerifyUcAndAliases(nil, $F0001000, $100,
      CpuSnapshot, 0, DirectProof, AliasProof, DirectError, AliasError) and
    (DirectError = xmueDirectMapProofFailed) and
    (AliasError = xmaeInvalidRange));

  Check('rejects a missing BootInfo RAM reader before the composed gate reads CR3',
    not WsmMmioX86VerifyUcAndAliases(@Context.MemoryMap, $F0001000, $100,
      CpuSnapshot, 0, DirectProof, AliasProof, DirectError, AliasError) and
    (DirectError = xmueDirectMapProofFailed) and
    (AliasError = xmaeMissingReader));

  Check('stable all-roots gate rejects nil memory-map context',
    not WsmMmioX86VerifyStableAllRoots(nil, $F0001000, $100,
      StabilitySource, StableProof, StableError) and
    (StableError = xmseMissingMemoryMap) and not StableProof.Valid);

  Check('stable all-roots gate rejects absent BootInfo direct-map metadata',
    not WsmMmioX86VerifyStableAllRoots(@Context.MemoryMap, $F0001000, $100,
      StabilitySource, StableProof, StableError) and
    (StableError = xmseMissingMemoryMap) and not StableProof.Valid);

  Context.MemoryMap.PhysicalMemoryOffset := $FFFF800000000000;
  Context.MemoryMap.IsReadable := @RejectPhysicalReads;
  Check('stable all-roots gate requires an installed platform rendezvous provider',
    not WsmMmioX86VerifyStableAllRoots(@Context.MemoryMap,
      $F0001000, $100, StabilitySource, StableProof, StableError) and
    (StableError = xmseMissingCallback) and not StableProof.Valid);

  Check('capacity proof rejects nil context before CR3 access',
    not WsmVirtioBlkCapacityProveCurrentCr3(nil, Transport, CpuSnapshot, 0,
      CapacityProof, CapacityX86Error) and
    (CapacityX86Error = vbcxeMissingContext) and not CapacityProof.Valid);

  Check('capacity proof rejects invalid PCI regions before CR3 access',
    not WsmVirtioBlkCapacityProveCurrentCr3(@Context.MemoryMap, Transport,
      CpuSnapshot, 0, CapacityProof, CapacityX86Error) and
    (CapacityX86Error = vbcxeInvalidPciRegion) and not CapacityProof.Valid);

  FillChar(Context.MemoryMap, SizeOf(Context.MemoryMap), 0);
  Check('capacity proof rejects absent BootInfo map before CR3 access',
    not WsmVirtioBlkCapacityProveCurrentCr3(@Context.MemoryMap, Transport,
      CpuSnapshot, 0, CapacityProof, CapacityX86Error) and
    (CapacityX86Error = vbcxeInvalidMemoryMap) and not CapacityProof.Valid);

  Check('rejects missing composite PCI context before config reads',
    not WsmVirtioPciX86Discover(nil, Transport, Error) and
    (Error = vpeMissingCallback));

  Check('rejects missing PCI mechanism context before config reads',
    not WsmVirtioPciX86Discover(@Context, Transport, Error) and
    (Error = vpeMissingCallback));

  FillChar(Context.MemoryMap, SizeOf(Context.MemoryMap), 0);
  Context.PciConfigContext := @Context;
  Check('rejects absent BootInfo direct-map proof before config scan',
    not WsmVirtioPciX86Discover(@Context, Transport, Error) and
    (Error = vpeRangeNotMapped));

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_X86_64_SELFTEST_OK');
end.
