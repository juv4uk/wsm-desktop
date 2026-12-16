{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted witnesses for read-only VirtIO common configuration snapshots. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_virtio_common_ro_selftest;

uses wsm_dma, wsm_mmio, wsm_virtio_common_ro;

const
  CR3_PHYSICAL = $1000;
  PDPT_PHYSICAL = $2000;
  PD_PHYSICAL = $3000;
  PT_PHYSICAL = $4000;
  DIRECT_MAP_OFFSET: QWord = $FFFF800000000000;
  COMMON_PHYSICAL: QWord = $00900000;
  COMMON_LENGTH: QWord = 56;

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record
    Pml4, Pdpt, Pd, Pt: TPageEntries;
    ReadCount: LongInt;
  end;
  PFakeTables = ^TFakeTables;

  TFakeMmio = record
    VirtualBase: QWord;
    Calls, GenerationReads, FailAtCall: LongInt;
    ChangeGenerationOnce, AlwaysChangeGeneration: Boolean;
    QueueCount: Word;
    DeviceStatus: Byte;
  end;
  PFakeMmio = ^TFakeMmio;

var
  Tables: TFakeTables;
  Mmio: TFakeMmio;
  CommonProof: TMMIORangeProof;
  Snapshot: TVirtioCommonReadSnapshot;
  ProofError: TMMIOProofError;
  CommonError: TVirtioCommonReadError;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function ReadFakePhysical(Context: Pointer; PhysicalAddress: QWord;
  out Value: QWord): Boolean; cdecl;
var
  F: PFakeTables;
  Index: LongWord;
begin
  Value := 0;
  Result := False;
  F := PFakeTables(Context);
  if F = nil then Exit;
  Inc(F^.ReadCount);

  if (PhysicalAddress >= CR3_PHYSICAL) and
     (PhysicalAddress < CR3_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - CR3_PHYSICAL) div 8);
    Value := F^.Pml4[Index];
  end
  else if (PhysicalAddress >= PDPT_PHYSICAL) and
          (PhysicalAddress < PDPT_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PDPT_PHYSICAL) div 8);
    Value := F^.Pdpt[Index];
  end
  else if (PhysicalAddress >= PD_PHYSICAL) and
          (PhysicalAddress < PD_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PD_PHYSICAL) div 8);
    Value := F^.Pd[Index];
  end
  else if (PhysicalAddress >= PT_PHYSICAL) and
          (PhysicalAddress < PT_PHYSICAL + 4096) then
  begin
    Index := LongWord((PhysicalAddress - PT_PHYSICAL) div 8);
    Value := F^.Pt[Index];
  end
  else Exit;
  Result := True;
end;

function FakeMmioRead32(Context: Pointer; VirtualAddress: PtrUInt;
  out Value: LongWord): Boolean; cdecl;
var
  F: PFakeMmio;
  Offset: QWord;
  Generation: Byte;
begin
  Value := 0;
  Result := False;
  F := PFakeMmio(Context);
  if F = nil then Exit;
  Inc(F^.Calls);
  if (F^.FailAtCall <> 0) and (F^.Calls = F^.FailAtCall) then Exit;
  if QWord(VirtualAddress) < F^.VirtualBase then Exit;
  Offset := QWord(VirtualAddress) - F^.VirtualBase;

  case Offset of
    WSM_VIRTIO_COMMON_NUM_QUEUES_DWORD:
      Value := LongWord(F^.QueueCount) shl 16;
    WSM_VIRTIO_COMMON_STATUS_GENERATION_DWORD:
      begin
        Inc(F^.GenerationReads);
        if F^.AlwaysChangeGeneration then
          Generation := Byte(F^.GenerationReads)
        else if F^.ChangeGenerationOnce and (F^.GenerationReads = 1) then
          Generation := 1
        else
          Generation := 2;
        Value := LongWord(F^.DeviceStatus) or
          (LongWord(Generation) shl 8);
      end;
  else
    Exit;
  end;
  Result := True;
end;

procedure ResetFixture(Length: QWord);
begin
  FillChar(Tables, SizeOf(Tables), 0);
  Tables.Pml4[256] := PDPT_PHYSICAL or 3;
  Tables.Pdpt[0] := PD_PHYSICAL or 3;
  Tables.Pd[4] := PT_PHYSICAL or 3;
  Tables.Pt[256] := COMMON_PHYSICAL or 3;

  FillChar(Mmio, SizeOf(Mmio), 0);
  Mmio.VirtualBase := DIRECT_MAP_OFFSET + COMMON_PHYSICAL;
  Mmio.QueueCount := 7;
  Mmio.DeviceStatus := $03;

  WsmMmioProveDirectMapRange(COMMON_PHYSICAL, Length,
    DIRECT_MAP_OFFSET, CR3_PHYSICAL, @Tables, @ReadFakePhysical,
    CommonProof, ProofError);
end;

procedure TestStableSnapshot;
begin
  ResetFixture(COMMON_LENGTH);
  Check('reads stable read-only common config snapshot',
    WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      @FakeMmioRead32, Snapshot, CommonError) and
    Snapshot.Valid and (CommonError = vcreNone));
  Check('extracts NUM_QUEUES from high half of aligned dword',
    Snapshot.NumQueues = 7);
  Check('returns raw DEVICE_STATUS without writing it',
    Snapshot.DeviceStatus = $03);
  Check('returns stable CONFIG_GENERATION',
    (Snapshot.ConfigGeneration = 2) and (Mmio.GenerationReads = 2));
  Check('reads only aligned NUM_QUEUES and STATUS/GENERATION dwords',
    (Mmio.Calls = 3));
end;

procedure TestGenerationRetry;
begin
  ResetFixture(COMMON_LENGTH);
  Mmio.ChangeGenerationOnce := True;
  Check('retries once when CONFIG_GENERATION changes mid-snapshot',
    WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      @FakeMmioRead32, Snapshot, CommonError) and
    Snapshot.Valid and (CommonError = vcreNone));
  Check('retry returns the later stable generation',
    (Snapshot.ConfigGeneration = 2) and
    (Mmio.GenerationReads = 4) and (Mmio.Calls = 6));
end;

procedure TestFailures;
begin
  ResetFixture(COMMON_LENGTH);
  Check('rejects a missing MMIO reader callback',
    not WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      nil, Snapshot, CommonError) and
    (CommonError = vcreMissingCallback) and (Mmio.Calls = 0));

  ResetFixture(20);
  Check('rejects a region too short for the status/generation dword',
    not WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      @FakeMmioRead32, Snapshot, CommonError) and
    (CommonError = vcreShortRange) and (Mmio.Calls = 0));

  ResetFixture(COMMON_LENGTH);
  Mmio.FailAtCall := 2;
  Check('fails closed on a device read failure',
    not WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      @FakeMmioRead32, Snapshot, CommonError) and
    (CommonError = vcreMmioReadFailed) and not Snapshot.Valid);

  ResetFixture(COMMON_LENGTH);
  Mmio.AlwaysChangeGeneration := True;
  Check('rejects a snapshot whose generation never stabilizes',
    not WsmVirtioCommonReadOnlySnapshot(@Mmio, CommonProof,
      @FakeMmioRead32, Snapshot, CommonError) and
    (CommonError = vcreGenerationUnstable) and
    (Mmio.Calls = WSM_VIRTIO_COMMON_MAX_SNAPSHOT_RETRIES * 3) and
    not Snapshot.Valid);
end;

begin
  Checks := 0;
  Failures := 0;
  WriteLn('WSM K5 VirtIO common config read-only self-test');

  TestStableSnapshot;
  TestGenerationRetry;
  TestFailures;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_VIRTIO_COMMON_RO_SELFTEST_OK');
end.
