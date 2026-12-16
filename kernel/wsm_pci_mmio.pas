{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Pure proof that a physical PCI MMIO range is already covered by the
  bootloader's physical-memory direct mapping.

  This does not create a mapping, read/write device registers, or validate
  PAT/MTRR cache attributes. It checks every 4 KiB virtual page against the
  active x86-64 page tables through the supplied physical page-table reader.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_pci_mmio;

interface

uses wsm_dma;

const
  WSM_PCI_MMIO_MAX_VERIFY_BYTES=QWord(16)*1024*1024;

type
  TPciMmioMapError=(
    pmmeNone,pmmeMissingReader,pmmeBadCr3,pmmeZeroLength,
    pmmeRangeTooLarge,pmmeZeroPhysicalAddress,pmmePhysicalOverflow,
    pmmeBadDirectMapOffset,pmmeVirtualOverflow,pmmeBadVirtualAddress,
    pmmePageWalkFailed,pmmeTranslationMismatch,pmmePageStepOverflow
  );

function WsmPciMmioRangeIsMapped(DirectMapOffset,PhysicalAddress,
  ByteLength,Cr3:QWord; Context:Pointer;
  ReadPhysical64:TDmaReadPhysical64;
  out Error:TPciMmioMapError):Boolean;

implementation

function WsmPciMmioRangeIsMapped(DirectMapOffset,PhysicalAddress,
  ByteLength,Cr3:QWord; Context:Pointer;
  ReadPhysical64:TDmaReadPhysical64;
  out Error:TPciMmioMapError):Boolean;
var
  PhysicalLast,VirtualStart,VirtualLast:QWord;
  VirtualPage,PhysicalPage,LastVirtualPage:QWord;
  Translated,NextVirtual,NextPhysical:QWord;
  TranslateError:TDmaError;
begin
  Result:=False;
  Error:=pmmeNone;

  if not Assigned(ReadPhysical64) then
  begin Error:=pmmeMissingReader; Exit; end;
  if Cr3=0 then
  begin Error:=pmmeBadCr3; Exit; end;
  if ByteLength=0 then
  begin Error:=pmmeZeroLength; Exit; end;
  if ByteLength>WSM_PCI_MMIO_MAX_VERIFY_BYTES then
  begin Error:=pmmeRangeTooLarge; Exit; end;
  if PhysicalAddress=0 then
  begin Error:=pmmeZeroPhysicalAddress; Exit; end;
  if PhysicalAddress>High(QWord)-(ByteLength-1) then
  begin Error:=pmmePhysicalOverflow; Exit; end;
  if (DirectMapOffset=0) or
    ((DirectMapOffset and QWord($FFF))<>0) or
    not WsmDmaIsCanonical48(DirectMapOffset) then
  begin Error:=pmmeBadDirectMapOffset; Exit; end;

  PhysicalLast:=PhysicalAddress+ByteLength-1;
  if not WsmDmaCheckedAdd(DirectMapOffset,PhysicalAddress,VirtualStart) or
    not WsmDmaCheckedAdd(DirectMapOffset,PhysicalLast,VirtualLast) then
  begin Error:=pmmeVirtualOverflow; Exit; end;
  if not WsmDmaIsCanonical48(VirtualStart) or
    not WsmDmaIsCanonical48(VirtualLast) then
  begin Error:=pmmeBadVirtualAddress; Exit; end;

  VirtualPage:=VirtualStart and not QWord($FFF);
  PhysicalPage:=PhysicalAddress and not QWord($FFF);
  LastVirtualPage:=VirtualLast and not QWord($FFF);

  while True do
  begin
    if not WsmDmaTranslateVirtual(Cr3,VirtualPage,Context,ReadPhysical64,
      Translated,TranslateError) then
    begin Error:=pmmePageWalkFailed; Exit; end;
    if Translated<>PhysicalPage then
    begin Error:=pmmeTranslationMismatch; Exit; end;

    if VirtualPage=LastVirtualPage then Break;
    if not WsmDmaCheckedAdd(VirtualPage,WSM_DMA_PAGE_SIZE,NextVirtual) or
      not WsmDmaCheckedAdd(PhysicalPage,WSM_DMA_PAGE_SIZE,NextPhysical) then
    begin Error:=pmmePageStepOverflow; Exit; end;
    VirtualPage:=NextVirtual;
    PhysicalPage:=NextPhysical;
  end;

  Error:=pmmeNone;
  Result:=True;
end;

end.
