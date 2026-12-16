{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Read-only x86-64 proof acquisition for the VirtIO block capacity regions.

  This audits CommonCfg and DeviceCfg against the active CR3. It is diagnostic
  only: the two audits are not enclosed by an all-CPU lease, so page tables or
  cache state could change between them. No MMIO register is read here.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_virtio_blk_capacity_x86_64;

interface

uses
  wsm_virtio_pci, wsm_x86_cpu, wsm_mmio, wsm_virtio_blk_capacity_proof;

type
  TVirtioBlkCapacityX86Error = (
    vbcxeNone,
    vbcxeMissingContext,
    vbcxeInvalidMemoryMap,
    vbcxeInvalidPciRegion,
    vbcxeInvalidCpuSnapshot,
    vbcxeCommonAuditFailed,
    vbcxeDeviceAuditFailed,
    vbcxeProofPairMismatch
  );

function WsmVirtioBlkCapacityProveCurrentCr3(Context: Pointer;
  const Transport: TVirtioPciTransport;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TVirtioBlkCapacityCr3Proof;
  out Error: TVirtioBlkCapacityX86Error): Boolean; cdecl;

implementation

uses
  wsm_dma_x86_64, wsm_mmio_x86_64, wsm_mmio_uc, wsm_mmio_alias,
  wsm_x86_mtrr;

type
  PDmaX86MemoryMap = ^TDmaX86MemoryMap;

function WsmVirtioBlkCapacityProveCurrentCr3(Context: Pointer;
  const Transport: TVirtioPciTransport;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TVirtioBlkCapacityCr3Proof;
  out Error: TVirtioBlkCapacityX86Error): Boolean; cdecl;
var
  SourceMap: PDmaX86MemoryMap;
  CheckedMap: TDmaX86MemoryMap;
  CommonDirect, DeviceDirect: TMMIORangeProof;
  CommonAliases, DeviceAliases: TMMIOAliasProof;
  DirectError: TX86MmioUcError;
  AliasError: TMMIOAliasError;
  BindError: TVirtioBlkCapacityProofError;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  Error := vbcxeNone;
  Result := False;

  if Context = nil then
  begin Error := vbcxeMissingContext; Exit; end;
  SourceMap := PDmaX86MemoryMap(Context);
  if not WsmDmaX86Init(CheckedMap, SourceMap^.PhysicalMemoryOffset,
    SourceMap^.MapContext, SourceMap^.IsReadable) then
  begin Error := vbcxeInvalidMemoryMap; Exit; end;

  if (Transport.CommonCfg.Physical = 0) or
     (Transport.CommonCfg.Length < WSM_PCI_COMMON_MIN) or
     (Transport.DeviceCfg.Physical = 0) or
     (Transport.DeviceCfg.Length < WSM_PCI_DEVICE_MIN) then
  begin Error := vbcxeInvalidPciRegion; Exit; end;

  if not Snapshot.Valid or not Snapshot.PatSupported or
     not Snapshot.MtrrSupported or
     (Snapshot.PhysicalAddressBits < 36) or
     (Snapshot.PhysicalAddressBits > 52) or
     not WsmX86Cr0NormalCaching(Cr0) then
  begin Error := vbcxeInvalidCpuSnapshot; Exit; end;

  if not WsmMmioX86VerifyUcAndAliases(@CheckedMap,
    Transport.CommonCfg.Physical, QWord(Transport.CommonCfg.Length),
    Snapshot, Cr0, CommonDirect, CommonAliases, DirectError, AliasError) then
  begin Error := vbcxeCommonAuditFailed; Exit; end;

  if not WsmMmioX86VerifyUcAndAliases(@CheckedMap,
    Transport.DeviceCfg.Physical, QWord(Transport.DeviceCfg.Length),
    Snapshot, Cr0, DeviceDirect, DeviceAliases, DirectError, AliasError) then
  begin Error := vbcxeDeviceAuditFailed; Exit; end;

  if not WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonDirect,
    DeviceDirect, CommonAliases, DeviceAliases, Proof, BindError) then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := vbcxeProofPairMismatch;
    Exit;
  end;

  Error := vbcxeNone;
  Result := True;
end;

end.
