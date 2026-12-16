{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Stable read-only VirtIO block capacity snapshot.

  Reads virtio_blk_config.capacity (le64, 512-byte sectors) between two
  CONFIG_GENERATION observations. Any generation change retries the entire
  snapshot; instability is a hard failure.

  The caller must supply valid direct-map MMIO range proofs and a read32
  callback whose use is already protected by the platform's cache-type and
  MMIO-alias ownership checks. This unit does not establish those checks.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_virtio_blk_capacity_ro;

interface

uses wsm_mmio;

const
  WSM_VIRTIO_CAPACITY_GENERATION_DWORD = 20;
  WSM_VIRTIO_CAPACITY_DEVICE_LO_DWORD = 0;
  WSM_VIRTIO_CAPACITY_DEVICE_HI_DWORD = 4;
  WSM_VIRTIO_CAPACITY_COMMON_MIN_BYTES = 24;
  WSM_VIRTIO_CAPACITY_DEVICE_MIN_BYTES = 8;
  WSM_VIRTIO_CAPACITY_MAX_RETRIES = 3;

type
  TVirtioBlkCapacityError = (
    vbceNone,
    vbceMissingReader,
    vbceCommonProofInvalid,
    vbceDeviceProofInvalid,
    vbceMmioReadFailed,
    vbceGenerationUnstable
  );

  TVirtioBlkCapacityContext = record
    CommonConfig: TMMIORangeProof;
    DeviceConfig: TMMIORangeProof;
    MmioContext: Pointer;
    Read32: TMMIORead32;
    LastError: TVirtioBlkCapacityError;
  end;
  PVirtioBlkCapacityContext = ^TVirtioBlkCapacityContext;

{ Callback-compatible with TVirtioBlkPlatform.ReadCapacity. }
function WsmVirtioBlkReadCapacity(Context: Pointer;
  out CapacitySectors: QWord): Boolean; cdecl;

implementation

function ReadRegister(C: PVirtioBlkCapacityContext;
  const Proof: TMMIORangeProof; Offset: QWord;
  out Value: LongWord): Boolean;
var Error: TMMIOProofError;
begin
  Value := 0;
  Result := WsmMmioRead32(C^.MmioContext, Proof, Offset,
    C^.Read32, Value, Error);
end;

function WsmVirtioBlkReadCapacity(Context: Pointer;
  out CapacitySectors: QWord): Boolean; cdecl;
var
  C: PVirtioBlkCapacityContext;
  Attempt: LongWord;
  GenerationBefore, GenerationAfter: LongWord;
  CapacityLow, CapacityHigh: LongWord;
  BeforeByte, AfterByte: Byte;
begin
  CapacitySectors := 0;
  Result := False;
  if Context = nil then Exit;
  C := PVirtioBlkCapacityContext(Context);
  C^.LastError := vbceNone;

  if not Assigned(C^.Read32) then
  begin C^.LastError := vbceMissingReader; Exit; end;
  if not C^.CommonConfig.Valid or
     (C^.CommonConfig.ByteLength < WSM_VIRTIO_CAPACITY_COMMON_MIN_BYTES) then
  begin C^.LastError := vbceCommonProofInvalid; Exit; end;
  if not C^.DeviceConfig.Valid or
     (C^.DeviceConfig.ByteLength < WSM_VIRTIO_CAPACITY_DEVICE_MIN_BYTES) then
  begin C^.LastError := vbceDeviceProofInvalid; Exit; end;

  for Attempt := 1 to WSM_VIRTIO_CAPACITY_MAX_RETRIES do
  begin
    if not ReadRegister(C, C^.CommonConfig,
      WSM_VIRTIO_CAPACITY_GENERATION_DWORD, GenerationBefore) then
    begin C^.LastError := vbceMmioReadFailed; Exit; end;

    if not ReadRegister(C, C^.DeviceConfig,
      WSM_VIRTIO_CAPACITY_DEVICE_LO_DWORD, CapacityLow) then
    begin C^.LastError := vbceMmioReadFailed; Exit; end;

    if not ReadRegister(C, C^.DeviceConfig,
      WSM_VIRTIO_CAPACITY_DEVICE_HI_DWORD, CapacityHigh) then
    begin C^.LastError := vbceMmioReadFailed; Exit; end;

    if not ReadRegister(C, C^.CommonConfig,
      WSM_VIRTIO_CAPACITY_GENERATION_DWORD, GenerationAfter) then
    begin C^.LastError := vbceMmioReadFailed; Exit; end;

    BeforeByte := Byte((GenerationBefore shr 8) and $FF);
    AfterByte := Byte((GenerationAfter shr 8) and $FF);
    if BeforeByte = AfterByte then
    begin
      CapacitySectors := QWord(CapacityLow) or
        (QWord(CapacityHigh) shl 32);
      C^.LastError := vbceNone;
      Result := True;
      Exit;
    end;
  end;

  C^.LastError := vbceGenerationUnstable;
end;

end.
