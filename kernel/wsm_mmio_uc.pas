{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Verify effective UC for every 4 KiB page of one direct-map MMIO range.

  This composes the bounded page-table proof with the captured PAT/MTRR/CR0
  evidence. It verifies only the direct-map virtual aliases being inspected.
  It does NOT enumerate or exclude other virtual aliases and therefore is not
  an MMIO ownership capability and must not yet authorize volatile access.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_mmio_uc;

interface

uses
  wsm_dma, wsm_mmio, wsm_x86_cpu, wsm_x86_pat, wsm_x86_mtrr;

type
  TX86MmioUcError = (
    xmueNone,
    xmueInvalidCpuSnapshot,
    xmuePatUnsupported,
    xmuePatDecodeFailed,
    xmueDirectMapProofFailed,
    xmueAddressOverflow,
    xmueTooManyPages,
    xmuePageInspectionFailed,
    xmueMappingMismatch,
    xmuePatLookupFailed,
    xmueMtrrResolutionFailed,
    xmueEffectiveTypeNotUC
  );

function WsmMmioCheckEffectiveUcDirectMap(PhysicalBase, ByteLength,
  PhysicalMemoryOffset, Cr3: QWord; Context: Pointer;
  ReadPhysical64: TDmaReadPhysical64;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TMMIORangeProof;
  out Error: TX86MmioUcError): Boolean;

implementation

function WsmMmioCheckEffectiveUcDirectMap(PhysicalBase, ByteLength,
  PhysicalMemoryOffset, Cr3: QWord; Context: Pointer;
  ReadPhysical64: TDmaReadPhysical64;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TMMIORangeProof;
  out Error: TX86MmioUcError): Boolean;
var
  PatTable: TX86PatTable;
  PatError: TX86PatError;
  MtrrError: TX86MtrrError;
  DmaError: TDmaError;
  MapError: TMMIOProofError;
  Mapping: TDmaPageMapping;
  PatType, EffectiveType: TX86MemoryType;
  FirstVirtualPage, LastVirtualPage, VirtualLast: QWord;
  ExpectedPhysicalPage, ExpectedNextPage, PageVirtual: QWord;
  PageCount, I: QWord;
  PatIndex: Byte;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  Error := xmueNone;
  Result := False;

  if not Snapshot.Valid then
  begin Error := xmueInvalidCpuSnapshot; Exit; end;
  if not Snapshot.PatSupported then
  begin Error := xmuePatUnsupported; Exit; end;
  if not WsmX86PatDecode(Snapshot.Leaf1Edx, Snapshot.PatValue,
    PatTable, PatError) then
  begin Error := xmuePatDecodeFailed; Exit; end;

  if not WsmMmioProveDirectMapRange(PhysicalBase, ByteLength,
    PhysicalMemoryOffset, Cr3, Context, ReadPhysical64, Proof, MapError) then
  begin Error := xmueDirectMapProofFailed; Exit; end;

  if not WsmDmaCheckedAdd(Proof.VirtualBase, Proof.ByteLength - 1,
    VirtualLast) then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := xmueAddressOverflow;
    Exit;
  end;

  FirstVirtualPage := Proof.VirtualBase and not QWord($FFF);
  LastVirtualPage := VirtualLast and not QWord($FFF);
  if LastVirtualPage < FirstVirtualPage then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := xmueAddressOverflow;
    Exit;
  end;
  PageCount := ((LastVirtualPage - FirstVirtualPage) div
    WSM_DMA_PAGE_SIZE) + 1;
  if (PageCount = 0) or (PageCount > WSM_MMIO_MAX_PROOF_PAGES) then
  begin
    FillChar(Proof, SizeOf(Proof), 0);
    Error := xmueTooManyPages;
    Exit;
  end;

  ExpectedPhysicalPage := PhysicalBase and WSM_DMA_PAGE_MASK;
  for I := 0 to PageCount - 1 do
  begin
    if not WsmDmaCheckedAdd(FirstVirtualPage,
      I * WSM_DMA_PAGE_SIZE, PageVirtual) then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmueAddressOverflow;
      Exit;
    end;

    if not WsmDmaInspectVirtual(Cr3, PageVirtual, Context,
      ReadPhysical64, Mapping, DmaError) then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmuePageInspectionFailed;
      Exit;
    end;

    if (Mapping.PhysicalAddress and WSM_DMA_PAGE_MASK) <>
      ExpectedPhysicalPage then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmueMappingMismatch;
      Exit;
    end;

    if not WsmX86PatLeafType(PatTable, Mapping, PatType,
      PatIndex, PatError) then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmuePatLookupFailed;
      Exit;
    end;

    if not WsmX86ResolveEffectivePageType(Snapshot,
      ExpectedPhysicalPage, PatType, Cr0, EffectiveType, MtrrError) then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmueMtrrResolutionFailed;
      Exit;
    end;

    if EffectiveType <> xmtUC then
    begin
      FillChar(Proof, SizeOf(Proof), 0);
      Error := xmueEffectiveTypeNotUC;
      Exit;
    end;

    if I + 1 < PageCount then
    begin
      if not WsmDmaCheckedAdd(ExpectedPhysicalPage,
        WSM_DMA_PAGE_SIZE, ExpectedNextPage) then
      begin
        FillChar(Proof, SizeOf(Proof), 0);
        Error := xmueAddressOverflow;
        Exit;
      end;
      ExpectedPhysicalPage := ExpectedNextPage;
    end;
  end;

  Result := True;
end;

end.
