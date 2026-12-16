{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Join PCI-discovered VirtIO config intervals with address/cache/alias proofs.

  The bundle is diagnostic evidence for one CR3 only. It is NOT a stable
  all-roots lease and must not authorize volatile MMIO access by itself.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_virtio_blk_capacity_proof;

interface

uses
  wsm_virtio_pci, wsm_mmio, wsm_mmio_alias;

type
  TVirtioBlkCapacityCr3Proof = record
    Valid: Boolean;
    Cr3: QWord;
    CommonDirect: TMMIORangeProof;
    DeviceDirect: TMMIORangeProof;
    CommonAliases: TMMIOAliasProof;
    DeviceAliases: TMMIOAliasProof;
  end;

  TVirtioBlkCapacityProofError = (
    vbcpeNone,
    vbcpeCommonRegionInvalid,
    vbcpeDeviceRegionInvalid,
    vbcpeCommonProofMismatch,
    vbcpeDeviceProofMismatch,
    vbcpeCr3Mismatch
  );

function WsmVirtioBlkCapacityBindCr3Proofs(
  const Transport: TVirtioPciTransport;
  const CommonDirect: TMMIORangeProof;
  const DeviceDirect: TMMIORangeProof;
  const CommonAliases: TMMIOAliasProof;
  const DeviceAliases: TMMIOAliasProof;
  out Proof: TVirtioBlkCapacityCr3Proof;
  out Error: TVirtioBlkCapacityProofError): Boolean;

implementation

function RegionValid(const Region: TPciMmioRegion;
  MinimumLength: LongWord): Boolean;
begin
  Result := False;
  if (Region.Physical = 0) or (Region.Length < MinimumLength) then Exit;
  if QWord(Region.Length - 1) > High(QWord) - Region.Physical then Exit;
  Result := True;
end;

function Matches(const Region: TPciMmioRegion;
  const Direct: TMMIORangeProof;
  const Aliases: TMMIOAliasProof): Boolean;
begin
  Result := Direct.Valid and Aliases.Valid and
    (Direct.PhysicalBase = Region.Physical) and
    (Direct.ByteLength = QWord(Region.Length)) and
    (Direct.Cr3 <> 0) and
    (Aliases.PhysicalBase = Region.Physical) and
    (Aliases.ByteLength = QWord(Region.Length)) and
    (Aliases.Cr3 = Direct.Cr3) and
    (Aliases.TableVisitCount > 0) and
    (Aliases.AliasPageCount > 0);
end;

function WsmVirtioBlkCapacityBindCr3Proofs(
  const Transport: TVirtioPciTransport;
  const CommonDirect: TMMIORangeProof;
  const DeviceDirect: TMMIORangeProof;
  const CommonAliases: TMMIOAliasProof;
  const DeviceAliases: TMMIOAliasProof;
  out Proof: TVirtioBlkCapacityCr3Proof;
  out Error: TVirtioBlkCapacityProofError): Boolean;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  Error := vbcpeNone;
  Result := False;

  if not RegionValid(Transport.CommonCfg, WSM_PCI_COMMON_MIN) then
  begin Error := vbcpeCommonRegionInvalid; Exit; end;
  if not RegionValid(Transport.DeviceCfg, WSM_PCI_DEVICE_MIN) then
  begin Error := vbcpeDeviceRegionInvalid; Exit; end;

  if not Matches(Transport.CommonCfg, CommonDirect, CommonAliases) then
  begin Error := vbcpeCommonProofMismatch; Exit; end;
  if not Matches(Transport.DeviceCfg, DeviceDirect, DeviceAliases) then
  begin Error := vbcpeDeviceProofMismatch; Exit; end;
  if CommonDirect.Cr3 <> DeviceDirect.Cr3 then
  begin Error := vbcpeCr3Mismatch; Exit; end;

  Proof.Cr3 := CommonDirect.Cr3;
  Proof.CommonDirect := CommonDirect;
  Proof.DeviceDirect := DeviceDirect;
  Proof.CommonAliases := CommonAliases;
  Proof.DeviceAliases := DeviceAliases;
  Proof.Valid := True;
  Result := True;
end;

end.
