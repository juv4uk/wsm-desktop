{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Bounded audit of every MMIO physical alias reachable from one active CR3.

  The walk visits all present PML4/PDPT/PD/PT branches in the supplied root.
  1 GiB, 2 MiB and 4 KiB leaves are included. Every virtual 4 KiB page that
  aliases the requested physical interval is re-inspected through the normal
  DMA walker and must resolve to effective UC using the captured PAT/MTRR/CR0.

  ReadPhysical64 MUST be a platform reader that validates page-table reads
  against readable RAM (for the bare-metal adapter, BootInfo memory regions).
  The routine is bounded and read-only. It covers ONLY the supplied CR3:
  other processes/roots, concurrent page-table mutation, SMP MTRR changes and
  device ownership are deliberately outside this proof.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_mmio_alias;

interface

uses
  wsm_dma, wsm_mmio, wsm_x86_cpu, wsm_x86_pat, wsm_x86_mtrr;

const
  WSM_MMIO_ALIAS_MAX_TABLE_VISITS = 4096;
  WSM_MMIO_ALIAS_MAX_PAGES = 65536;

type
  TMMIOAliasError = (
    xmaeNone,
    xmaeMissingReader,
    xmaeInvalidRange,
    xmaeInvalidCr3,
    xmaeInvalidPhysicalAddressWidth,
    xmaeAddressOverflow,
    xmaeRangeTooLarge,
    xmaeInvalidPageTable,
    xmaePageTableRead,
    xmaePageTableCycle,
    xmaeTableVisitLimit,
    xmaeAliasPageLimit,
    xmaeAliasMappingMismatch,
    xmaePageInspectionFailed,
    xmaePatDecodeFailed,
    xmaeMtrrResolutionFailed,
    xmaeAliasNotUC,
    xmaeNoAliasFound
  );

  TMMIOAliasProof = record
    PhysicalBase: QWord;
    ByteLength: QWord;
    Cr3: QWord;
    TableVisitCount: LongWord;
    AliasPageCount: LongWord;
    Valid: Boolean;
  end;

function WsmMmioAuditAliasesInCr3(PhysicalBase, ByteLength, Cr3: QWord;
  Context: Pointer; ReadPhysical64: TDmaReadPhysical64;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TMMIOAliasProof; out Error: TMMIOAliasError): Boolean;

implementation

const
  WSM_ALIAS_PRESENT = QWord(1);
  WSM_ALIAS_LARGE = QWord($80);
  WSM_ALIAS_1G_RESERVED = QWord($000000003FFFE000);
  WSM_ALIAS_2M_RESERVED = QWord($00000000001FE000);
  WSM_ALIAS_1G_SIZE = QWord($40000000);
  WSM_ALIAS_2M_SIZE = QWord($200000);

type
  TAliasPath = array[0..3] of QWord;

function WsmMmioAuditAliasesInCr3(PhysicalBase, ByteLength, Cr3: QWord;
  Context: Pointer; ReadPhysical64: TDmaReadPhysical64;
  const Snapshot: TX86CpuSnapshot; Cr0: QWord;
  out Proof: TMMIOAliasProof; out Error: TMMIOAliasError): Boolean;
var
  PatTable: TX86PatTable;
  PatError: TX86PatError;
  MtrrError: TX86MtrrError;
  DmaError: TDmaError;
  PhysicalLast, AddressLimit, PhysicalMask, RootPhysical: QWord;
  FirstTargetPage, LastTargetPage, TargetPageCount: QWord;
  Path: TAliasPath;
  TableVisits, AliasPages: LongWord;

  function AuditLeaf(Entry, LeafVirtualBase, LeafSize: QWord;
    LeafLevel: LongWord): Boolean;
  var
    FrameMask, LeafPhysicalBase, LeafPhysicalLast: QWord;
    OverlapFirst, OverlapLast, PagePhysical, LastPage: QWord;
    PageVirtual: QWord;
    Mapping: TDmaPageMapping;
    PatType, EffectiveType: TX86MemoryType;
    PatIndex: Byte;
    ReservedBits: QWord;
  begin
    Result := False;
    if LeafLevel = 3 then
      ReservedBits := WSM_ALIAS_1G_RESERVED
    else if LeafLevel = 2 then
      ReservedBits := WSM_ALIAS_2M_RESERVED
    else
      ReservedBits := 0;

    if (Entry and ReservedBits) <> 0 then
    begin Error := xmaeInvalidPageTable; Exit; end;
    if ((Entry and WSM_DMA_PAGE_MASK) and not PhysicalMask) <> 0 then
    begin Error := xmaeInvalidPageTable; Exit; end;

    FrameMask := PhysicalMask and not (LeafSize - 1);
    LeafPhysicalBase := Entry and FrameMask;
    if not WsmDmaCheckedAdd(LeafPhysicalBase, LeafSize - 1,
      LeafPhysicalLast) or (LeafPhysicalLast >= AddressLimit) then
    begin Error := xmaeInvalidPageTable; Exit; end;

    if (LeafPhysicalBase > PhysicalLast) or
       (PhysicalBase > LeafPhysicalLast) then
    begin Result := True; Exit; end;

    if PhysicalBase > LeafPhysicalBase then
      OverlapFirst := PhysicalBase
    else
      OverlapFirst := LeafPhysicalBase;
    if PhysicalLast < LeafPhysicalLast then
      OverlapLast := PhysicalLast
    else
      OverlapLast := LeafPhysicalLast;

    PagePhysical := OverlapFirst and WSM_DMA_PAGE_MASK;
    LastPage := OverlapLast and WSM_DMA_PAGE_MASK;
    while PagePhysical <= LastPage do
    begin
      if not WsmDmaCheckedAdd(LeafVirtualBase,
        PagePhysical - LeafPhysicalBase, PageVirtual) or
        not WsmDmaIsCanonical48(PageVirtual) then
      begin Error := xmaeAddressOverflow; Exit; end;

      if not WsmDmaInspectVirtual(Cr3, PageVirtual, Context,
        ReadPhysical64, Mapping, DmaError) then
      begin Error := xmaePageInspectionFailed; Exit; end;

      if (Mapping.PhysicalAddress and WSM_DMA_PAGE_MASK) <> PagePhysical then
      begin Error := xmaeAliasMappingMismatch; Exit; end;

      case LeafLevel of
        1: if Mapping.PageSize <> dps4K then
             begin Error := xmaeAliasMappingMismatch; Exit; end;
        2: if Mapping.PageSize <> dps2M then
             begin Error := xmaeAliasMappingMismatch; Exit; end;
        3: if Mapping.PageSize <> dps1G then
             begin Error := xmaeAliasMappingMismatch; Exit; end;
      else
        Error := xmaeInvalidPageTable;
        Exit;
      end;

      if not WsmX86PatLeafType(PatTable, Mapping, PatType,
        PatIndex, PatError) then
      begin Error := xmaePatDecodeFailed; Exit; end;

      if not WsmX86ResolveEffectivePageType(Snapshot, PagePhysical,
        PatType, Cr0, EffectiveType, MtrrError) then
      begin Error := xmaeMtrrResolutionFailed; Exit; end;

      if EffectiveType <> xmtUC then
      begin Error := xmaeAliasNotUC; Exit; end;

      if AliasPages >= WSM_MMIO_ALIAS_MAX_PAGES then
      begin Error := xmaeAliasPageLimit; Exit; end;
      Inc(AliasPages);

      if PagePhysical = LastPage then Break;
      if not WsmDmaCheckedAdd(PagePhysical, WSM_DMA_PAGE_SIZE,
        PagePhysical) then
      begin Error := xmaeAddressOverflow; Exit; end;
    end;

    Result := True;
  end;

  function WalkTable(TablePhysical: QWord; Level: LongWord;
    VirtualPrefix: QWord; Depth: LongWord): Boolean;
  var
    Index: LongWord;
    EntryAddress, Entry, ChildPhysical, ChildPrefix: QWord;
    LeafVirtualBase: QWord;
    ChildLevel: LongWord;
    I: LongWord;
    IsLeaf: Boolean;
    LeafSize: QWord;
  begin
    Result := False;
    if (Level < 1) or (Level > 4) or (Depth > 3) then
    begin Error := xmaeInvalidPageTable; Exit; end;
    if (TablePhysical = 0) or
       ((TablePhysical and QWord($FFF)) <> 0) or
       (TablePhysical >= AddressLimit) or
       (TablePhysical > AddressLimit - WSM_DMA_PAGE_SIZE) then
    begin Error := xmaeInvalidPageTable; Exit; end;

    if Depth > 0 then
      for I := 0 to Depth - 1 do
        if Path[I] = TablePhysical then
        begin Error := xmaePageTableCycle; Exit; end;

    if TableVisits >= WSM_MMIO_ALIAS_MAX_TABLE_VISITS then
    begin Error := xmaeTableVisitLimit; Exit; end;
    Inc(TableVisits);
    Path[Depth] := TablePhysical;

    for Index := 0 to 511 do
    begin
      if not WsmDmaCheckedAdd(TablePhysical, QWord(Index) * 8,
        EntryAddress) then
      begin Error := xmaeAddressOverflow; Exit; end;
      if not ReadPhysical64(Context, EntryAddress, Entry) then
      begin Error := xmaePageTableRead; Exit; end;

      if (Entry and WSM_ALIAS_PRESENT) = 0 then Continue;
      if ((Entry and WSM_DMA_PAGE_MASK) and not PhysicalMask) <> 0 then
      begin Error := xmaeInvalidPageTable; Exit; end;

      IsLeaf := False;
      LeafSize := WSM_DMA_PAGE_SIZE;
      case Level of
        4:
          begin
            if (Entry and WSM_ALIAS_LARGE) <> 0 then
            begin Error := xmaeInvalidPageTable; Exit; end;
            ChildLevel := 3;
            ChildPrefix := QWord(Index) shl 39;
            if Index >= 256 then
              ChildPrefix := ChildPrefix or QWord($FFFF000000000000);
          end;
        3:
          begin
            if (Entry and WSM_ALIAS_LARGE) <> 0 then
            begin
              IsLeaf := True;
              LeafSize := WSM_ALIAS_1G_SIZE;
              LeafVirtualBase := VirtualPrefix or
                (QWord(Index) shl 30);
            end
            else
            begin
              ChildLevel := 2;
              ChildPrefix := VirtualPrefix or
                (QWord(Index) shl 30);
            end;
          end;
        2:
          begin
            if (Entry and WSM_ALIAS_LARGE) <> 0 then
            begin
              IsLeaf := True;
              LeafSize := WSM_ALIAS_2M_SIZE;
              LeafVirtualBase := VirtualPrefix or
                (QWord(Index) shl 21);
            end
            else
            begin
              ChildLevel := 1;
              ChildPrefix := VirtualPrefix or
                (QWord(Index) shl 21);
            end;
          end;
        1:
          begin
            IsLeaf := True;
            LeafSize := WSM_DMA_PAGE_SIZE;
            LeafVirtualBase := VirtualPrefix or
              (QWord(Index) shl 12);
          end;
      end;

      if IsLeaf then
      begin
        if not AuditLeaf(Entry, LeafVirtualBase, LeafSize, Level) then Exit;
      end
      else
      begin
        ChildPhysical := Entry and PhysicalMask;
        if (ChildPhysical = 0) or
           (ChildPhysical > AddressLimit - WSM_DMA_PAGE_SIZE) then
        begin Error := xmaeInvalidPageTable; Exit; end;
        for I := 0 to Depth do
          if Path[I] = ChildPhysical then
          begin Error := xmaePageTableCycle; Exit; end;
        if not WalkTable(ChildPhysical, ChildLevel,
          ChildPrefix, Depth + 1) then Exit;
      end;
    end;

    Result := True;
  end;

begin
  FillChar(Proof, SizeOf(Proof), 0);
  FillChar(Path, SizeOf(Path), 0);
  Error := xmaeNone;
  Result := False;
  TableVisits := 0;
  AliasPages := 0;

  if not Assigned(ReadPhysical64) then
  begin Error := xmaeMissingReader; Exit; end;
  if (PhysicalBase = 0) or (ByteLength = 0) then
  begin Error := xmaeInvalidRange; Exit; end;
  if not Snapshot.Valid or
     (Snapshot.PhysicalAddressBits < 36) or
     (Snapshot.PhysicalAddressBits > 52) then
  begin Error := xmaeInvalidPhysicalAddressWidth; Exit; end;
  AddressLimit := QWord(1) shl Snapshot.PhysicalAddressBits;
  PhysicalMask := (AddressLimit - 1) and not QWord($FFF);
  if PhysicalBase >= AddressLimit then
  begin Error := xmaeInvalidRange; Exit; end;
  if not WsmDmaCheckedAdd(PhysicalBase, ByteLength - 1,
    PhysicalLast) or (PhysicalLast >= AddressLimit) then
  begin Error := xmaeAddressOverflow; Exit; end;
  FirstTargetPage := PhysicalBase and WSM_DMA_PAGE_MASK;
  LastTargetPage := PhysicalLast and WSM_DMA_PAGE_MASK;
  TargetPageCount := ((LastTargetPage - FirstTargetPage) div
    WSM_DMA_PAGE_SIZE) + 1;
  if (TargetPageCount = 0) or
     (TargetPageCount > WSM_MMIO_MAX_PROOF_PAGES) then
  begin Error := xmaeRangeTooLarge; Exit; end;

  RootPhysical := Cr3 and WSM_DMA_PAGE_MASK;
  if (RootPhysical = 0) or
     (RootPhysical >= AddressLimit) or
     (RootPhysical > AddressLimit - WSM_DMA_PAGE_SIZE) then
  begin Error := xmaeInvalidCr3; Exit; end;

  if not Snapshot.PatSupported or
     not WsmX86PatDecode(Snapshot.Leaf1Edx, Snapshot.PatValue,
       PatTable, PatError) then
  begin Error := xmaePatDecodeFailed; Exit; end;

  if not WalkTable(RootPhysical, 4, 0, 0) then Exit;
  if AliasPages = 0 then
  begin Error := xmaeNoAliasFound; Exit; end;

  Proof.PhysicalBase := PhysicalBase;
  Proof.ByteLength := ByteLength;
  Proof.Cr3 := Cr3;
  Proof.TableVisitCount := TableVisits;
  Proof.AliasPageCount := AliasPages;
  Proof.Valid := True;
  Error := xmaeNone;
  Result := True;
end;

end.
