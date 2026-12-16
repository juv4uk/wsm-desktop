{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Read-only snapshot of stable VirtIO 1.0 common configuration fields.

  This module intentionally does not touch device_feature_select,
  driver_feature_select, queue_select, queue registers, or DEVICE_STATUS writes.
  It reads only NUM_QUEUES, DEVICE_STATUS and CONFIG_GENERATION. The generation
  byte brackets the snapshot so a concurrent device config change is retried.
  A platform callback must enforce the MMIO memory-type and ownership contract.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_virtio_common_ro;

interface

uses wsm_mmio;

const
  WSM_VIRTIO_COMMON_NUM_QUEUES_DWORD = 16;
  WSM_VIRTIO_COMMON_STATUS_GENERATION_DWORD = 20;
  WSM_VIRTIO_COMMON_MIN_READABLE_BYTES = 24;
  WSM_VIRTIO_COMMON_MAX_SNAPSHOT_RETRIES = 3;

type
  TVirtioCommonReadError = (
    vcreNone,
    vcreMissingCallback,
    vcreShortRange,
    vcreMmioReadFailed,
    vcreGenerationUnstable
  );

  TVirtioCommonReadSnapshot = record
  private
    FNumQueues: Word;
    FDeviceStatus: Byte;
    FConfigGeneration: Byte;
    FValid: Boolean;
  public
    property NumQueues: Word read FNumQueues;
    property DeviceStatus: Byte read FDeviceStatus;
    property ConfigGeneration: Byte read FConfigGeneration;
    property Valid: Boolean read FValid;
  end;

function WsmVirtioCommonReadOnlySnapshot(Context: Pointer;
  const CommonConfig: TMMIORangeProof;
  Read32: TMMIORead32;
  out Snapshot: TVirtioCommonReadSnapshot;
  out Error: TVirtioCommonReadError): Boolean;

implementation

function ReadCommonDword(Context: Pointer;
  const CommonConfig: TMMIORangeProof;
  Read32: TMMIORead32; Offset: QWord;
  out Value: LongWord; out Error: TVirtioCommonReadError): Boolean;
var
  MmioError: TMMIOProofError;
begin
  Value := 0;
  Result := False;
  if not WsmMmioRead32(Context, CommonConfig, Offset,
    Read32, Value, MmioError) then
  begin
    if MmioError = mmpeMissingReader then
      Error := vcreMissingCallback
    else
      Error := vcreMmioReadFailed;
    Exit;
  end;
  Error := vcreNone;
  Result := True;
end;

function WsmVirtioCommonReadOnlySnapshot(Context: Pointer;
  const CommonConfig: TMMIORangeProof;
  Read32: TMMIORead32;
  out Snapshot: TVirtioCommonReadSnapshot;
  out Error: TVirtioCommonReadError): Boolean;
var
  Attempt: LongWord;
  GenerationBefore, QueueDword, StatusGeneration: LongWord;
  GenerationAfter: Byte;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Error := vcreNone;
  Result := False;

  if not Assigned(Read32) then
  begin Error := vcreMissingCallback; Exit; end;
  if not CommonConfig.Valid or
     (CommonConfig.ByteLength < WSM_VIRTIO_COMMON_MIN_READABLE_BYTES) then
  begin Error := vcreShortRange; Exit; end;

  for Attempt := 1 to WSM_VIRTIO_COMMON_MAX_SNAPSHOT_RETRIES do
  begin
    if not ReadCommonDword(Context, CommonConfig, Read32,
      WSM_VIRTIO_COMMON_STATUS_GENERATION_DWORD,
      GenerationBefore, Error) then Exit;

    if not ReadCommonDword(Context, CommonConfig, Read32,
      WSM_VIRTIO_COMMON_NUM_QUEUES_DWORD,
      QueueDword, Error) then Exit;

    if not ReadCommonDword(Context, CommonConfig, Read32,
      WSM_VIRTIO_COMMON_STATUS_GENERATION_DWORD,
      StatusGeneration, Error) then Exit;

    GenerationAfter := Byte((StatusGeneration shr 8) and $FF);
    if Byte((GenerationBefore shr 8) and $FF) = GenerationAfter then
    begin
      Snapshot.FNumQueues := Word((QueueDword shr 16) and $FFFF);
      Snapshot.FDeviceStatus := Byte(StatusGeneration and $FF);
      Snapshot.FConfigGeneration := GenerationAfter;
      Snapshot.FValid := True;
      Error := vcreNone;
      Result := True;
      Exit;
    end;
  end;

  Error := vcreGenerationUnstable;
end;

end.
