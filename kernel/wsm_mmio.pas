{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5 fail-closed proof for an entire PCI MMIO physical range.

  Provenance: juv4uk/wsm-os-lisp @
  f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  docs/MMIO-PHYS-MAP-FAIL-CLOSED-EVIDENCE.md.
  Fresh FPC implementation: no source copied. A non-zero direct-map offset
  is mandatory; every covered 4 KiB page is translated and compared with the
  expected physical page before a mapped-range claim is returned.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_mmio;

interface

uses wsm_dma;

const
  WSM_MMIO_MAX_PROOF_PAGES = 1024;
  WSM_MMIO_VIRTUAL_PAGE_MASK = not QWord($FFF);

type
  TMMIORead32 = function(Context: Pointer; VirtualAddress: PtrUInt;
    out Value: LongWord): Boolean; cdecl;

  TMMIOProofError = (
    mmpeNone,
    mmpeMissingReader,
    mmpeInvalidLength,
    mmpeZeroPhysicalAddress,
    mmpeMissingPhysicalMap,
    mmpeBadPhysicalMapOffset,
    mmpeAddressOverflow,
    mmpeNonCanonicalVirtualAddress,
    mmpeTooManyPages,
    mmpePageTableRead,
    mmpePageNotPresent,
    mmpeInvalidPageTable,
    mmpeMappingMismatch,
    mmpeInvalidProof,
    mmpeBadRegisterOffset,
    mmpeRegisterAddressOverflow,
    mmpeRegisterReadFailed
  );

  TMMIORangeProof = record
  private
    FPhysicalBase: QWord;
    FVirtualBase: QWord;
    FByteLength: QWord;
    FCr3: QWord;
    FValid: Boolean;
  public
    property PhysicalBase: QWord read FPhysicalBase;
    property VirtualBase: QWord read FVirtualBase;
    property ByteLength: QWord read FByteLength;
    property Cr3: QWord read FCr3;
    property Valid: Boolean read FValid;
  end;

function WsmMmioProveDirectMapRange(PhysicalBase, ByteLength,
  PhysicalMemoryOffset, Cr3: QWord; Context: Pointer;
  ReadPhysical64: TDmaReadPhysical64;
  out Proof: TMMIORangeProof;
  out Error: TMMIOProofError): Boolean;

{ Resolve a naturally aligned 32-bit MMIO register wholly inside a proof.
  This returns an address only; it performs no volatile access. }
function WsmMmioProofAddress32(const Proof: TMMIORangeProof;
  Offset: QWord; out VirtualAddress: PtrUInt;
  out Error: TMMIOProofError): Boolean;

{ Read through a platform-owned callback only after the caller has established
  a safe MMIO memory type/ownership mapping. The proof supplies bounds and VA;
  this helper never writes to the device. }
function WsmMmioRead32(Context: Pointer; const Proof: TMMIORangeProof;
  Offset: QWord; Read32: TMMIORead32; out Value: LongWord;
  out Error: TMMIOProofError): Boolean;

implementation

function WsmMmioProveDirectMapRange(PhysicalBase, ByteLength,
  PhysicalMemoryOffset, Cr3: QWord; Context: Pointer;
  ReadPhysical64: TDmaReadPhysical64;
  out Proof: TMMIORangeProof;
  out Error: TMMIOProofError): Boolean;
var
  PhysicalLast, VirtualBase, VirtualLast: QWord;
  FirstVirtualPage, LastVirtualPage, ExpectedPhysicalPage: QWord;
  PageCount, I: QWord;
  PageVirtual, ActualPhysical, ActualFirst, ActualLast: QWord;
  NextExpectedPhysicalPage: QWord;
  DmaError: TDmaError;
begin
  FillChar(Proof, SizeOf(Proof), 0);
  Error := mmpeNone;
  Result := False;

  if not Assigned(ReadPhysical64) then
  begin Error := mmpeMissingReader; Exit; end;
  if ByteLength = 0 then
  begin Error := mmpeInvalidLength; Exit; end;
  if PhysicalBase = 0 then
  begin Error := mmpeZeroPhysicalAddress; Exit; end;
  if PhysicalMemoryOffset = 0 then
  begin Error := mmpeMissingPhysicalMap; Exit; end;
  if ((PhysicalMemoryOffset and QWord($FFF)) <> 0) or
     not WsmDmaIsCanonical48(PhysicalMemoryOffset) then
  begin Error := mmpeBadPhysicalMapOffset; Exit; end;

  if not WsmDmaCheckedAdd(PhysicalBase, ByteLength - 1,
    PhysicalLast) then
  begin Error := mmpeAddressOverflow; Exit; end;
  if not WsmDmaCheckedAdd(PhysicalMemoryOffset, PhysicalBase,
    VirtualBase) then
  begin Error := mmpeAddressOverflow; Exit; end;
  if not WsmDmaCheckedAdd(PhysicalMemoryOffset, PhysicalLast,
    VirtualLast) then
  begin Error := mmpeAddressOverflow; Exit; end;

  if not WsmDmaIsCanonical48(VirtualBase) or
     not WsmDmaIsCanonical48(VirtualLast) then
  begin Error := mmpeNonCanonicalVirtualAddress; Exit; end;

  FirstVirtualPage := VirtualBase and WSM_MMIO_VIRTUAL_PAGE_MASK;
  LastVirtualPage := VirtualLast and WSM_MMIO_VIRTUAL_PAGE_MASK;
  if LastVirtualPage < FirstVirtualPage then
  begin Error := mmpeAddressOverflow; Exit; end;
  PageCount := ((LastVirtualPage - FirstVirtualPage) div
    WSM_DMA_PAGE_SIZE) + 1;
  if (PageCount = 0) or
     (PageCount > WSM_MMIO_MAX_PROOF_PAGES) then
  begin Error := mmpeTooManyPages; Exit; end;

  ExpectedPhysicalPage := PhysicalBase and WSM_DMA_PAGE_MASK;
  for I := 0 to PageCount - 1 do
  begin
    if not WsmDmaCheckedAdd(FirstVirtualPage,
      I * WSM_DMA_PAGE_SIZE, PageVirtual) then
    begin Error := mmpeAddressOverflow; Exit; end;
    if not WsmDmaTranslateVirtual(Cr3, PageVirtual, Context,
      ReadPhysical64, ActualPhysical, DmaError) then
    begin
      case DmaError of
        dePageTableRead: Error := mmpePageTableRead;
        deNotPresent: Error := mmpePageNotPresent;
      else
        Error := mmpeInvalidPageTable;
      end;
      Exit;
    end;
    if ActualPhysical <> ExpectedPhysicalPage then
    begin Error := mmpeMappingMismatch; Exit; end;
    if I + 1 < PageCount then
      if not WsmDmaCheckedAdd(ExpectedPhysicalPage,
        WSM_DMA_PAGE_SIZE, NextExpectedPhysicalPage) then
      begin Error := mmpeAddressOverflow; Exit; end
      else ExpectedPhysicalPage := NextExpectedPhysicalPage;
  end;

  { Check the exact byte endpoints as well as every page base. }
  if not WsmDmaTranslateVirtual(Cr3, VirtualBase, Context,
    ReadPhysical64, ActualFirst, DmaError) then
  begin Error := mmpePageTableRead; Exit; end;
  if not WsmDmaTranslateVirtual(Cr3, VirtualLast, Context,
    ReadPhysical64, ActualLast, DmaError) then
  begin Error := mmpePageTableRead; Exit; end;
  if (ActualFirst <> PhysicalBase) or (ActualLast <> PhysicalLast) then
  begin Error := mmpeMappingMismatch; Exit; end;

  Proof.FPhysicalBase := PhysicalBase;
  Proof.FVirtualBase := VirtualBase;
  Proof.FByteLength := ByteLength;
  Proof.FCr3 := Cr3;
  Proof.FValid := True;
  Error := mmpeNone;
  Result := True;
end;

function WsmMmioProofAddress32(const Proof: TMMIORangeProof;
  Offset: QWord; out VirtualAddress: PtrUInt;
  out Error: TMMIOProofError): Boolean;
var
  EndOffset, Address: QWord;
begin
  VirtualAddress := 0;
  Error := mmpeNone;
  Result := False;
  if not Proof.FValid or (Proof.FByteLength = 0) then
  begin Error := mmpeInvalidProof; Exit; end;
  if (Offset and QWord(3)) <> 0 then
  begin Error := mmpeBadRegisterOffset; Exit; end;
  if not WsmDmaCheckedAdd(Offset, 4, EndOffset) or
     (EndOffset > Proof.FByteLength) then
  begin Error := mmpeBadRegisterOffset; Exit; end;
  if not WsmDmaCheckedAdd(Proof.FVirtualBase, Offset, Address) then
  begin Error := mmpeRegisterAddressOverflow; Exit; end;
  if not WsmDmaIsCanonical48(Address) or
     (Address > QWord(High(PtrUInt))) then
  begin Error := mmpeRegisterAddressOverflow; Exit; end;
  if (Address and QWord(3)) <> 0 then
  begin Error := mmpeBadRegisterOffset; Exit; end;
  VirtualAddress := PtrUInt(Address);
  Result := True;
end;


function WsmMmioRead32(Context: Pointer; const Proof: TMMIORangeProof;
  Offset: QWord; Read32: TMMIORead32; out Value: LongWord;
  out Error: TMMIOProofError): Boolean;
var
  Address: PtrUInt;
begin
  Value := 0;
  Result := False;
  if not Assigned(Read32) then
  begin Error := mmpeMissingReader; Exit; end;
  if not WsmMmioProofAddress32(Proof, Offset, Address, Error) then Exit;
  if not Read32(Context, Address, Value) then
  begin
    Value := 0;
    Error := mmpeRegisterReadFailed;
    Exit;
  end;
  Error := mmpeNone;
  Result := True;
end;


end.
