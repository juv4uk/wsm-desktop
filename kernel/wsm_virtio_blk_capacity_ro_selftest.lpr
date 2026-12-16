{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Bounded read-only VirtIO blk capacity and config-generation witness. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_virtio_blk_capacity_ro_selftest;

uses
  wsm_dma, wsm_mmio, wsm_mmio_alias, wsm_virtio_pci,
  wsm_virtio_blk, wsm_virtio_blk_capacity_ro,
  wsm_virtio_blk_capacity_proof;

const
  CR3_PHYSICAL = $1000;
  PDPT_PHYSICAL = $2000;
  PD_PHYSICAL = $3000;
  PT_PHYSICAL = $4000;
  DIRECT_MAP_OFFSET: QWord = $FFFF800000000000;
  COMMON_PHYSICAL: QWord = $00900000;
  DEVICE_PHYSICAL: QWord = $00901000;
  COMMON_BYTES: QWord = 56;
  DEVICE_BYTES: QWord = 8;

type
  TPageEntries = array[0..511] of QWord;
  TFakeTables = record Pml4, Pdpt, Pd, Pt: TPageEntries; end;
  PFakeTables = ^TFakeTables;
  TFakeMmio = record
    CommonVirtual, DeviceVirtual, Capacity: QWord;
    Calls, GenerationReads, FailAtCall: LongInt;
    ChangeGenerationOnce, AlwaysChangeGeneration: Boolean;
  end;
  PFakeMmio = ^TFakeMmio;

var
  Tables: TFakeTables;
  Mmio: TFakeMmio;
  CapacityContext: TVirtioBlkCapacityContext;
  CommonProof, DeviceProof: TMMIORangeProof;
  CommonAliases, DeviceAliases: TMMIOAliasProof;
  CapacityProof: TVirtioBlkCapacityCr3Proof;
  ProofError: TVirtioBlkCapacityProofError;
  Transport: TVirtioPciTransport;
  MapError: TMMIOProofError;
  Capacity: QWord;
  Platform: TVirtioBlkPlatform;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

function ReadFakePhysical(Context: Pointer; PhysicalAddress: QWord;
  out Value: QWord): Boolean; cdecl;
var T: PFakeTables; Index: LongWord;
begin
  Value := 0; Result := False;
  if Context = nil then Exit;
  T := PFakeTables(Context);
  if (PhysicalAddress >= CR3_PHYSICAL) and
     (PhysicalAddress < CR3_PHYSICAL + 4096) then
  begin Index := LongWord((PhysicalAddress - CR3_PHYSICAL) div 8); Value := T^.Pml4[Index]; end
  else if (PhysicalAddress >= PDPT_PHYSICAL) and
          (PhysicalAddress < PDPT_PHYSICAL + 4096) then
  begin Index := LongWord((PhysicalAddress - PDPT_PHYSICAL) div 8); Value := T^.Pdpt[Index]; end
  else if (PhysicalAddress >= PD_PHYSICAL) and
          (PhysicalAddress < PD_PHYSICAL + 4096) then
  begin Index := LongWord((PhysicalAddress - PD_PHYSICAL) div 8); Value := T^.Pd[Index]; end
  else if (PhysicalAddress >= PT_PHYSICAL) and
          (PhysicalAddress < PT_PHYSICAL + 4096) then
  begin Index := LongWord((PhysicalAddress - PT_PHYSICAL) div 8); Value := T^.Pt[Index]; end
  else Exit;
  Result := True;
end;

function FakeMmioRead32(Context: Pointer; VirtualAddress: PtrUInt;
  out Value: LongWord): Boolean; cdecl;
var F: PFakeMmio; Address, Offset: QWord; Generation: Byte;
begin
  Value := 0; Result := False;
  if Context = nil then Exit;
  F := PFakeMmio(Context);
  Inc(F^.Calls);
  if (F^.FailAtCall <> 0) and (F^.Calls = F^.FailAtCall) then Exit;
  Address := QWord(VirtualAddress);
  if (Address >= F^.CommonVirtual) and
     (Address - F^.CommonVirtual = WSM_VIRTIO_CAPACITY_GENERATION_DWORD) then
  begin
    Inc(F^.GenerationReads);
    if F^.AlwaysChangeGeneration then Generation := Byte(F^.GenerationReads)
    else if F^.ChangeGenerationOnce and (F^.GenerationReads = 1) then Generation := 1
    else Generation := 2;
    Value := LongWord(Generation) shl 8;
    Result := True; Exit;
  end;
  if Address < F^.DeviceVirtual then Exit;
  Offset := Address - F^.DeviceVirtual;
  case Offset of
    WSM_VIRTIO_CAPACITY_DEVICE_LO_DWORD: Value := LongWord(F^.Capacity and $FFFFFFFF);
    WSM_VIRTIO_CAPACITY_DEVICE_HI_DWORD: Value := LongWord(F^.Capacity shr 32);
  else Exit;
  end;
  Result := True;
end;

procedure ResetFixture;
var CommonPt, DevicePt: LongWord;
begin
  FillChar(Tables, SizeOf(Tables), 0);
  Tables.Pml4[256] := PDPT_PHYSICAL or 3;
  Tables.Pdpt[0] := PD_PHYSICAL or 3;
  Tables.Pd[4] := PT_PHYSICAL or 3;
  CommonPt := LongWord((DIRECT_MAP_OFFSET + COMMON_PHYSICAL) shr 12) and $1FF;
  DevicePt := LongWord((DIRECT_MAP_OFFSET + DEVICE_PHYSICAL) shr 12) and $1FF;
  Tables.Pt[CommonPt] := COMMON_PHYSICAL or 3;
  Tables.Pt[DevicePt] := DEVICE_PHYSICAL or 3;

  FillChar(Mmio, SizeOf(Mmio), 0);
  Mmio.CommonVirtual := DIRECT_MAP_OFFSET + COMMON_PHYSICAL;
  Mmio.DeviceVirtual := DIRECT_MAP_OFFSET + DEVICE_PHYSICAL;
  Mmio.Capacity := $12345678ABCDEF01;
  Check('proves common config range',
    WsmMmioProveDirectMapRange(COMMON_PHYSICAL, COMMON_BYTES, DIRECT_MAP_OFFSET,
      CR3_PHYSICAL, @Tables, @ReadFakePhysical, CommonProof, MapError));
  Check('proves device config range',
    WsmMmioProveDirectMapRange(DEVICE_PHYSICAL, DEVICE_BYTES, DIRECT_MAP_OFFSET,
      CR3_PHYSICAL, @Tables, @ReadFakePhysical, DeviceProof, MapError));
  Check('direct proofs retain their originating CR3',
    CommonProof.Cr3 = CR3_PHYSICAL);
 
  FillChar(CapacityContext, SizeOf(CapacityContext), 0);
  CapacityContext.CommonConfig := CommonProof;
  CapacityContext.DeviceConfig := DeviceProof;
  CapacityContext.MmioContext := @Mmio;
  CapacityContext.Read32 := @FakeMmioRead32;
  FillChar(Platform, SizeOf(Platform), 0);
  Platform.Context := @CapacityContext;
  Platform.ReadCapacity := @WsmVirtioBlkReadCapacity;
  Capacity := 0;
end;

procedure TestProofPairBinding;
begin
  ResetFixture;
  FillChar(Transport, SizeOf(Transport), 0);
  Transport.CommonCfg.Physical := COMMON_PHYSICAL;
  Transport.CommonCfg.Length := COMMON_BYTES;
  Transport.DeviceCfg.Physical := DEVICE_PHYSICAL;
  Transport.DeviceCfg.Length := DEVICE_BYTES;

  FillChar(CommonAliases, SizeOf(CommonAliases), 0);
  CommonAliases.PhysicalBase := COMMON_PHYSICAL;
  CommonAliases.ByteLength := COMMON_BYTES;
  CommonAliases.Cr3 := CR3_PHYSICAL;
  CommonAliases.TableVisitCount := 4;
  CommonAliases.AliasPageCount := 1;
  CommonAliases.Valid := True;
  FillChar(DeviceAliases, SizeOf(DeviceAliases), 0);
  DeviceAliases.PhysicalBase := DEVICE_PHYSICAL;
  DeviceAliases.ByteLength := DEVICE_BYTES;
  DeviceAliases.Cr3 := CR3_PHYSICAL;
  DeviceAliases.TableVisitCount := 4;
  DeviceAliases.AliasPageCount := 1;
  DeviceAliases.Valid := True;

  Check('binds exact PCI ranges to matching direct-map and UC/alias evidence',
    WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonProof, DeviceProof,
      CommonAliases, DeviceAliases, CapacityProof, ProofError) and
    CapacityProof.Valid and (CapacityProof.Cr3 = CR3_PHYSICAL));

  DeviceAliases.Cr3 := CR3_PHYSICAL + $1000;
  Check('rejects a DeviceCfg alias proof from another CR3',
    not WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonProof, DeviceProof,
      CommonAliases, DeviceAliases, CapacityProof, ProofError) and
    (ProofError = vbcpeDeviceProofMismatch) and not CapacityProof.Valid);

  DeviceAliases.Cr3 := CR3_PHYSICAL;
  Inc(Transport.DeviceCfg.Physical);
  Check('rejects PCI DeviceCfg physical-range substitution',
    not WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonProof, DeviceProof,
      CommonAliases, DeviceAliases, CapacityProof, ProofError) and
    (ProofError = vbcpeDeviceProofMismatch));

  Dec(Transport.DeviceCfg.Physical);
  Inc(Transport.CommonCfg.Length);
  Check('rejects a proof that covers less than the discovered CommonCfg interval',
    not WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonProof, DeviceProof,
      CommonAliases, DeviceAliases, CapacityProof, ProofError) and
    (ProofError = vbcpeCommonProofMismatch));

  Dec(Transport.CommonCfg.Length);
  DeviceProof := CommonProof;
  Check('rejects a direct proof for the wrong DeviceCfg region',
    not WsmVirtioBlkCapacityBindCr3Proofs(Transport, CommonProof, DeviceProof,
      CommonAliases, DeviceAliases, CapacityProof, ProofError) and
    (ProofError = vbcpeDeviceProofMismatch));
end;

procedure TestStableCapacityAndPlatformBinding;
begin
  ResetFixture;
  Check('returns stable 64-bit capacity in sectors',
    Platform.ReadCapacity(Platform.Context, Capacity) and
    (Capacity = $12345678ABCDEF01) and (CapacityContext.LastError = vbceNone));
  Check('brackets both halves with generation',
    (Mmio.Calls = 4) and (Mmio.GenerationReads = 2));
end;

procedure TestGenerationRetry;
begin
  ResetFixture;
  Mmio.ChangeGenerationOnce := True;
  Check('retries when CONFIG_GENERATION changes',
    Platform.ReadCapacity(Platform.Context, Capacity) and
    (Capacity = $12345678ABCDEF01));
  Check('retry repeats the entire snapshot',
    (Mmio.Calls = 8) and (Mmio.GenerationReads = 4));
end;

procedure TestFailures;
begin
  ResetFixture;
  CapacityContext.Read32 := nil;
  Check('rejects missing MMIO reader',
    not WsmVirtioBlkReadCapacity(@CapacityContext, Capacity) and
    (CapacityContext.LastError = vbceMissingReader) and (Capacity = 0));

  ResetFixture;
  WsmMmioProveDirectMapRange(COMMON_PHYSICAL, 20, DIRECT_MAP_OFFSET,
    CR3_PHYSICAL, @Tables, @ReadFakePhysical, CommonProof, MapError);
  CapacityContext.CommonConfig := CommonProof;
  Check('rejects short common config proof',
    not WsmVirtioBlkReadCapacity(@CapacityContext, Capacity) and
    (CapacityContext.LastError = vbceCommonProofInvalid) and (Mmio.Calls = 0));

  ResetFixture;
  WsmMmioProveDirectMapRange(DEVICE_PHYSICAL, 4, DIRECT_MAP_OFFSET,
    CR3_PHYSICAL, @Tables, @ReadFakePhysical, DeviceProof, MapError);
  CapacityContext.DeviceConfig := DeviceProof;
  Check('rejects short device config proof',
    not WsmVirtioBlkReadCapacity(@CapacityContext, Capacity) and
    (CapacityContext.LastError = vbceDeviceProofInvalid) and (Mmio.Calls = 0));

  ResetFixture;
  Mmio.FailAtCall := 3;
  Check('fails closed on a capacity read failure',
    not WsmVirtioBlkReadCapacity(@CapacityContext, Capacity) and
    (CapacityContext.LastError = vbceMmioReadFailed) and (Capacity = 0));

  ResetFixture;
  Mmio.AlwaysChangeGeneration := True;
  Check('rejects permanently unstable generation',
    not WsmVirtioBlkReadCapacity(@CapacityContext, Capacity) and
    (CapacityContext.LastError = vbceGenerationUnstable) and
    (Mmio.Calls = WSM_VIRTIO_CAPACITY_MAX_RETRIES * 4) and (Capacity = 0));
end;

begin
  Checks := 0; Failures := 0;
  WriteLn('WSM K5 VirtIO block capacity read-only self-test');
  TestProofPairBinding;
  TestStableCapacityAndPlatformBinding;
  TestGenerationRetry;
  TestFailures;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_VIRTIO_BLK_CAPACITY_RO_SELFTEST_OK');
end.
